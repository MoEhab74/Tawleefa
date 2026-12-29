import 'package:tadbirrah/features/home/data/services/recommendation/hybrid_recipe_scorer.dart';
import 'package:tadbirrah/features/home/data/services/recommendation/score_breakdown.dart';

/// Stage 4: MMR-style diversity re-ranker that keeps each 3-card window varied
/// across categories and primary ingredients, and adds gentle deterministic
/// freshness when the user refreshes suggestions ([shuffleSeed] > 0).
class DiversityReranker {
  const DiversityReranker();

  static const int _windowSize = 3;

  List<ScoredRecipeCandidate> rerank({
    required List<ScoredRecipeCandidate> candidates,
    bool enableDiversity = true,
    int shuffleSeed = 0,
  }) {
    if (candidates.isEmpty) return const [];

    // Flexible primary pool: within budget + soft margin (+20%)
    final primaryPool = candidates
        .where((c) => c.budgetStatus != BudgetStatus.overBudget)
        .toList();

    if (primaryPool.isEmpty) {
      // Fallback: nothing fits even the soft margin — sort cheapest first, then score
      final fallback = List<ScoredRecipeCandidate>.of(candidates);
      fallback.sort((a, b) {
        final byCost =
            a.evaluation.missingCostEgp.compareTo(b.evaluation.missingCostEgp);
        if (byCost != 0) return byCost;
        return b.score.compareTo(a.score);
      });
      return fallback;
    }

    if (!enableDiversity) {
      primaryPool.sort(_baseCompare);
      return primaryPool;
    }

    final remaining = List<ScoredRecipeCandidate>.of(primaryPool)
      ..sort(_baseCompare);
    final selected = <ScoredRecipeCandidate>[];

    while (remaining.isNotEmpty) {
      // Track diversity within the current 3-card carousel window
      final windowStart = (selected.length ~/ _windowSize) * _windowSize;
      final windowItems = selected.sublist(windowStart);

      int bestIdx = 0;
      double bestRank = double.negativeInfinity;

      for (int i = 0; i < remaining.length; i++) {
        final candidate = remaining[i];
        final rank = _effectiveRank(
          candidate: candidate,
          windowItems: windowItems,
          shuffleSeed: shuffleSeed,
        );

        if (rank > bestRank) {
          bestRank = rank;
          bestIdx = i;
        }
      }

      selected.add(remaining.removeAt(bestIdx));
    }

    return selected;
  }

  double _effectiveRank({
    required ScoredRecipeCandidate candidate,
    required List<ScoredRecipeCandidate> windowItems,
    required int shuffleSeed,
  }) {
    double rank = candidate.score;

    // 1. Category diversity penalty within the current 3-card window
    final category = candidate.evaluation.recipe.category;
    if (category.isNotEmpty) {
      final sameCategoryCount = windowItems
          .where((w) => w.evaluation.recipe.category == category)
          .length;
      if (sameCategoryCount == 1) {
        rank -= 14.0;
      } else if (sameCategoryCount >= 2) {
        rank -= 24.0;
      }
    }

    // 2. Primary ingredient diversity penalty within the current window
    final mainIngId = _primaryIngredientId(candidate);
    if (mainIngId != null) {
      final sharesMain =
          windowItems.any((w) => _primaryIngredientId(w) == mainIngId);
      if (sharesMain) {
        rank -= 6.0;
      }
    }

    // 3. Gentle deterministic tie-break jitter on smart refresh
    if (shuffleSeed > 0) {
      rank += _deterministicJitter(candidate.evaluation.recipe.id, shuffleSeed);
    }

    return rank;
  }

  String? _primaryIngredientId(ScoredRecipeCandidate candidate) {
    final ingredients = candidate.evaluation.recipe.ingredients;
    for (final ing in ingredients) {
      if (!ing.isOptional && ing.ingredientId.isNotEmpty) {
        return ing.ingredientId;
      }
    }
    return null;
  }

  /// Small deterministic jitter in `[0.0, 4.5]` so refreshing breaks close ties
  /// cleanly without letting weak recipes jump over strong matches.
  double _deterministicJitter(String recipeId, int seed) {
    int hash = 2166136261 ^ seed;
    for (int i = 0; i < recipeId.length; i++) {
      hash ^= recipeId.codeUnitAt(i);
      hash = (hash * 16777619) & 0x7fffffff;
    }
    return (hash % 46) / 10.0;
  }

  int _baseCompare(ScoredRecipeCandidate a, ScoredRecipeCandidate b) {
    final byScore = b.score.compareTo(a.score);
    if (byScore != 0) return byScore;
    final byCost =
        a.evaluation.missingCostEgp.compareTo(b.evaluation.missingCostEgp);
    if (byCost != 0) return byCost;
    return a.evaluation.recipe.totalTimeMin
        .compareTo(b.evaluation.recipe.totalTimeMin);
  }
}
