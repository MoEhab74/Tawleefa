import 'dart:async';
import 'dart:convert';

import 'package:dartz/dartz.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:tadbirrah/core/database/app_database.dart';
import 'package:tadbirrah/core/errors/errors/error_model.dart';
import 'package:tadbirrah/core/services/connectivity_service.dart';
import 'package:tadbirrah/core/services/sync_service.dart';
import 'package:tadbirrah/features/favorites/data/repos/favorites_repo.dart';
import 'package:tadbirrah/features/home/data/models/recipe_model.dart';

class FavoritesRepoImpl implements FavoritesRepo {
  final SupabaseClient supabaseClient;
  final AppDatabase appDatabase;
  final ConnectivityService connectivityService;
  final SyncService syncService;

  final _changesController = StreamController<FavoriteChangeEvent>.broadcast();

  String? _cachedFavIdsUserId;
  Set<String>? _cachedFavIds;
  DateTime? _cachedFavIdsAt;
  Future<Either<ErrorModel, Set<String>>>? _inFlightFavIds;

  String? _cachedFavRecipesUserId;
  List<RecipeModel>? _cachedFavRecipes;
  DateTime? _cachedFavRecipesAt;
  Future<Either<ErrorModel, List<RecipeModel>>>? _inFlightFavRecipes;
  Future<void>? _pendingRemoteMutation;

  static const _favIdsCacheTtl = Duration(seconds: 30);

  void _trackRemoteMutation(Future<void> Function() task) {
    final previous = _pendingRemoteMutation;
    final next = () async {
      if (previous != null) {
        try {
          await previous;
        } catch (_) {}
      }
      await task();
    }();
    _pendingRemoteMutation = next;
    next.whenComplete(() {
      if (identical(_pendingRemoteMutation, next)) {
        _pendingRemoteMutation = null;
      }
    });
    unawaited(next);
  }

  FavoritesRepoImpl({
    required this.supabaseClient,
    required this.appDatabase,
    required this.connectivityService,
    required this.syncService,
  });

  @override
  void clearMemoryCache() {
    _cachedFavIdsUserId = null;
    _cachedFavIds = null;
    _cachedFavIdsAt = null;
    _inFlightFavIds = null;
    _cachedFavRecipesUserId = null;
    _cachedFavRecipes = null;
    _cachedFavRecipesAt = null;
    _inFlightFavRecipes = null;
  }

  @override
  Stream<FavoriteChangeEvent> get onFavoritesChanged =>
      _changesController.stream;

  String? get _userId => supabaseClient.auth.currentUser?.id;

  @override
  bool? getCachedIsFavorite(String recipeId) {
    final userId = _userId;
    if (userId == null || _cachedFavIdsUserId != userId || _cachedFavIds == null) {
      return null;
    }
    return _cachedFavIds!.contains(recipeId);
  }

  @override
  Future<Either<ErrorModel, Set<String>>> getFavoriteRecipeIds() async {
    final userId = _userId;
    if (userId == null) return const Right({});

    if (_cachedFavIdsUserId == userId &&
        _cachedFavIds != null &&
        _cachedFavIdsAt != null &&
        DateTime.now().difference(_cachedFavIdsAt!) < _favIdsCacheTtl) {
      return Right(Set<String>.of(_cachedFavIds!));
    }

    // 1) If offline, read immediately from Drift (0ms, no Supabase warnings!)
    if (!await connectivityService.isConnected) {
      final cached = await appDatabase.getAllCachedFavorites();
      return Right(cached.map((e) => e.recipeId).toSet());
    }

    if (_inFlightFavIds != null && _cachedFavIdsUserId == userId) {
      return _inFlightFavIds!;
    }

    if (_cachedFavIdsUserId != userId) {
      _cachedFavIds = null;
      _cachedFavIdsAt = null;
    }
    _cachedFavIdsUserId = userId;
    final future = _fetchFavoriteRecipeIds(userId);
    _inFlightFavIds = future;
    try {
      return await future;
    } finally {
      if (identical(_inFlightFavIds, future)) {
        _inFlightFavIds = null;
      }
    }
  }

  Future<Either<ErrorModel, Set<String>>> _fetchFavoriteRecipeIds(
    String userId,
  ) async {
    if (_pendingRemoteMutation != null) {
      try {
        await _pendingRemoteMutation;
      } catch (_) {}
    }
    if (await appDatabase.hasPendingSyncForTable('favorites')) {
      await syncService.syncPendingChanges();
      if (await appDatabase.hasPendingSyncForTable('favorites')) {
        final cached = await appDatabase.getAllCachedFavorites();
        final ids = cached.map((e) => e.recipeId).toSet();
        _cachedFavIds = ids;
        _cachedFavIdsAt = DateTime.now();
        return Right(Set<String>.of(ids));
      }
    }
    try {
      final response = await supabaseClient
          .from('favorites')
          .select('recipe_id')
          .eq('household_id', userId);

      final ids = (response as List<dynamic>)
          .map((e) => e['recipe_id'] as String)
          .toSet();

      _cachedFavIds = ids;
      _cachedFavIdsAt = DateTime.now();
      return Right(Set<String>.of(ids));
    } on PostgrestException catch (e) {
      return Left(ErrorModel(errorMessage: e.message));
    } catch (_) {
      return const Right({});
    }
  }

  @override
  Future<Either<ErrorModel, List<RecipeModel>>> getFavoriteRecipes() async {
    final userId = _userId;
    if (userId == null) return const Right([]);

    if (_cachedFavRecipesUserId == userId &&
        _cachedFavRecipes != null &&
        _cachedFavRecipesAt != null &&
        DateTime.now().difference(_cachedFavRecipesAt!) < _favIdsCacheTtl) {
      return Right(List<RecipeModel>.of(_cachedFavRecipes!));
    }

    if (_inFlightFavRecipes != null && _cachedFavRecipesUserId == userId) {
      return _inFlightFavRecipes!;
    }

    if (_cachedFavRecipesUserId != userId) {
      _cachedFavRecipes = null;
      _cachedFavRecipesAt = null;
    }
    _cachedFavRecipesUserId = userId;
    final future = _fetchFavoriteRecipes(userId);
    _inFlightFavRecipes = future;
    try {
      return await future;
    } finally {
      if (identical(_inFlightFavRecipes, future)) {
        _inFlightFavRecipes = null;
      }
    }
  }

  Future<Either<ErrorModel, List<RecipeModel>>> _fetchFavoriteRecipes(
    String userId,
  ) async {
    // 1) If offline, read immediately from Drift (0ms, no Supabase warnings!)
    if (!await connectivityService.isConnected) {
      final cached = await appDatabase.getAllCachedFavorites();
      final recipes = cached
          .map((row) => RecipeModel.fromJson(
                jsonDecode(row.recipeJson) as Map<String, dynamic>,
              ))
          .toList();
      _cachedFavRecipes = recipes;
      _cachedFavRecipesAt = DateTime.now();
      return Right(recipes);
    }

    // 2) Wait for any in-flight optimistic toggle before pulling fresh data
    if (_pendingRemoteMutation != null) {
      try {
        await _pendingRemoteMutation;
      } catch (_) {}
    }

    // 3) Push any pending offline edits to Supabase BEFORE pulling fresh data
    if (await appDatabase.hasPendingSyncForTable('favorites')) {
      await syncService.syncPendingChanges();
      if (await appDatabase.hasPendingSyncForTable('favorites')) {
        final cached = await appDatabase.getAllCachedFavorites();
        final recipes = cached
            .map((row) => RecipeModel.fromJson(
                  jsonDecode(row.recipeJson) as Map<String, dynamic>,
                ))
            .toList();
        _cachedFavIdsUserId = userId;
        _cachedFavIds = recipes.map((r) => r.id).toSet();
        _cachedFavIdsAt = DateTime.now();
        _cachedFavRecipes = recipes;
        _cachedFavRecipesAt = DateTime.now();
        return Right(recipes);
      }
    }
    try {
      final response = await supabaseClient
          .from('favorites')
          .select('recipes(*, recipe_ingredients(*, ingredients(*)))')
          .eq('household_id', userId)
          .order('created_at', ascending: false);

      final rawRecipes = (response as List<dynamic>)
          .map((e) => (e as Map<String, dynamic>)['recipes'])
          .whereType<Map<String, dynamic>>()
          .toList();

      // Cache the raw recipe JSON locally so we don't need RecipeModel.toJson()
      final companions = rawRecipes.map((json) {
        return CachedFavoritesCompanion.insert(
          recipeId: json['id'] as String,
          recipeJson: jsonEncode(json),
        );
      }).toList();
      await appDatabase.replaceAllFavorites(companions);

      final models = rawRecipes.map(RecipeModel.fromJson).toList();
      _cachedFavIdsUserId = userId;
      _cachedFavIds = models.map((r) => r.id).toSet();
      _cachedFavIdsAt = DateTime.now();
      _cachedFavRecipes = models;
      _cachedFavRecipesAt = DateTime.now();
      return Right(models);
    } on PostgrestException catch (e) {
      return Left(ErrorModel(errorMessage: e.message));
    } catch (_) {
      final cached = await appDatabase.getAllCachedFavorites();
      if (cached.isNotEmpty) {
        final models = cached
            .map(
              (row) => RecipeModel.fromJson(
                jsonDecode(row.recipeJson) as Map<String, dynamic>,
              ),
            )
            .toList();
        _cachedFavRecipes = models;
        _cachedFavRecipesAt = DateTime.now();
        return Right(models);
      }
      return const Left(
        ErrorModel(
          errorMessage:
              'تعذر تحميل الوصفات المفضلة، تأكد من الاتصال بالإنترنت.',
        ),
      );
    }
  }

  @override
  Future<Either<ErrorModel, void>> toggleFavorite({
    required String recipeId,
    required bool isCurrentlyFavorite,
    RecipeModel? recipe,
  }) async {
    final userId = _userId;
    if (userId == null) {
      return const Left(ErrorModel(errorMessage: 'يرجى تسجيل الدخول أولاً.'));
    }

    // 1) Local-first update in Drift + RAM caches + notify listeners immediately
    if (_cachedFavIdsUserId == userId && _cachedFavIds != null) {
      if (isCurrentlyFavorite) {
        _cachedFavIds!.remove(recipeId);
      } else {
        _cachedFavIds!.add(recipeId);
      }
      _cachedFavIdsAt = DateTime.now();
    }
    if (_cachedFavRecipesUserId == userId && _cachedFavRecipes != null) {
      if (isCurrentlyFavorite) {
        _cachedFavRecipes =
            _cachedFavRecipes!.where((r) => r.id != recipeId).toList();
        _cachedFavRecipesAt = DateTime.now();
      } else if (recipe != null) {
        _cachedFavRecipes = [
          recipe,
          ..._cachedFavRecipes!.where((r) => r.id != recipeId),
        ];
        _cachedFavRecipesAt = DateTime.now();
      } else {
        _cachedFavRecipes = null;
        _cachedFavRecipesAt = null;
      }
    }
    if (isCurrentlyFavorite) {
      await appDatabase.deleteCachedFavorite(recipeId);
    } else if (recipe != null) {
      await appDatabase.upsertCachedFavorite(
        CachedFavoritesCompanion.insert(
          recipeId: recipeId,
          recipeJson: jsonEncode(recipe.toJson()),
        ),
      );
    }
    _changesController.add((
      recipeId: recipeId,
      isFavorite: !isCurrentlyFavorite,
      recipe: recipe,
    ));

    final payload = <String, dynamic>{
      'household_id': userId,
      'recipe_id': recipeId,
    };

    // 2) Persist to Supabase in background (instant heart toggle, outbox fallback)
    _trackRemoteMutation(() async {
      if (!await connectivityService.isConnected) {
        await appDatabase.enqueueSync(
          tableName: 'favorites',
          operation: isCurrentlyFavorite ? 'delete' : 'upsert',
          recordId: recipeId,
          payload: isCurrentlyFavorite ? null : jsonEncode(payload),
        );
        return;
      }

      try {
        if (isCurrentlyFavorite) {
          await supabaseClient
              .from('favorites')
              .delete()
              .eq('household_id', userId)
              .eq('recipe_id', recipeId);
        } else {
          await supabaseClient.from('favorites').upsert(payload);
        }
      } catch (_) {
        await appDatabase.enqueueSync(
          tableName: 'favorites',
          operation: isCurrentlyFavorite ? 'delete' : 'upsert',
          recordId: recipeId,
          payload: isCurrentlyFavorite ? null : jsonEncode(payload),
        );
      }
    });

    return const Right(null);
  }
}
