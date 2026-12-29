import 'package:tadbirrah/core/functions/pantry_unit_converter.dart';
import 'package:tadbirrah/features/home/data/models/recipe_model.dart';
import 'package:tadbirrah/features/kitchen/data/models/pantry_item_model.dart';

/// Metadata for an expiring pantry ingredient used to weight rescue urgency.
class ExpiringIngredientInfo {
  final String displayName;
  final int daysUntilExpiry;

  const ExpiringIngredientInfo({
    required this.displayName,
    required this.daysUntilExpiry,
  });

  /// Urgency factor in `(0.0, 1.0]` — items expiring today score highest.
  double get urgencyWeight {
    if (daysUntilExpiry <= 0) return 1.0;
    if (daysUntilExpiry == 1) return 0.85;
    if (daysUntilExpiry == 2) return 0.65;
    return 0.45;
  }
}

/// Raw pantry evaluation result for a single recipe (Stage 2 output).
class PantryEvaluation {
  final RecipeModel recipe;
  final int availableCount;
  final int totalRequiredCount;

  /// Fractional pantry match percentage (0..100), giving partial credit
  /// when the household has part of an ingredient's required quantity.
  final int weightedMatchPercent;
  final int missingCostEgp;
  final List<String> missingIngredientNames;
  final List<String> rescuedIngredientNames;

  /// Sum of urgency weights for all rescued expiring ingredients.
  final double rescueUrgencyScore;

  const PantryEvaluation({
    required this.recipe,
    required this.availableCount,
    required this.totalRequiredCount,
    required this.weightedMatchPercent,
    required this.missingCostEgp,
    required this.missingIngredientNames,
    required this.rescuedIngredientNames,
    required this.rescueUrgencyScore,
  });

  bool get isFullyReady =>
      totalRequiredCount > 0 && availableCount == totalRequiredCount;
}

/// Stage 2: Evaluates recipe ingredient readiness, fractional pantry coverage,
/// missing cost scaled by family size, and expiring-item rescue urgency.
class PantryEvaluator {
  const PantryEvaluator();

  Map<String, ExpiringIngredientInfo> buildExpiringMap(
    List<PantryItemModel> pantryItems, {
    DateTime? referenceTime,
  }) {
    final map = <String, ExpiringIngredientInfo>{};
    for (final item in pantryItems) {
      final id = item.ingredientId;
      if (id == null || id.isEmpty || item.quantity <= 0) continue;
      if (!item.isExpiringSoon(reference: referenceTime)) continue;

      final days = item.daysUntilExpiry(referenceTime) ?? 3;
      final existing = map[id];
      // Keep the most urgent expiry date if multiple pantry rows share an ingredient.
      if (existing == null || days < existing.daysUntilExpiry) {
        map[id] = ExpiringIngredientInfo(
          displayName: item.displayName,
          daysUntilExpiry: days,
        );
      }
    }
    return map;
  }

  PantryEvaluation evaluate({
    required RecipeModel recipe,
    required int familySize,
    required Map<String, List<PantryItemModel>> pantryByIngredient,
    Map<String, ExpiringIngredientInfo> expiringByIngredient = const {},
  }) {
    final safeFamilySize = familySize > 0 ? familySize : 4;
    final scaleFactor =
        safeFamilySize / (recipe.baseServings > 0 ? recipe.baseServings : 4);

    final requiredIngredients =
        recipe.ingredients.where((ing) => !ing.isOptional).toList();

    int availableCount = 0;
    double fractionalCoverageSum = 0;
    double missingCost = 0;
    final List<String> missingNames = [];
    final List<String> rescuedNames = [];
    double rescueUrgency = 0;

    // Collect expiring ingredients rescued by this recipe (required or optional)
    final seenRescuedIds = <String>{};
    for (final ing in recipe.ingredients) {
      final info = expiringByIngredient[ing.ingredientId];
      if (info != null &&
          info.displayName.isNotEmpty &&
          seenRescuedIds.add(ing.ingredientId)) {
        rescuedNames.add(info.displayName);
        // Required ingredients rescue more reliably than optional ones
        rescueUrgency +=
            ing.isOptional ? info.urgencyWeight * 0.6 : info.urgencyWeight;
      }
    }

    for (final ing in requiredIngredients) {
      final needed = ing.quantity * scaleFactor;
      final have = availablePantryQuantity(
        pantryByIngredient: pantryByIngredient,
        ingredientId: ing.ingredientId,
        targetUnit: ing.unit,
      );
      final missing = (needed - have) > 0.001 ? (needed - have) : 0.0;

      if (missing == 0) {
        availableCount++;
        fractionalCoverageSum += 1.0;
      } else {
        final coverage =
            needed > 0 ? (have / needed).clamp(0.0, 1.0) : 0.0;
        fractionalCoverageSum += coverage;
        missingCost += missing * ing.avgPricePerUnit;
        final name = ing.ingredient?.nameAr;
        if (name != null && name.isNotEmpty) {
          missingNames.add(name);
        }
      }
    }

    final totalRequired = requiredIngredients.length;
    final weightedMatchPercent = totalRequired == 0
        ? 0
        : ((fractionalCoverageSum / totalRequired) * 100).round().clamp(0, 100);

    return PantryEvaluation(
      recipe: recipe,
      availableCount: availableCount,
      totalRequiredCount: totalRequired,
      weightedMatchPercent: weightedMatchPercent,
      missingCostEgp: missingCost.round(),
      missingIngredientNames: missingNames,
      rescuedIngredientNames: rescuedNames,
      rescueUrgencyScore: rescueUrgency,
    );
  }
}
