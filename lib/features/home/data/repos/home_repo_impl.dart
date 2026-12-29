import 'dart:async';
import 'dart:convert';

import 'package:dartz/dartz.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:tadbirrah/core/cache/cache_helper.dart';
import 'package:tadbirrah/core/errors/errors/error_model.dart';
import 'package:tadbirrah/features/home/data/models/recipe_model.dart';
import 'package:tadbirrah/features/home/data/repos/home_repo.dart';
import 'package:tadbirrah/features/home/data/services/recommendation/recommendation_context.dart';

class HomeRepoImpl implements HomeRepo {
  final SupabaseClient supabaseClient;

  static const _recipesDiskCacheKey = 'recipes_catalog_json_v1';
  static const _recipesLastSyncKey = 'recipes_catalog_last_sync_ms_v1';
  static const _diskCacheRefreshInterval = Duration(hours: 24);
  static const _memoryCacheTtl = Duration(minutes: 10);
  static const _mealLogsCacheTtl = Duration(seconds: 5);

  List<RecipeModel>? _cachedRecipes;
  DateTime? _recipesFetchedAt;
  Future<Either<ErrorModel, List<RecipeModel>>>? _inFlightRecipes;

  String? _cachedHistoryUserId;
  List<MealLogSummary>? _cachedMealHistory;
  DateTime? _mealHistoryFetchedAt;
  Future<Either<ErrorModel, List<MealLogSummary>>>? _inFlightMealHistory;

  HomeRepoImpl({required this.supabaseClient});

  String? get _userId => supabaseClient.auth.currentUser?.id;

  bool _isDiskCatalogStale() {
    final lastMs = CacheHelper.getInt(key: _recipesLastSyncKey);
    if (lastMs == null) return true;
    final ageMs = DateTime.now().millisecondsSinceEpoch - lastMs;
    return ageMs >= _diskCacheRefreshInterval.inMilliseconds;
  }

  List<RecipeModel>? _readRecipesFromDisk() {
    final raw = CacheHelper.getString(key: _recipesDiskCacheKey);
    if (raw == null || raw.isEmpty) return null;
    try {
      final decoded = jsonDecode(raw) as List<dynamic>;
      return decoded
          .map((e) => RecipeModel.fromJson(e as Map<String, dynamic>))
          .toList();
    } catch (_) {
      return null;
    }
  }

  Future<void> _saveRecipesToDisk(List<dynamic> rawResponse) async {
    try {
      await CacheHelper.saveData(
        key: _recipesDiskCacheKey,
        value: jsonEncode(rawResponse),
      );
      await CacheHelper.saveData(
        key: _recipesLastSyncKey,
        value: DateTime.now().millisecondsSinceEpoch,
      );
    } catch (_) {
      // Non-fatal: in-memory cache still works
    }
  }

  @override
  Future<Either<ErrorModel, List<RecipeModel>>>
      getAllRecipesWithIngredients() async {
    // 1. Warm in-memory cache (0ms)
    if (_cachedRecipes != null &&
        _recipesFetchedAt != null &&
        DateTime.now().difference(_recipesFetchedAt!) < _memoryCacheTtl) {
      return Right(_cachedRecipes!);
    }

    // 2. Persistent disk cache (~2ms, works offline too!).
    //    If older than 24h, silently refresh in the background.
    final diskRecipes = _readRecipesFromDisk();
    if (diskRecipes != null && diskRecipes.isNotEmpty) {
      _cachedRecipes = diskRecipes;
      _recipesFetchedAt = DateTime.now();
      if (_isDiskCatalogStale() && _inFlightRecipes == null) {
        unawaited(_fetchAllRecipesWithIngredients());
      }
      return Right(diskRecipes);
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

  Future<Either<ErrorModel, List<RecipeModel>>>
      _fetchAllRecipesWithIngredients() async {
    try {
      final response = await supabaseClient
          .from('recipes')
          .select('*, recipe_ingredients(*, ingredients(*))')
          .order('name_ar', ascending: true);

      final rawList = response as List<dynamic>;
      final recipes = rawList
          .map((e) => RecipeModel.fromJson(e as Map<String, dynamic>))
          .toList();

      _cachedRecipes = recipes;
      _recipesFetchedAt = DateTime.now();
      unawaited(_saveRecipesToDisk(rawList));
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
