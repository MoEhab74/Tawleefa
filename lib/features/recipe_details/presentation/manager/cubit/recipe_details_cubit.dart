import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:tadbirrah/core/functions/pantry_unit_converter.dart';
import 'package:tadbirrah/core/shared/household/data/models/household_model.dart';
import 'package:tadbirrah/core/shared/household/data/repos/household_repo.dart';
import 'package:tadbirrah/features/favorites/data/repos/favorites_repo.dart';
import 'package:tadbirrah/features/home/data/models/recipe_ingredient_model.dart';
import 'package:tadbirrah/features/home/data/models/recipe_model.dart';
import 'package:tadbirrah/features/home/data/models/recommended_recipe_model.dart';
import 'package:tadbirrah/features/home/data/repos/home_repo.dart';
import 'package:tadbirrah/features/home/data/services/recipe_recommendation_engine.dart';
import 'package:tadbirrah/features/kitchen/data/models/pantry_item_model.dart';
import 'package:tadbirrah/features/kitchen/data/repos/kitchen_repo.dart';
import 'package:tadbirrah/features/recipe_details/data/models/cooking_note_model.dart';
import 'package:tadbirrah/features/recipe_details/data/repos/recipe_details_repo.dart';
import 'package:tadbirrah/features/shopping_list/data/repos/shopping_repo.dart';

part 'recipe_details_state.dart';

class RecipeDetailsCubit extends Cubit<RecipeDetailsState> {
  final RecipeDetailsRepo recipeDetailsRepo;
  final HouseholdRepo householdRepo;
  final KitchenRepo kitchenRepo;
  final FavoritesRepo favoritesRepo;
  final ShoppingRepo shoppingRepo;
  final HomeRepo homeRepo;
  final RecipeRecommendationEngine recommendationEngine;

  RecipeDetailsCubit({
    required this.recipeDetailsRepo,
    required this.householdRepo,
    required this.kitchenRepo,
    required this.favoritesRepo,
    required this.shoppingRepo,
    required this.homeRepo,
    required this.recommendationEngine,
  }) : super(const RecipeDetailsState());

  bool _userToggledFavoriteDuringLoad = false;
  bool _allowSidePairings = true;
  MealType? _mealType;

  MealType? get mealType => _mealType;

  Future<void> loadRecipe(
    RecipeModel recipe, {
    bool preserveServings = false,
    bool? initialIsFavorite,
    bool? showSidePairings,
    MealType? mealType,
  }) async {
    _userToggledFavoriteDuringLoad = false;
    if (showSidePairings != null) {
      _allowSidePairings = showSidePairings;
    }
    if (mealType != null) {
      _mealType = mealType;
    }

    // Phase 0 (0ms synchronous hydration): populate favorite status, servings,
    // and pantry immediately from in-memory repo caches so the very first frame
    // of the OpenContainer animation renders with accurate data (zero flicker!).
    final cachedHousehold = householdRepo.cachedHousehold;
    final syncServings = preserveServings
        ? state.servings
        : (cachedHousehold != null && cachedHousehold.familySize > 0
            ? cachedHousehold.familySize.clamp(1, 12)
            : (recipe.baseServings > 0 ? recipe.baseServings : 4));

    final syncIsFav = initialIsFavorite ??
        favoritesRepo.getCachedIsFavorite(recipe.id) ??
        state.isFavorite;

    final syncPantryItems = kitchenRepo.cachedPantryItemsSync;
    final syncPantryMap = syncPantryItems != null
        ? groupPantryByIngredientId(syncPantryItems)
        : state.pantryByIngredient;

    emit(state.copyWith(
      recipe: recipe,
      servings: syncServings,
      pantryByIngredient: syncPantryMap,
      isFavorite: syncIsFav,
      isLoading: true,
      clearError: true,
      clearFeedback: true,
    ));

    // Phase 1: if in-memory pantry was cold, hydrate from Drift (~2ms) before
    // waiting on slower network calls (notes / cookedToday).
    if (syncPantryItems == null) {
      final localPantry = await kitchenRepo.getCachedPantryItems();
      if (isClosed) return;
      if (localPantry.isNotEmpty) {
        emit(state.copyWith(
          pantryByIngredient: groupPantryByIngredientId(localPantry),
        ));
      }
    }

    // Phase 2: fetch/refresh remote details in parallel without blocking Frame 0.
    final householdFuture = householdRepo.getHousehold();
    final pantryFuture = () async {
      final cached = await kitchenRepo.getCachedPantryItems();
      if (cached.isNotEmpty) return cached;
      final res = await kitchenRepo.getPantryItems();
      return res.getOrElse(() => const <PantryItemModel>[]);
    }();
    final favoritesFuture = favoritesRepo.getFavoriteRecipeIds();
    final notesFuture = recipeDetailsRepo.getCookingNotes(recipe.id);
    final cookedTodayFuture = recipeDetailsRepo.isCookedToday(recipe.id);
    final shoppingFuture = shoppingRepo.getItems();
    final shouldLoadSides =
        _allowSidePairings && recipe.isMainLunch && !recipe.isSideDish;
    final catalogFuture =
        shouldLoadSides ? homeRepo.getAllRecipesWithIngredients() : null;

    final householdRes = await householdFuture;
    final pantryItems = await pantryFuture;
    final favoritesRes = await favoritesFuture;
    final notesRes = await notesFuture;
    final cookedTodayRes = await cookedTodayFuture;
    final shoppingRes = await shoppingFuture;
    final catalogRes = catalogFuture != null ? await catalogFuture : null;

    if (isClosed) return;

    HouseholdModel resolvedHousehold =
        cachedHousehold ?? const HouseholdModel(id: '');
    int resolvedServings = state.servings;
    householdRes.fold(
      (_) {},
      (household) {
        resolvedHousehold = household;
        if (!preserveServings &&
            state.servings == syncServings &&
            household.familySize > 0) {
          resolvedServings = household.familySize.clamp(1, 12);
        }
      },
    );

    final Map<String, List<PantryItemModel>> pantryByIngredient =
        groupPantryByIngredientId(pantryItems);

    Set<String> favIds = const {};
    bool isFav = state.isFavorite;
    favoritesRes.fold(
      (_) {},
      (ids) {
        favIds = ids;
        if (!_userToggledFavoriteDuringLoad) {
          isFav = ids.contains(recipe.id);
        }
      },
    );

    List<RecommendedRecipeModel> suggestedSides = const [];
    if (shouldLoadSides && catalogRes != null) {
      catalogRes.fold(
        (_) {},
        (allRecipes) {
          suggestedSides = recommendationEngine.recommendSidePairings(
            mainRecipe: recipe,
            allRecipes: allRecipes,
            household: resolvedHousehold,
            pantryItems: pantryItems,
            favoriteRecipeIds: favIds,
            maxResults: 3,
          );
        },
      );
    }

    List<CookingNoteModel> notes = const [];
    notesRes.fold(
      (_) {},
      (list) => notes = list,
    );

    bool cookedToday = false;
    cookedTodayRes.fold(
      (_) {},
      (logged) => cookedToday = logged,
    );

    final Set<String> shoppingIds = {};
    shoppingRes.fold(
      (_) {},
      (items) {
        for (final item in items) {
          shoppingIds.add(item.ingredientId);
        }
      },
    );

    emit(state.copyWith(
      servings: resolvedServings,
      pantryByIngredient: pantryByIngredient,
      shoppingItemIds: shoppingIds,
      isFavorite: isFav,
      notes: notes,
      suggestedSides: suggestedSides,
      isCookedToday: cookedToday,
      isLoading: false,
    ));
  }

  /// Temporary per-recipe servings change (does not modify household profile).
  void changeServings(int delta) {
    final next = (state.servings + delta).clamp(1, 12);
    if (next == state.servings) return;
    emit(state.copyWith(
      servings: next,
      clearFeedback: true,
      clearError: true,
    ));
  }

  Future<void> toggleFavorite() async {
    final recipe = state.recipe;
    if (recipe == null) return;

    _userToggledFavoriteDuringLoad = true;
    final previous = state.isFavorite;
    emit(state.copyWith(
      isFavorite: !previous,
      clearError: true,
      clearFeedback: true,
    ));

    final result = await favoritesRepo.toggleFavorite(
      recipeId: recipe.id,
      isCurrentlyFavorite: previous,
      recipe: recipe,
    );

    if (isClosed) return;

    result.fold(
      (err) => emit(state.copyWith(
        isFavorite: previous,
        errorMessage: err.errorMessage,
      )),
      (_) {},
    );
  }

  Future<void> addNote(String content) async {
    final recipe = state.recipe;
    final trimmed = content.trim();
    if (recipe == null || trimmed.isEmpty) return;

    emit(state.copyWith(
      isSavingNote: true,
      clearError: true,
      clearFeedback: true,
    ));

    final result = await recipeDetailsRepo.addCookingNote(
      recipeId: recipe.id,
      content: trimmed,
    );

    if (isClosed) return;

    result.fold(
      (err) => emit(state.copyWith(
        isSavingNote: false,
        errorMessage: err.errorMessage,
      )),
      (newNote) => emit(state.copyWith(
        isSavingNote: false,
        notes: [newNote, ...state.notes],
      )),
    );
  }

  Future<void> deleteNote(String noteId) async {
    final previousNotes = state.notes;
    emit(state.copyWith(
      notes: previousNotes.where((n) => n.id != noteId).toList(),
      clearError: true,
      clearFeedback: true,
    ));

    final result = await recipeDetailsRepo.deleteCookingNote(noteId);
    if (isClosed) return;

    result.fold(
      (err) => emit(state.copyWith(
        notes: previousNotes,
        errorMessage: err.errorMessage,
      )),
      (_) {},
    );
  }

  bool get hasPantryIngredientsForRecipe {
    final recipe = state.recipe;
    if (recipe == null) return false;
    return recipe.ingredients.any(
      (ing) =>
          (state.pantryByIngredient[ing.ingredientId] ?? const []).isNotEmpty,
    );
  }

  Future<bool> markCookedToday({required String successMessage}) async {
    final recipe = state.recipe;
    if (recipe == null || state.isLoggingMeal || state.isCookedToday) {
      return false;
    }

    emit(state.copyWith(
      isLoggingMeal: true,
      clearError: true,
      clearFeedback: true,
    ));

    final result = await recipeDetailsRepo.logMealCookedToday(
      recipe.id,
      mealType: _mealType,
      recipe: recipe,
    );
    if (isClosed) return false;

    return result.fold(
      (err) {
        emit(state.copyWith(
          isLoggingMeal: false,
          errorMessage: err.errorMessage,
        ));
        return false;
      },
      (_) {
        emit(state.copyWith(
          isLoggingMeal: false,
          isCookedToday: true,
          feedbackMessage: successMessage,
        ));
        return true;
      },
    );
  }

  /// Deducts scaled recipe ingredients from the pantry and refreshes the
  /// displayed availability state on the details screen.
  Future<int> deductUsedIngredientsFromPantry() async {
    final recipe = state.recipe;
    if (recipe == null) return 0;

    final deductRes = await kitchenRepo.deductRecipeIngredients(
      recipe: recipe,
      servings: state.servings,
    );
    if (isClosed) return 0;

    final deductedCount = deductRes.fold((_) => 0, (count) => count);
    if (deductedCount > 0) {
      final items = kitchenRepo.cachedPantryItemsSync ??
          await kitchenRepo.getCachedPantryItems();
      if (isClosed) return deductedCount;
      emit(state.copyWith(
        pantryByIngredient: groupPantryByIngredientId(items),
      ));
    }
    return deductedCount;
  }
}
