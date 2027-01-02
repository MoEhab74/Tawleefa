import 'package:dartz/dartz.dart';
import 'package:tadbirrah/core/errors/errors/error_model.dart';
import 'package:tadbirrah/features/home/data/models/recipe_model.dart';

typedef FavoriteChangeEvent = ({
  String recipeId,
  bool isFavorite,
  RecipeModel? recipe,
});

abstract class FavoritesRepo {
  Stream<FavoriteChangeEvent> get onFavoritesChanged;

  /// Synchronous in-memory lookup (0ms) to avoid UI flicker when opening screens.
  /// Returns `null` if favorites have not been loaded in this session yet.
  bool? getCachedIsFavorite(String recipeId);

  Future<Either<ErrorModel, Set<String>>> getFavoriteRecipeIds();

  Future<Either<ErrorModel, List<RecipeModel>>> getFavoriteRecipes();

  Future<Either<ErrorModel, void>> toggleFavorite({
    required String recipeId,
    required bool isCurrentlyFavorite,
    RecipeModel? recipe,
  });

  /// Clears user-specific in-memory favorites cache on logout / account switch.
  void clearMemoryCache();
}
