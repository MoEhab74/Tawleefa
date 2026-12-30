import 'dart:async';

import 'package:tadbirrah/features/home/data/models/recommended_recipe_model.dart';
import 'package:tadbirrah/features/home/data/services/recipe_recommendation_engine.dart';

/// Immutable snapshot of the 3 active suggestions currently displayed on Home.
class ActiveSuggestionsSnapshot {
  final List<RecommendedRecipeModel> visibleSuggestions;
  final int totalEligibleCount;
  final MealType mealType;
  final RecommendationMood mood;
  final int version;

  const ActiveSuggestionsSnapshot({
    this.visibleSuggestions = const [],
    this.totalEligibleCount = 0,
    this.mealType = MealType.lunch,
    this.mood = RecommendationMood.balanced,
    this.version = 0,
  });

  bool get hasSuggestions => visibleSuggestions.isNotEmpty;
}

/// Lightweight in-memory session bridge keeping Home's visible suggestions and
/// Family Voting's 3 candidates 100% synchronized in both directions (meal type,
/// mood, skips, favorites, budget, and shuffle).
class ActiveSuggestionsStore {
  final _controller = StreamController<ActiveSuggestionsSnapshot>.broadcast();
  final _shuffleRequestController = StreamController<void>.broadcast();
  ActiveSuggestionsSnapshot _current = const ActiveSuggestionsSnapshot();

  ActiveSuggestionsSnapshot get current => _current;

  Stream<ActiveSuggestionsSnapshot> get stream => _controller.stream;

  /// Fired when Family Voting requests a shuffle so HomeCubit shuffles once
  /// and publishes the new 3 suggestions back to both screens.
  Stream<void> get onShuffleRequested => _shuffleRequestController.stream;

  void publish({
    required List<RecommendedRecipeModel> visibleSuggestions,
    required int totalEligibleCount,
    required MealType mealType,
    required RecommendationMood mood,
  }) {
    _current = ActiveSuggestionsSnapshot(
      visibleSuggestions: List.unmodifiable(visibleSuggestions),
      totalEligibleCount: totalEligibleCount,
      mealType: mealType,
      mood: mood,
      version: _current.version + 1,
    );
    _controller.add(_current);
  }

  /// Requests HomeCubit to perform its smart shuffle. Returns `true` if a
  /// listener is attached and will handle it, or `false` to let the caller
  /// fall back to local shuffling.
  bool requestShuffle() {
    if (!_shuffleRequestController.hasListener) return false;
    _shuffleRequestController.add(null);
    return true;
  }

  /// Clears session suggestions on logout / account deletion.
  void clear() {
    _current = const ActiveSuggestionsSnapshot();
    _controller.add(_current);
  }
}
