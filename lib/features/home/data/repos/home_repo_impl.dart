import 'package:dartz/dartz.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:tadbirrah/core/errors/errors/error_model.dart';
import 'package:tadbirrah/features/home/data/models/recipe_model.dart';
import 'package:tadbirrah/features/home/data/repos/home_repo.dart';
import 'package:tadbirrah/features/home/data/services/recommendation/recommendation_context.dart';

class HomeRepoImpl implements HomeRepo {
  final SupabaseClient supabaseClient;

  static const _catalogCacheTtl = Duration(minutes: 10);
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

  @override
  Future<Either<ErrorModel, List<RecipeModel>>>
      getAllRecipesWithIngredients() async {
    if (_cachedRecipes != null &&
        _recipesFetchedAt != null &&
        DateTime.now().difference(_recipesFetchedAt!) < _catalogCacheTtl) {
      return Right(_cachedRecipes!);
    }

    // Deduplicate simultaneous catalog queries (e.g. Home + Family at startup).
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

      final recipes = (response as List<dynamic>)
          .map((e) => RecipeModel.fromJson(e as Map<String, dynamic>))
          .toList();

      _cachedRecipes = recipes;
      _recipesFetchedAt = DateTime.now();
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
