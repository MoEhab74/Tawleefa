import 'package:tadbirrah/features/home/data/services/recommendation/hybrid_recipe_scorer.dart';
import 'package:tadbirrah/features/home/data/services/recommendation/recommendation_context.dart';
import 'package:tadbirrah/features/home/data/services/recommendation/score_breakdown.dart';

/// Stage 5: Translates a recipe's [ScoreBreakdown] and evaluation into at most
/// 2 concise, human-friendly reasons explaining *why* it was recommended.
class RecommendationExplainer {
  const RecommendationExplainer();

  static const int maxReasons = 2;

  List<RecommendationReason> explain({
    required ScoredRecipeCandidate candidate,
    required RecommendationContext context,
  }) {
    final eval = candidate.evaluation;
    final recipe = eval.recipe;
    final breakdown = candidate.breakdown;
    final budget = context.effectiveBudget;

    final reasons = <RecommendationReason>[];

    // 1. Always surface soft-budget notice for full price transparency
    if (candidate.budgetStatus == BudgetStatus.slightlyOverBudget &&
        candidate.overBudgetAmountEgp > 0) {
      reasons.add(
        RecommendationReason(
          type: RecommendationReasonType.slightlyOverBudget,
          numericValue: candidate.overBudgetAmountEgp,
        ),
      );
    }

    // 2. Expiring ingredient rescue is high-value actionable context
    if (eval.rescuedIngredientNames.isNotEmpty) {
      reasons.add(
        RecommendationReason(
          type: RecommendationReasonType.rescuesExpiring,
          itemNames: eval.rescuedIngredientNames.take(2).toList(),
        ),
      );
    }

    if (reasons.length >= maxReasons) return reasons;

    // 3. Ready from pantry (0 EGP)
    if (eval.isFullyReady && eval.missingCostEgp == 0) {
      reasons.add(
        const RecommendationReason(
          type: RecommendationReasonType.readyFromPantry,
        ),
      );
    }

    if (reasons.length >= maxReasons) return reasons;

    // 4. Saved favorite
    if (candidate.isFavorite) {
      reasons.add(
        const RecommendationReason(
          type: RecommendationReasonType.familyFavorite,
        ),
      );
    }

    if (reasons.length >= maxReasons) return reasons;

    // 5. Quick meal (especially in Quick mood or <= 30 min)
    if (recipe.totalTimeMin <= 30 ||
        (context.mood == RecommendationMood.quick &&
            recipe.totalTimeMin <= 45)) {
      reasons.add(
        RecommendationReason(
          type: RecommendationReasonType.quickMeal,
          numericValue: recipe.totalTimeMin,
        ),
      );
    }

    if (reasons.length >= maxReasons) return reasons;

    // 6. Strong learned taste match
    if (breakdown.tasteScore >= 16.0) {
      reasons.add(
        const RecommendationReason(
          type: RecommendationReasonType.tasteMatch,
        ),
      );
    }

    if (reasons.length >= maxReasons) return reasons;

    // 7. Super economical / budget-friendly
    if (candidate.budgetStatus == BudgetStatus.withinBudget &&
        budget > 0 &&
        eval.missingCostEgp > 0 &&
        eval.missingCostEgp <= budget * 0.55) {
      reasons.add(
        const RecommendationReason(
          type: RecommendationReasonType.budgetFriendly,
        ),
      );
    }

    if (reasons.length >= maxReasons) return reasons;

    // 8. Discovery pick (untried meal)
    if (breakdown.explorationBonus > 0) {
      reasons.add(
        const RecommendationReason(
          type: RecommendationReasonType.newToTry,
        ),
      );
    }

    return reasons;
  }
}
