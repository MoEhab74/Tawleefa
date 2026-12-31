import 'package:tadbirrah/core/shared/household/data/models/household_model.dart';
import 'package:tadbirrah/features/home/data/models/recipe_model.dart';
import 'package:tadbirrah/features/kitchen/data/models/pantry_item_model.dart';

/// Time-of-day / dish-role classification stored in `recipes.meal_types`.
enum MealType {
  breakfast,
  lunch,
  dinner,
  side;

  String get dbValue => name;

  static MealType? fromDbValue(String raw) {
    for (final value in MealType.values) {
      if (value.dbValue == raw) return value;
    }
    return null;
  }

  /// Automatically selects the natural meal slot for the current time of day:
  /// - 05:00 – 11:29 -> breakfast
  /// - 11:30 – 17:59 -> lunch
  /// - 18:00 – 04:59 -> dinner
  static MealType defaultForTime(DateTime now) {
    final totalMinutes = now.hour * 60 + now.minute;
    if (totalMinutes >= 5 * 60 && totalMinutes < 11 * 60 + 30) {
      return MealType.breakfast;
    }
    if (totalMinutes >= 11 * 60 + 30 && totalMinutes < 18 * 60) {
      return MealType.lunch;
    }
    return MealType.dinner;
  }

  /// Resolves the meal slot a cooked [recipe] belongs to using explicit UI
  /// context first, then the recipe's own `meal_types` and the time of day.
  static MealType resolveForRecipe(
    RecipeModel recipe, {
    MealType? preferredMealType,
    DateTime? now,
  }) {
    if (preferredMealType != null &&
        recipe.supportsMealType(preferredMealType.dbValue)) {
      return preferredMealType;
    }

    final supported =
        recipe.mealTypes.map(fromDbValue).whereType<MealType>().toSet();

    if (supported.isEmpty) {
      return preferredMealType ?? MealType.lunch;
    }

    if (supported.length == 1) {
      return supported.first;
    }

    final current = now ?? DateTime.now();
    final natural = defaultForTime(current);
    if (supported.contains(natural)) {
      return natural;
    }

    if (natural == MealType.lunch) {
      if (supported.contains(MealType.side)) {
        return MealType.side;
      }
      if (supported.contains(MealType.breakfast) &&
          supported.contains(MealType.dinner)) {
        return current.hour < 15 ? MealType.breakfast : MealType.dinner;
      }
    }

    if (natural == MealType.breakfast && supported.contains(MealType.lunch)) {
      return MealType.lunch;
    }

    return supported.first;
  }
}

/// User-selectable or context-driven recommendation mode for today's meal.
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
  final MealType? mealType;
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
    this.mealType,
    this.mood = RecommendationMood.balanced,
    this.softBudgetToleranceRatio = 0.20,
    this.shuffleSeed = 0,
    this.enableDiversity = true,
    this.now,
  });

  double get effectiveBudget => budgetOverride ?? household.dailyBudget;

  DateTime get referenceTime => now ?? DateTime.now();
}
