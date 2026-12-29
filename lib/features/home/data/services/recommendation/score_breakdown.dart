/// Classification of a recipe's missing cost relative to the daily budget.
enum BudgetStatus {
  /// Missing cost is <= effective budget.
  withinBudget,

  /// Missing cost exceeds effective budget but stays within the soft margin (+20%).
  slightlyOverBudget,

  /// Missing cost exceeds the soft budget margin.
  overBudget,
}

/// Explainable reason types surfaced as concise badges on recipe cards.
enum RecommendationReasonType {
  readyFromPantry,
  rescuesExpiring,
  familyFavorite,
  tasteMatch,
  quickMeal,
  budgetFriendly,
  slightlyOverBudget,
  newToTry,
}

/// Structured, locale-agnostic reason explaining why a recipe was recommended.
class RecommendationReason {
  final RecommendationReasonType type;
  final int? numericValue;
  final List<String> itemNames;

  const RecommendationReason({
    required this.type,
    this.numericValue,
    this.itemNames = const [],
  });
}

/// Transparent breakdown of every component contributing to a recipe's score.
class ScoreBreakdown {
  final double pantryScore;
  final double budgetScore;
  final double rescueScore;
  final double tasteScore;
  final double recencyAndSkipPenalty;
  final double contextScore;
  final double explorationBonus;

  const ScoreBreakdown({
    this.pantryScore = 0,
    this.budgetScore = 0,
    this.rescueScore = 0,
    this.tasteScore = 0,
    this.recencyAndSkipPenalty = 0,
    this.contextScore = 0,
    this.explorationBonus = 0,
  });

  double get total =>
      pantryScore +
      budgetScore +
      rescueScore +
      tasteScore +
      recencyAndSkipPenalty +
      contextScore +
      explorationBonus;
}
