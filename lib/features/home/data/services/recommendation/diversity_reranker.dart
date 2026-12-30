import 'package:tadbirrah/features/home/data/services/recommendation/hybrid_recipe_scorer.dart';
import 'package:tadbirrah/features/home/data/services/recommendation/score_breakdown.dart';

/// Stage 4: MMR-style diversity re-ranker that keeps each 3-card window varied
/// across categories and primary ingredients, strictly respects user skip &
/// shuffle-seen freshness tiers, and adds gentle deterministic jitter on refresh.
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
      // Fallback: nothing fits even the soft margin — still respect skip/seen
      // tiers first, then cheapest cost, then highest hybrid score.
      final fallback = List<ScoredRecipeCandidate>.of(candidates);
      fallback.sort((a, b) {
        final byTier = _freshnessTier(a).compareTo(_freshnessTier(b));
        if (byTier != 0) return byTier;
        final byCost =
            a.evaluation.missingCostEgp.compareTo(b.evaluation.missingCostEgp);
        if (byCost != 0) return byCost;
        return b.score.compareTo(a.score);
      });
      return fallback;
    }

    // Strict freshness tiers guarantee that:
    // - Tier 0: Fresh (unseen & unskipped) always appear first on open/shuffle
    // - Tier 1: Recently shown appear only after unseen recipes are exhausted
    // - Tier 2: Explicitly skipped ("مش النهارده") always drop to the bottom
    final tier0Fresh = <ScoredRecipeCandidate>[];
    final tier1Shown = <ScoredRecipeCandidate>[];
    final tier2Skipped = <ScoredRecipeCandidate>[];

    for (final c in primaryPool) {
      switch (_freshnessTier(c)) {
        case 0:
          tier0Fresh.add(c);
          break;
        case 1:
          tier1Shown.add(c);
          break;
        default:
          tier2Skipped.add(c);
          break;
      }
    }

    return [
      ..._rankPool(
        tier0Fresh,
        enableDiversity: enableDiversity,
        shuffleSeed: shuffleSeed,
      ),
      ..._rankPool(
        tier1Shown,
        enableDiversity: enableDiversity,
        shuffleSeed: shuffleSeed,
      ),
      ..._rankPool(
        tier2Skipped,
        enableDiversity: enableDiversity,
        shuffleSeed: shuffleSeed,
      ),
    ];
  }

  int _freshnessTier(ScoredRecipeCandidate c) {
    if (c.isSkipped) return 2;
    if (c.isRecentlyShown) return 1;
    return 0;
  }

  List<ScoredRecipeCandidate> _rankPool(
    List<ScoredRecipeCandidate> pool, {
    required bool enableDiversity,
    required int shuffleSeed,
  }) {
    if (pool.isEmpty) return const [];
    if (!enableDiversity) {
      final sorted = List<ScoredRecipeCandidate>.of(pool)..sort(_baseCompare);
      return sorted;
    }

    final remaining = List<ScoredRecipeCandidate>.of(pool)..sort(_baseCompare);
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
