import 'package:dartz/dartz.dart';
import 'package:tadbirrah/core/errors/errors/error_model.dart';
import 'package:tadbirrah/features/home/data/models/recipe_model.dart';
import 'package:tadbirrah/features/home/data/services/recommendation/recommendation_context.dart';
import 'package:tadbirrah/features/recipe_details/data/models/cooking_note_model.dart';

class MealLoggedEvent {
  final String recipeId;
  final MealType? mealType;
  final RecipeModel? recipe;

  const MealLoggedEvent({
    required this.recipeId,
    this.mealType,
    this.recipe,
  });
}

abstract class RecipeDetailsRepo {
  /// Emits a [MealLoggedEvent] whenever a meal is logged as cooked today.
  Stream<MealLoggedEvent> get onMealLogged;

  /// Emits whenever a cooking note is added or deleted so badges stay in sync.
  Stream<void> get onNotesChanged;

  Future<Either<ErrorModel, List<CookingNoteModel>>> getCookingNotes(
    String recipeId,
  );

  /// Returns the set of `recipeId`s that have at least one saved cooking note.
  Future<Either<ErrorModel, Set<String>>> getRecipeIdsWithNotes();

  Future<Either<ErrorModel, CookingNoteModel>> addCookingNote({
    required String recipeId,
    required String content,
  });

  Future<Either<ErrorModel, void>> deleteCookingNote(String noteId);

  Future<Either<ErrorModel, bool>> isCookedToday(String recipeId);

  Future<Either<ErrorModel, void>> logMealCookedToday(
    String recipeId, {
    MealType? mealType,
    RecipeModel? recipe,
  });

  /// Removes [recipeId] from today's in-memory cooked cache when a user
  /// deletes a meal log from Meal History.
  void clearCookedTodayCacheFor(String recipeId);

  /// Clears user-specific in-memory notes & cooked-today caches on logout.
  void clearMemoryCache();
}
