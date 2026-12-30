import 'dart:math' as math;

import 'package:tadbirrah/features/home/data/services/recommendation/household_taste_profile.dart';
import 'package:tadbirrah/features/home/data/services/recommendation/pantry_evaluator.dart';
import 'package:tadbirrah/features/home/data/services/recommendation/recommendation_context.dart';
import 'package:tadbirrah/features/home/data/services/recommendation/score_breakdown.dart';

/// Output of Stage 3 for a single recipe before diversity re-ranking.
class ScoredRecipeCandidate {
  final PantryEvaluation evaluation;
  final BudgetStatus budgetStatus;
  final int overBudgetAmountEgp;
  final ScoreBreakdown breakdown;
  final bool isFavorite;
  final bool isSkipped;
  final bool isRecentlyShown;

  const ScoredRecipeCandidate({
    required this.evaluation,
    required this.budgetStatus,
    required this.overBudgetAmountEgp,
    required this.breakdown,
    required this.isFavorite,
    this.isSkipped = false,
    this.isRecentlyShown = false,
  });

  double get score => breakdown.total;
}

/// Stage 3: Hybrid soft-utility scorer combining pantry coverage, soft budget
/// tolerance (+20%), expiring-item rescue urgency, learned content-based taste
/// profile, time-decay recency, and context/mood weights.
class HybridRecipeScorer {
  const HybridRecipeScorer();

  ScoredRecipeCandidate score({
    required PantryEvaluation evaluation,
    required RecommendationContext context,
    required HouseholdTasteProfile tasteProfile,
  }) {
    final recipe = evaluation.recipe;
    final budget = context.effectiveBudget;
    final cost = evaluation.missingCostEgp;
    final weights = _MoodWeights.forMood(context.mood);

    // 1. Pantry Utility (fractional coverage + 100% ready bonus)
    double pantryRaw = evaluation.weightedMatchPercent * 0.45;
    if (evaluation.isFullyReady && cost == 0) {
      pantryRaw += 12.0;
    }
    final pantryScore = pantryRaw * weights.pantry;

    // 2. Soft Budget Utility (allows up to +20% soft margin with smooth penalty)
    final (budgetStatus, overAmount, rawBudgetScore) = _computeBudgetUtility(
      cost: cost,
      budget: budget,
      toleranceRatio: context.softBudgetToleranceRatio,
    );
    final budgetScore = rawBudgetScore * weights.budget;

    // 3. Expiring Pantry Rescue Utility
    final rescueScore =
        (evaluation.rescueUrgencyScore * 28.0).clamp(0.0, 42.0) *
            weights.rescue;

    // 4. Content-Based Taste Profile Affinity
    final isFavorite = context.favoriteRecipeIds.contains(recipe.id);
    double tasteScore = 0;
    if (isFavorite) {
      tasteScore += 12.0;
    }
    final catAffinity = tasteProfile.categoryAffinity[recipe.category] ?? 0.0;
    tasteScore += catAffinity * 18.0;

    final ingAffinity = tasteProfile.ingredientAffinityFor(recipe);
    tasteScore += ingAffinity * 10.0;

    final cookCount = tasteProfile.cookCountByRecipe[recipe.id] ?? 0;
    final daysSinceLastCook = _daysSinceCooked(
      recipeId: recipe.id,
      tasteProfile: tasteProfile,
      now: context.referenceTime,
    );
    if (cookCount >= 2 && (daysSinceLastCook == null || daysSinceLastCook >= 6)) {
      tasteScore += 4.0;
    }

    // 5. Exploration Bonus (gentle boost for untried recipes when history exists)
    final explorationBonus =
        (tasteProfile.hasHistory && tasteProfile.hasNeverCooked(recipe.id))
            ? 5.0
            : 0.0;

    // 6. Recency Time-Decay + Session Skip / Recently Shown Penalties
    double recencyAndSkipPenalty = 0;
    if (daysSinceLastCook != null) {
      recencyAndSkipPenalty += _recencyDecayPenalty(daysSinceLastCook);
    } else if (context.recentMealLogRecipeIds.contains(recipe.id)) {
      // Legacy caller fallback when exact cook dates aren't supplied
      recencyAndSkipPenalty -= 35.0;
    }
    final isSkipped = context.skippedRecipeIds.contains(recipe.id);
    final isRecentlyShown = context.recentlyShownRecipeIds.contains(recipe.id);
    if (isSkipped) {
      recencyAndSkipPenalty -= 32.0;
    }
    if (isRecentlyShown) {
      recencyAndSkipPenalty -= 16.0;
    }

    // 7. Context & Mood Boost (selected mood + subtle day-of-week awareness)
    final contextScore = _computeContextScore(
      evaluation: evaluation,
      budget: budget,
      mood: context.mood,
      now: context.referenceTime,
    );

    final breakdown = ScoreBreakdown(
      pantryScore: pantryScore,
      budgetScore: budgetScore,
      rescueScore: rescueScore,
      tasteScore: tasteScore,
      recencyAndSkipPenalty: recencyAndSkipPenalty,
      contextScore: contextScore,
      explorationBonus: explorationBonus,
    );

    return ScoredRecipeCandidate(
      evaluation: evaluation,
      budgetStatus: budgetStatus,
      overBudgetAmountEgp: overAmount,
      breakdown: breakdown,
      isFavorite: isFavorite,
      isSkipped: isSkipped,
      isRecentlyShown: isRecentlyShown,
    );
  }

  (BudgetStatus, int, double) _computeBudgetUtility({
    required int cost,
    required double budget,
    required double toleranceRatio,
  }) {
    if (budget <= 0) {
      if (cost <= 0) {
        return (BudgetStatus.withinBudget, 0, 15.0);
      }
      return (BudgetStatus.overBudget, cost, -50.0);
    }

    if (cost <= budget) {
      final savingsRatio = ((budget - cost) / budget).clamp(0.0, 1.0);
      return (BudgetStatus.withinBudget, 0, savingsRatio * 15.0);
    }

    final overAmount = (cost - budget).ceil();
    final safeTolerance = toleranceRatio.clamp(0.0, 0.5);
    final softLimit = budget * (1.0 + safeTolerance);

    if (safeTolerance > 0 && cost <= softLimit) {
      final overFraction =
          ((cost - budget) / (budget * safeTolerance)).clamp(0.0, 1.0);
      // Smooth gradual penalty from -4 (barely over) to -18 (at +20% edge)
      final penalty = -(4.0 + overFraction * 14.0);
      return (BudgetStatus.slightlyOverBudget, overAmount, penalty);
    }

    final excessRatio = ((cost - softLimit) / math.max(budget, 50.0))
        .clamp(0.0, 2.0);
    final penalty = -(45.0 + excessRatio * 20.0);
    return (BudgetStatus.overBudget, overAmount, penalty);
  }

  int? _daysSinceCooked({
    required String recipeId,
    required HouseholdTasteProfile tasteProfile,
    required DateTime now,
  }) {
    final lastDate = tasteProfile.lastCookedAtByRecipe[recipeId];
    if (lastDate == null) return null;
    final localNow = now.isUtc ? now.toLocal() : now;
    final localLast = lastDate.isUtc ? lastDate.toLocal() : lastDate;
    final todayUtc = DateTime.utc(localNow.year, localNow.month, localNow.day);
    final cookedUtc =
        DateTime.utc(localLast.year, localLast.month, localLast.day);
    final diff = todayUtc.difference(cookedUtc).inDays;
    return diff < 0 ? 0 : diff;
  }

  double _recencyDecayPenalty(int daysSinceCooked) {
    if (daysSinceCooked <= 1) return -55.0;
    if (daysSinceCooked <= 3) return -36.0;
    if (daysSinceCooked <= 5) return -20.0;
    if (daysSinceCooked <= 7) return -10.0;
    return 0.0;
  }

  double _computeContextScore({
    required PantryEvaluation evaluation,
    required double budget,
    required RecommendationMood mood,
    required DateTime now,
  }) {
    final recipe = evaluation.recipe;
    final totalMin = recipe.totalTimeMin;

    switch (mood) {
      case RecommendationMood.quick:
        double pts = 0;
        if (totalMin <= 30) {
          pts += 24.0;
        } else if (totalMin <= 45) {
          pts += 10.0;
        } else if (totalMin > 60) {
          pts -= 18.0;
        }
        if (recipe.category == 'سريع') pts += 8.0;
        return pts;

      case RecommendationMood.superEconomical:
        double pts = 0;
        if (recipe.category == 'اقتصادي' || recipe.category == 'شعبي') {
          pts += 12.0;
        }
        if (budget > 0 && evaluation.missingCostEgp <= budget * 0.5) {
          pts += 10.0;
        }
        return pts;

      case RecommendationMood.pantryRescue:
        double pts = 0;
        if (evaluation.rescuedIngredientNames.isNotEmpty) {
          pts += 14.0;
        }
        if (evaluation.weightedMatchPercent >= 70) {
          pts += 10.0;
        }
        return pts;

      case RecommendationMood.balanced:
        double pts = 0;
        // Subtle Egyptian weekly rhythm: Friday family lunch favors casseroles/meat,
        // weekdays give a slight nod to quicker meals.
        if (now.weekday == DateTime.friday &&
            (recipe.category == 'طواجن' || recipe.category == 'لحوم')) {
          pts += 6.0;
        } else if (now.weekday != DateTime.friday &&
            now.weekday != DateTime.saturday &&
            totalMin <= 35) {
          pts += 4.0;
        }
        return pts;
    }
  }
}

class _MoodWeights {
  final double pantry;
  final double budget;
  final double rescue;

  const _MoodWeights({
    required this.pantry,
    required this.budget,
    required this.rescue,
  });

  factory _MoodWeights.forMood(RecommendationMood mood) {
    switch (mood) {
      case RecommendationMood.balanced:
        return const _MoodWeights(pantry: 1.0, budget: 1.0, rescue: 1.0);
      case RecommendationMood.quick:
        return const _MoodWeights(pantry: 0.9, budget: 0.9, rescue: 0.8);
      case RecommendationMood.superEconomical:
        return const _MoodWeights(pantry: 1.1, budget: 1.6, rescue: 1.0);
      case RecommendationMood.pantryRescue:
        return const _MoodWeights(pantry: 1.4, budget: 0.8, rescue: 1.6);
    }
  }
}
