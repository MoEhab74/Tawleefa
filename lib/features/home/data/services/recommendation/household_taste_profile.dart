import 'package:tadbirrah/core/shared/household/data/models/household_model.dart';
import 'package:tadbirrah/features/home/data/models/recipe_model.dart';
import 'package:tadbirrah/features/home/data/services/recommendation/recommendation_context.dart';

/// Content-based taste profile built on-the-fly from a household's explicit
/// preferences, saved favorites, and historical meal logs (zero DB migration).
class HouseholdTasteProfile {
  /// Normalized affinity per recipe category in `[0.0, 1.0]`.
  final Map<String, double> categoryAffinity;

  /// Normalized affinity per ingredient ID in `[0.0, 1.0]`.
  final Map<String, double> ingredientAffinity;

  /// Total number of times each recipe was cooked in the history window.
  final Map<String, int> cookCountByRecipe;

  /// Most recent cook date per recipe ID.
  final Map<String, DateTime> lastCookedAtByRecipe;

  /// Whether the household has any historical cooking logs.
  final bool hasHistory;

  const HouseholdTasteProfile({
    this.categoryAffinity = const {},
    this.ingredientAffinity = const {},
    this.cookCountByRecipe = const {},
    this.lastCookedAtByRecipe = const {},
    this.hasHistory = false,
  });

  factory HouseholdTasteProfile.build({
    required HouseholdModel household,
    required List<RecipeModel> allRecipes,
    required Set<String> favoriteRecipeIds,
    required List<MealLogSummary> mealHistory,
  }) {
    final recipeById = {for (final r in allRecipes) r.id: r};

    final rawCategoryWeights = <String, double>{};
    final rawIngredientWeights = <String, double>{};
    final cookCounts = <String, int>{};
    final lastCooked = <String, DateTime>{};

    // 1. Explicit preferred categories from household profile
    for (final cat in household.preferredCategories) {
      if (cat.isEmpty) continue;
      rawCategoryWeights[cat] = (rawCategoryWeights[cat] ?? 0) + 1.8;
    }

    // 2. Implicit positive signal from favorites
    for (final favId in favoriteRecipeIds) {
      final recipe = recipeById[favId];
      if (recipe == null) continue;
      if (recipe.category.isNotEmpty) {
        rawCategoryWeights[recipe.category] =
            (rawCategoryWeights[recipe.category] ?? 0) + 1.2;
      }
      for (final ing in recipe.ingredients) {
        if (ing.isOptional) continue;
        rawIngredientWeights[ing.ingredientId] =
            (rawIngredientWeights[ing.ingredientId] ?? 0) + 1.0;
      }
    }

    // 3. Implicit positive signal from meal history (last 60 days)
    for (final log in mealHistory) {
      cookCounts[log.recipeId] = (cookCounts[log.recipeId] ?? 0) + 1;
      final existingDate = lastCooked[log.recipeId];
      if (existingDate == null || log.cookedAt.isAfter(existingDate)) {
        lastCooked[log.recipeId] = log.cookedAt;
      }

      final recipe = recipeById[log.recipeId];
      if (recipe == null) continue;
      if (recipe.category.isNotEmpty) {
        rawCategoryWeights[recipe.category] =
            (rawCategoryWeights[recipe.category] ?? 0) + 0.85;
      }
      for (final ing in recipe.ingredients) {
        if (ing.isOptional) continue;
        rawIngredientWeights[ing.ingredientId] =
            (rawIngredientWeights[ing.ingredientId] ?? 0) + 0.7;
      }
    }

    return HouseholdTasteProfile(
      categoryAffinity: _normalizeWithSmoothing(
        rawCategoryWeights,
        smoothingFloor: 3.0,
      ),
      ingredientAffinity: _normalizeWithSmoothing(
        rawIngredientWeights,
        smoothingFloor: 2.5,
      ),
      cookCountByRecipe: cookCounts,
      lastCookedAtByRecipe: lastCooked,
      hasHistory: mealHistory.isNotEmpty,
    );
  }

  /// Mean learned affinity across a recipe's required ingredients (`0.0..1.0`).
  double ingredientAffinityFor(RecipeModel recipe) {
    if (ingredientAffinity.isEmpty) return 0;
    final required = recipe.ingredients.where((i) => !i.isOptional).toList();
    if (required.isEmpty) return 0;

    double sum = 0;
    for (final ing in required) {
      sum += ingredientAffinity[ing.ingredientId] ?? 0;
    }
    return (sum / required.length).clamp(0.0, 1.0);
  }

  bool hasNeverCooked(String recipeId) => !cookCountByRecipe.containsKey(recipeId);

  /// Confidence-smoothed normalization prevents a single logged meal from
  /// saturating affinity to 1.0 and overpowering recency or diversity.
  static Map<String, double> _normalizeWithSmoothing(
    Map<String, double> raw, {
    required double smoothingFloor,
  }) {
    if (raw.isEmpty) return const {};
    double maxVal = 0;
    for (final v in raw.values) {
      if (v > maxVal) maxVal = v;
    }
    if (maxVal <= 0) return const {};
    final denominator = maxVal > smoothingFloor ? maxVal : smoothingFloor;
    return {
      for (final entry in raw.entries)
        entry.key: (entry.value / denominator).clamp(0.0, 1.0),
    };
  }
}
