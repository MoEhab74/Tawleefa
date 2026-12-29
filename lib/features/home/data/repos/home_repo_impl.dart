import 'package:dartz/dartz.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:tadbirrah/core/errors/errors/error_model.dart';
import 'package:tadbirrah/features/home/data/models/recipe_model.dart';
import 'package:tadbirrah/features/home/data/repos/home_repo.dart';

class HomeRepoImpl implements HomeRepo {
  final SupabaseClient supabaseClient;

  static const _catalogCacheTtl = Duration(minutes: 10);
  static const _mealLogsCacheTtl = Duration(seconds: 5);

  List<RecipeModel>? _cachedRecipes;
  DateTime? _recipesFetchedAt;
  Future<Either<ErrorModel, List<RecipeModel>>>? _inFlightRecipes;

  String? _cachedMealLogsUserId;
  Set<String>? _cachedMealLogIds;
  DateTime? _mealLogsFetchedAt;
  Future<Either<ErrorModel, Set<String>>>? _inFlightMealLogs;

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
  Future<Either<ErrorModel, Set<String>>> getRecentMealLogIds({
    int days = 7,
  }) async {
    final userId = _userId;
    if (userId == null) return const Right({});

    if (days == 7 &&
        _cachedMealLogsUserId == userId &&
        _cachedMealLogIds != null &&
        _mealLogsFetchedAt != null &&
        DateTime.now().difference(_mealLogsFetchedAt!) < _mealLogsCacheTtl) {
      return Right(_cachedMealLogIds!);
    }

    if (days == 7 &&
        _inFlightMealLogs != null &&
        _cachedMealLogsUserId == userId) {
      return _inFlightMealLogs!;
    }

    final future = _fetchRecentMealLogIds(userId: userId, days: days);
    if (days == 7) {
      _cachedMealLogsUserId = userId;
      _inFlightMealLogs = future;
    }
    try {
      return await future;
    } finally {
      if (days == 7 && identical(_inFlightMealLogs, future)) {
        _inFlightMealLogs = null;
      }
    }
  }

  Future<Either<ErrorModel, Set<String>>> _fetchRecentMealLogIds({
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
          .select('recipe_id')
          .eq('household_id', userId)
          .gte('cooked_at', cutoff);

      final ids = (response as List<dynamic>)
          .map((e) => e['recipe_id'] as String)
          .toSet();

      if (days == 7) {
        _cachedMealLogIds = ids;
        _mealLogsFetchedAt = DateTime.now();
      }
      return Right(ids);
    } on PostgrestException catch (e) {
      return Left(ErrorModel(errorMessage: e.message));
    } catch (_) {
      return const Right({});
    }
  }
}
