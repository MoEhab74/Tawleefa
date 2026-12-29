import 'package:tadbirrah/features/home/data/models/recipe_model.dart';
import 'package:tadbirrah/features/home/data/services/recommendation/score_breakdown.dart';

class RecommendedRecipeModel {
  final RecipeModel recipe;
  final int availableCount;
  final int totalRequiredCount;
  final int matchPercent;
  final int missingCostEgp;
  final List<String> missingIngredientNames;
  final List<String> rescuedIngredientNames;
  final double score;
  final BudgetStatus budgetStatus;
  final int overBudgetAmountEgp;
  final List<RecommendationReason> reasons;
  final ScoreBreakdown? scoreBreakdown;

  const RecommendedRecipeModel({
    required this.recipe,
    required this.availableCount,
    required this.totalRequiredCount,
    required this.matchPercent,
    required this.missingCostEgp,
    this.missingIngredientNames = const [],
    this.rescuedIngredientNames = const [],
    this.score = 0,
    this.budgetStatus = BudgetStatus.withinBudget,
    this.overBudgetAmountEgp = 0,
    this.reasons = const [],
    this.scoreBreakdown,
  });

  bool get isReadyFromPantry =>
      totalRequiredCount > 0 && availableCount == totalRequiredCount;

  bool get rescuesExpiringIngredients => rescuedIngredientNames.isNotEmpty;

  bool get isSlightlyOverBudget =>
      budgetStatus == BudgetStatus.slightlyOverBudget;
}
