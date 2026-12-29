import 'package:tadbirrah/core/shared/household/data/models/household_model.dart';
import 'package:tadbirrah/features/kitchen/data/models/pantry_item_model.dart';

/// User-selectable or context-driven recommendation mode for today's lunch.
enum RecommendationMood {
  balanced,
  quick,
  superEconomical,
  pantryRescue,
}

/// Lightweight meal history entry carrying the exact cook date so the engine
/// can compute both smooth recency time-decay and learned taste affinity.
class MealLogSummary {
  final String recipeId;
  final DateTime cookedAt;

  const MealLogSummary({
    required this.recipeId,
    required this.cookedAt,
  });
}

/// Bundles all household, pantry, history, and session context signals needed
/// by the Hybrid Recommendation Engine.
class RecommendationContext {
  final HouseholdModel household;
  final List<PantryItemModel> pantryItems;
  final List<MealLogSummary> mealHistory;

  /// Legacy fallback for callers that only pass recent recipe IDs without dates.
  final Set<String> recentMealLogRecipeIds;
  final Set<String> favoriteRecipeIds;
  final Set<String> skippedRecipeIds;
  final Set<String> recentlyShownRecipeIds;
  final double? budgetOverride;
  final RecommendationMood mood;

  /// Soft budget tolerance above [effectiveBudget] (0.20 = up to +20%).
  final double softBudgetToleranceRatio;

  /// Incremented on smart refresh to gently diversify near-tie candidates.
  final int shuffleSeed;
  final bool enableDiversity;
  final DateTime? now;

  const RecommendationContext({
    required this.household,
    required this.pantryItems,
    this.mealHistory = const [],
    this.recentMealLogRecipeIds = const {},
    this.favoriteRecipeIds = const {},
    this.skippedRecipeIds = const {},
    this.recentlyShownRecipeIds = const {},
    this.budgetOverride,
    this.mood = RecommendationMood.balanced,
    this.softBudgetToleranceRatio = 0.20,
    this.shuffleSeed = 0,
    this.enableDiversity = true,
    this.now,
  });

  double get effectiveBudget => budgetOverride ?? household.dailyBudget;

  DateTime get referenceTime => now ?? DateTime.now();
}
