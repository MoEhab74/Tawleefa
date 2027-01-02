import 'package:dartz/dartz.dart';
import 'package:tadbirrah/core/errors/errors/error_model.dart';
import 'package:tadbirrah/features/home/data/models/recipe_model.dart';
import 'package:tadbirrah/features/home/data/services/recommendation/recommendation_context.dart';

abstract class HomeRepo {
  Stream<List<RecipeModel>> get onRecipesCatalogUpdated;

  Future<Either<ErrorModel, List<RecipeModel>>> getAllRecipesWithIngredients();

  Future<Either<ErrorModel, Set<String>>> getRecentMealLogIds({int days = 7});

  Future<Either<ErrorModel, List<MealLogSummary>>> getMealLogHistory({
    int days = 60,
  });

  /// Clears user-specific in-memory meal history cache on logout / account switch.
  void clearMemoryCache();
}
