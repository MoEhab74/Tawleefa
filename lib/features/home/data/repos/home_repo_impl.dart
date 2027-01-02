import 'dart:async';
import 'dart:convert';

import 'package:dartz/dartz.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:tadbirrah/core/cache/cache_helper.dart';
import 'package:tadbirrah/core/database/app_database.dart';
import 'package:tadbirrah/core/errors/errors/error_model.dart';
import 'package:tadbirrah/features/home/data/models/recipe_model.dart';
import 'package:tadbirrah/features/home/data/repos/home_repo.dart';
import 'package:tadbirrah/features/home/data/services/recommendation/recommendation_context.dart';
import 'package:tadbirrah/features/recipe_details/data/repos/recipe_details_repo.dart';

class HomeRepoImpl implements HomeRepo {
  final SupabaseClient supabaseClient;
  final AppDatabase appDatabase;

  static const _legacyRecipesDiskCacheKey = 'recipes_catalog_json_v1';
  static const _legacyRecipesLastSyncKey = 'recipes_catalog_last_sync_ms_v4';
  static const _recipesLastSyncKey = 'recipes_catalog_last_sync_ms_v5';
  static const _diskCacheRefreshInterval = Duration(hours: 24);
  static const _versionCheckCooldown = Duration(minutes: 15);
  static const _memoryCacheTtl = Duration(minutes: 10);
  static const _mealLogsCacheTtl = Duration(seconds: 30);
  static const _pageSize = 200;

  final _recipesCatalogController =
      StreamController<List<RecipeModel>>.broadcast();

  List<RecipeModel>? _cachedRecipes;
  DateTime? _recipesFetchedAt;
  DateTime? _lastVersionCheckAt;
  Future<Either<ErrorModel, List<RecipeModel>>>? _inFlightRecipes;

  String? _cachedHistoryUserId;
  List<MealLogSummary>? _cachedMealHistory;
  DateTime? _mealHistoryFetchedAt;
  Future<Either<ErrorModel, List<MealLogSummary>>>? _inFlightMealHistory;

  HomeRepoImpl({
    required this.supabaseClient,
    required this.appDatabase,
    Stream<MealLoggedEvent>? onMealLogged,
    Stream<void>? onMealLogDeleted,
  }) {
    onMealLogged?.listen((event) {
      if (_cachedMealHistory != null && _cachedHistoryUserId == _userId) {
        _cachedMealHistory = [
          MealLogSummary(recipeId: event.recipeId, cookedAt: DateTime.now()),
          ..._cachedMealHistory!,
        ];
        _mealHistoryFetchedAt = DateTime.now();
      }
    });
    onMealLogDeleted?.listen((_) {
      _cachedMealHistory = null;
      _mealHistoryFetchedAt = null;
    });
  }

  @override
  void clearMemoryCache() {
    _cachedHistoryUserId = null;
    _cachedMealHistory = null;
    _mealHistoryFetchedAt = null;
    _inFlightMealHistory = null;
  }

  @override
  Stream<List<RecipeModel>> get onRecipesCatalogUpdated =>
      _recipesCatalogController.stream;

  String? get _userId => supabaseClient.auth.currentUser?.id;

  bool _isDiskCatalogStale() {
    final lastMs = CacheHelper.getInt(key: _recipesLastSyncKey);
    if (lastMs == null) return true;
    final ageMs = DateTime.now().millisecondsSinceEpoch - lastMs;
    return ageMs >= _diskCacheRefreshInterval.inMilliseconds;
  }

  bool _shouldCheckCatalogVersion() {
    if (_lastVersionCheckAt == null) return true;
    return DateTime.now().difference(_lastVersionCheckAt!) >=
        _versionCheckCooldown;
  }

  /// Lightweight (~50-byte) HEAD/count check against Supabase so newly added
  /// recipes reach users immediately on next app open without downloading the
  /// full catalog unless the count actually changed or 24h elapsed.
  Future<void> _revalidateCatalogInBackground(int localCount) async {
    if (!_shouldCheckCatalogVersion() || _inFlightRecipes != null) return;
    _lastVersionCheckAt = DateTime.now();

    try {
      final needsRefresh = _isDiskCatalogStale() ||
          (await supabaseClient.from('recipes').count(CountOption.exact)) !=
              localCount;
      if (!needsRefresh || _inFlightRecipes != null) return;

      final res = await _fetchAllRecipesWithIngredients();
      res.fold((_) {}, (freshRecipes) {
        if (freshRecipes.isNotEmpty) {
          _recipesCatalogController.add(freshRecipes);
        }
      });
    } catch (_) {
      // Offline or transient error: keep serving local Drift cache.
    }
  }

  Future<List<RecipeModel>> _readRecipesFromDrift() async {
    try {
      final rows = await appDatabase.getAllCachedRecipes();
      if (rows.isEmpty) return const [];
      return rows
          .map(
            (row) => RecipeModel.fromJson(
              jsonDecode(row.recipeJson) as Map<String, dynamic>,
            ),
          )
          .toList();
    } catch (_) {
      return const [];
    }
  }

  Future<void> _saveRecipesToDrift(List<Map<String, dynamic>> rawList) async {
    try {
      final companions = rawList
          .map(
            (json) => CachedRecipesCompanion.insert(
              recipeId: json['id'] as String? ?? '',
              nameAr: json['name_ar'] as String? ?? '',
              recipeJson: jsonEncode(json),
            ),
          )
          .where((c) => c.recipeId.value.isNotEmpty)
          .toList();

      await appDatabase.replaceAllCachedRecipes(companions);
      await CacheHelper.saveData(
        key: _recipesLastSyncKey,
        value: DateTime.now().millisecondsSinceEpoch,
      );
      // Clean up legacy oversized SharedPreferences blob once migrated to Drift.
      await CacheHelper.removeData(key: _legacyRecipesDiskCacheKey);
      await CacheHelper.removeData(key: _legacyRecipesLastSyncKey);
    } catch (_) {
      // Non-fatal: in-memory cache still works
    }
  }

  @override
  Future<Either<ErrorModel, List<RecipeModel>>>
      getAllRecipesWithIngredients() async {
    // 1. Warm in-memory cache (0ms) + lightweight background count check
    if (_cachedRecipes != null &&
        _recipesFetchedAt != null &&
        DateTime.now().difference(_recipesFetchedAt!) < _memoryCacheTtl) {
      unawaited(_revalidateCatalogInBackground(_cachedRecipes!.length));
      return Right(_cachedRecipes!);
    }

    // 2. Persistent Drift SQLite cache (~3ms, scales to 1,000+ recipes, works offline)
    final driftRecipes = await _readRecipesFromDrift();
    if (driftRecipes.isNotEmpty) {
      _cachedRecipes = driftRecipes;
      _recipesFetchedAt = DateTime.now();
      unawaited(_revalidateCatalogInBackground(driftRecipes.length));
      return Right(driftRecipes);
    }

    // 3. Deduplicate simultaneous catalog queries (e.g. Home + Family at startup)
    if (_inFlightRecipes != null) {
      return _inFlightRecipes!;
    }

    final future = _fetchAllRecipesWithIngredients();
    _inFlightRecipes = future;
    try {
      return await future;
    } finally {
      if (identical(_inFlightRecipes, future)) {
        _inFlightRecipes = null;
      }
    }
  }

  /// Fetches all recipes with ingredients paginated in chunks of [_pageSize] so
  /// catalogs growing past PostgREST's 1,000-row cap never silently truncate.
  Future<Either<ErrorModel, List<RecipeModel>>>
      _fetchAllRecipesWithIngredients() async {
    try {
      final rawList = <Map<String, dynamic>>[];
      int offset = 0;

      while (true) {
        final response = await supabaseClient
            .from('recipes')
            .select('*, recipe_ingredients(*, ingredients(*))')
            .order('name_ar', ascending: true)
            .range(offset, offset + _pageSize - 1);

        final batch = (response as List<dynamic>)
            .whereType<Map<String, dynamic>>()
            .toList();
        rawList.addAll(batch);

        if (batch.length < _pageSize) break;
        offset += _pageSize;
      }

      final recipes = rawList.map(RecipeModel.fromJson).toList();

      _cachedRecipes = recipes;
      _recipesFetchedAt = DateTime.now();
      _lastVersionCheckAt = DateTime.now();
      unawaited(_saveRecipesToDrift(rawList));
      return Right(recipes);
    } on PostgrestException catch (e) {
      return Left(ErrorModel(errorMessage: e.message));
    } catch (_) {
      if (_cachedRecipes != null) {
        return Right(_cachedRecipes!);
      }
      return const Left(
        ErrorModel(errorMessage: 'تعذر تحميل الوصفات، تأكد من الاتصال بالإنترنت.'),
      );
    }
  }

  @override
  Future<Either<ErrorModel, List<MealLogSummary>>> getMealLogHistory({
    int days = 60,
  }) async {
    final userId = _userId;
    if (userId == null) return const Right([]);

    if (days == 60 &&
        _cachedHistoryUserId == userId &&
        _cachedMealHistory != null &&
        _mealHistoryFetchedAt != null &&
        DateTime.now().difference(_mealHistoryFetchedAt!) < _mealLogsCacheTtl) {
      return Right(_cachedMealHistory!);
    }

    if (days == 60 &&
        _inFlightMealHistory != null &&
        _cachedHistoryUserId == userId) {
      return _inFlightMealHistory!;
    }

    final future = _fetchMealLogHistory(userId: userId, days: days);
    if (days == 60) {
      if (_cachedHistoryUserId != userId) {
        _cachedMealHistory = null;
        _mealHistoryFetchedAt = null;
      }
      _cachedHistoryUserId = userId;
      _inFlightMealHistory = future;
    }
    try {
      return await future;
    } finally {
      if (days == 60 && identical(_inFlightMealHistory, future)) {
        _inFlightMealHistory = null;
      }
    }
  }

  Future<Either<ErrorModel, List<MealLogSummary>>> _fetchMealLogHistory({
    required String userId,
    required int days,
  }) async {
    try {
      final cutoff = DateTime.now()
          .subtract(Duration(days: days))
          .toIso8601String()
          .split('T')
          .first;

      final response = await supabaseClient
          .from('meal_logs')
          .select('recipe_id, cooked_at')
          .eq('household_id', userId)
          .gte('cooked_at', cutoff)
          .order('cooked_at', ascending: false);

      final history = (response as List<dynamic>)
          .map((e) {
            final id = e['recipe_id'] as String? ?? '';
            final cookedAt =
                DateTime.tryParse(e['cooked_at'] as String? ?? '') ??
                    DateTime.now();
            return MealLogSummary(recipeId: id, cookedAt: cookedAt);
          })
          .where((item) => item.recipeId.isNotEmpty)
          .toList();

      if (days == 60) {
        _cachedMealHistory = history;
        _mealHistoryFetchedAt = DateTime.now();
      }
      return Right(history);
    } on PostgrestException catch (e) {
      return Left(ErrorModel(errorMessage: e.message));
    } catch (_) {
      return const Right([]);
    }
  }

  @override
  Future<Either<ErrorModel, Set<String>>> getRecentMealLogIds({
    int days = 7,
  }) async {
    final historyResult = await getMealLogHistory(days: days > 60 ? days : 60);
    final cutoff = DateTime.now().subtract(Duration(days: days));
    return historyResult.map(
      (history) => history
          .where((entry) => !entry.cookedAt.isBefore(cutoff))
          .map((entry) => entry.recipeId)
          .toSet(),
    );
  }
}
