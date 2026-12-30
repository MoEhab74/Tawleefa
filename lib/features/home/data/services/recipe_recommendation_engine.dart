import 'package:tadbirrah/core/functions/pantry_unit_converter.dart';
import 'package:tadbirrah/core/shared/household/data/models/household_model.dart';
import 'package:tadbirrah/features/home/data/models/recipe_model.dart';
import 'package:tadbirrah/features/home/data/models/recommended_recipe_model.dart';
import 'package:tadbirrah/features/home/data/services/recommendation/diversity_reranker.dart';
import 'package:tadbirrah/features/home/data/services/recommendation/household_taste_profile.dart';
import 'package:tadbirrah/features/home/data/services/recommendation/hybrid_recipe_scorer.dart';
import 'package:tadbirrah/features/home/data/services/recommendation/pantry_evaluator.dart';
import 'package:tadbirrah/features/home/data/services/recommendation/recommendation_context.dart';
import 'package:tadbirrah/features/home/data/services/recommendation/recommendation_explainer.dart';
import 'package:tadbirrah/features/home/data/services/recommendation/side_dish_pairing_scorer.dart';
import 'package:tadbirrah/features/kitchen/data/models/pantry_item_model.dart';

export 'package:tadbirrah/features/home/data/services/recommendation/recommendation_context.dart';
export 'package:tadbirrah/features/home/data/services/recommendation/score_breakdown.dart';

/// Hybrid Recommendation Engine Facade orchestrating:
/// 0. HouseholdTasteProfile (content-based learning from favorites + meal logs)
/// 1. HardConstraintFilter (disliked required ingredients only)
/// 2. PantryEvaluator (fractional pantry coverage + rescue urgency)
/// 3. HybridRecipeScorer (soft budget +20%, utility curves, time-decay, mood)
/// 4. DiversityReranker (MMR-style category/ingredient diversity + smart shuffle)
/// 5. RecommendationExplainer (up to 2 transparent reason badges per card)
class RecipeRecommendationEngine {
  final PantryEvaluator _pantryEvaluator;
  final HybridRecipeScorer _scorer;
  final DiversityReranker _reranker;
  final RecommendationExplainer _explainer;
  final SideDishPairingScorer _sidePairingScorer;

  const RecipeRecommendationEngine({
    PantryEvaluator pantryEvaluator = const PantryEvaluator(),
    HybridRecipeScorer scorer = const HybridRecipeScorer(),
    DiversityReranker reranker = const DiversityReranker(),
    RecommendationExplainer explainer = const RecommendationExplainer(),
    SideDishPairingScorer sidePairingScorer = const SideDishPairingScorer(),
  })  : _pantryEvaluator = pantryEvaluator,
        _scorer = scorer,
        _reranker = reranker,
        _explainer = explainer,
        _sidePairingScorer = sidePairingScorer;

  /// Evaluates a list of recipes against the household's pantry & family size
  /// without filtering out disliked or over-budget recipes (ideal for Favorites).
  List<RecommendedRecipeModel> evaluateRecipes({
    required List<RecipeModel> recipes,
    required HouseholdModel household,
    required List<PantryItemModel> pantryItems,
    DateTime? now,
  }) {
    final pantryByIngredient = groupPantryByIngredientId(
      pantryItems,
      referenceTime: now,
    );
    final expiringMap = _pantryEvaluator.buildExpiringMap(
      pantryItems,
      referenceTime: now,
    );

    return recipes.map((recipe) {
      final eval = _pantryEvaluator.evaluate(
        recipe: recipe,
        familySize: household.familySize,
        pantryByIngredient: pantryByIngredient,
        expiringByIngredient: expiringMap,
      );
      return RecommendedRecipeModel(
        recipe: eval.recipe,
        availableCount: eval.availableCount,
        totalRequiredCount: eval.totalRequiredCount,
        matchPercent: eval.weightedMatchPercent,
        missingCostEgp: eval.missingCostEgp,
        missingIngredientNames: eval.missingIngredientNames,
        rescuedIngredientNames: eval.rescuedIngredientNames,
      );
    }).toList();
  }

  /// Full Hybrid Pipeline entry point accepting a rich [RecommendationContext].
  List<RecommendedRecipeModel> recommendWithContext({
    required List<RecipeModel> allRecipes,
    required RecommendationContext context,
  }) {
    if (allRecipes.isEmpty) return const [];

    final household = context.household;
    final dislikedIds = household.dislikedIngredientIds.toSet();
    final pantryByIngredient = groupPantryByIngredientId(
      context.pantryItems,
      referenceTime: context.referenceTime,
    );
    final expiringMap = _pantryEvaluator.buildExpiringMap(
      context.pantryItems,
      referenceTime: context.referenceTime,
    );

    // Stage 0: Build Content-Based Household Taste Profile
    final tasteProfile = HouseholdTasteProfile.build(
      household: household,
      allRecipes: allRecipes,
      favoriteRecipeIds: context.favoriteRecipeIds,
      mealHistory: context.mealHistory,
    );

    final scoredCandidates = <ScoredRecipeCandidate>[];

    for (final recipe in allRecipes) {
      // Stage 1: Hard Filter — enforce selected meal type (breakfast/lunch/dinner/side)
      // and skip recipes whose required ingredients include a disliked ingredient.
      if (context.mealType != null &&
          !recipe.supportsMealType(context.mealType!.dbValue)) {
        continue;
      }

      final hasDisliked = recipe.ingredients.any(
        (ing) => !ing.isOptional && dislikedIds.contains(ing.ingredientId),
      );
      if (hasDisliked) continue;

      // Stage 2: Fractional Pantry & Expiring Rescue Evaluation
      final evaluation = _pantryEvaluator.evaluate(
        recipe: recipe,
        familySize: household.familySize,
        pantryByIngredient: pantryByIngredient,
        expiringByIngredient: expiringMap,
      );

      // Stage 3: Hybrid Soft-Utility + Content + Context Scoring
      final scored = _scorer.score(
        evaluation: evaluation,
        context: context,
        tasteProfile: tasteProfile,
      );

      scoredCandidates.add(scored);
    }

    // Stage 4: MMR Diversity Re-ranking & Soft-Budget Filtering
    final ranked = _reranker.rerank(
      candidates: scoredCandidates,
      enableDiversity: context.enableDiversity,
      shuffleSeed: context.shuffleSeed,
    );

    // Stage 5: Explainability & Final Model Assembly
    return ranked.map((candidate) {
      final eval = candidate.evaluation;
      final reasons = _explainer.explain(
        candidate: candidate,
        context: context,
      );
      return RecommendedRecipeModel(
        recipe: eval.recipe,
        availableCount: eval.availableCount,
        totalRequiredCount: eval.totalRequiredCount,
        matchPercent: eval.weightedMatchPercent,
        missingCostEgp: eval.missingCostEgp,
        missingIngredientNames: eval.missingIngredientNames,
        rescuedIngredientNames: eval.rescuedIngredientNames,
        score: candidate.score,
        budgetStatus: candidate.budgetStatus,
        overBudgetAmountEgp: candidate.overBudgetAmountEgp,
        reasons: reasons,
        scoreBreakdown: candidate.breakdown,
      );
    }).toList();
  }

  /// Backward-compatible convenience entry point used across Cubits and Services.
  List<RecommendedRecipeModel> recommend({
    required List<RecipeModel> allRecipes,
    required HouseholdModel household,
    required List<PantryItemModel> pantryItems,
    Set<String> recentMealLogRecipeIds = const {},
    List<MealLogSummary> mealHistory = const [],
    Set<String> favoriteRecipeIds = const {},
    Set<String> skippedRecipeIds = const {},
    Set<String> recentlyShownRecipeIds = const {},
    double? budgetOverride,
    MealType? mealType,
    RecommendationMood mood = RecommendationMood.balanced,
    int shuffleSeed = 0,
    bool enableDiversity = true,
    DateTime? now,
  }) {
    return recommendWithContext(
      allRecipes: allRecipes,
      context: RecommendationContext(
        household: household,
        pantryItems: pantryItems,
        mealHistory: mealHistory,
        recentMealLogRecipeIds: recentMealLogRecipeIds,
        favoriteRecipeIds: favoriteRecipeIds,
        skippedRecipeIds: skippedRecipeIds,
        recentlyShownRecipeIds: recentlyShownRecipeIds,
        budgetOverride: budgetOverride,
        mealType: mealType,
        mood: mood,
        shuffleSeed: shuffleSeed,
        enableDiversity: enableDiversity,
        now: now,
      ),
    );
  }

  /// Suggests up to [maxResults] side dishes / salads / soups (`MealType.side`)
  /// tailored to [mainRecipe] using Egyptian culinary pairing rules, clash
  /// avoidance, strict side-role diversity (never two soups together), and
  /// personalized pantry readiness / cost.
  List<RecommendedRecipeModel> recommendSidePairings({
    required RecipeModel mainRecipe,
    required List<RecipeModel> allRecipes,
    required HouseholdModel household,
    required List<PantryItemModel> pantryItems,
    Set<String> favoriteRecipeIds = const {},
    int maxResults = 3,
    DateTime? now,
  }) {
    if (!mainRecipe.isMainLunch || mainRecipe.isSideDish) return const [];

    final sidePool = allRecipes
        .where(
          (r) =>
              r.id != mainRecipe.id &&
              r.supportsMealType(MealType.side.dbValue),
        )
        .toList();
    if (sidePool.isEmpty) return const [];

    final evaluated = recommend(
      allRecipes: sidePool,
      household: household,
      pantryItems: pantryItems,
      favoriteRecipeIds: favoriteRecipeIds,
      mealType: MealType.side,
      mood: RecommendationMood.superEconomical,
      enableDiversity: false,
      now: now,
    );

    return _sidePairingScorer.rankAndDiversify(
      mainRecipe: mainRecipe,
      evaluatedSides: evaluated,
      maxResults: maxResults,
    );
  }

  /// Finds the best recipe that uses a specific expiring [ingredientId].
  /// Prefers main dishes (`!isSideDish`) where it is a required ingredient,
  /// falling back to optional or side dishes only if no main dish uses it.
  RecommendedRecipeModel? findBestRescueRecipeForIngredient({
    required String ingredientId,
    required List<RecipeModel> allRecipes,
    required HouseholdModel household,
    required List<PantryItemModel> pantryItems,
    Set<String> recentMealLogRecipeIds = const {},
    List<MealLogSummary> mealHistory = const [],
    Set<String> favoriteRecipeIds = const {},
    DateTime? now,
  }) {
    final allRequired = allRecipes
        .where((r) => r.ingredients
            .any((ing) => !ing.isOptional && ing.ingredientId == ingredientId))
        .toList();
    final mainRequired = allRequired.where((r) => !r.isSideDish).toList();

    final allAny = allRecipes
        .where((r) =>
            r.ingredients.any((ing) => ing.ingredientId == ingredientId))
        .toList();
    final mainAny = allAny.where((r) => !r.isSideDish).toList();

    final pool = mainRequired.isNotEmpty
        ? mainRequired
        : mainAny.isNotEmpty
            ? mainAny
            : allRequired.isNotEmpty
                ? allRequired
                : allAny;

    if (pool.isEmpty) return null;

    final ranked = recommend(
      allRecipes: pool,
      household: household,
      pantryItems: pantryItems,
      recentMealLogRecipeIds: recentMealLogRecipeIds,
      mealHistory: mealHistory,
      favoriteRecipeIds: favoriteRecipeIds,
      mood: RecommendationMood.pantryRescue,
      enableDiversity: false,
      now: now,
    );
    return ranked.isNotEmpty ? ranked.first : null;
  }
}
