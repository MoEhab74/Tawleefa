import 'dart:async';

import 'package:bloc/bloc.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:tadbirrah/core/localization/locale_keys.dart';
import 'package:tadbirrah/core/services/get_it_service.dart';
import 'package:tadbirrah/core/services/local_notification_service.dart';
import 'package:tadbirrah/core/services/notification_scheduler_service.dart';
import 'package:tadbirrah/core/shared/household/cubit/household_cubit.dart';
import 'package:tadbirrah/core/shared/household/data/models/household_model.dart';
import 'package:tadbirrah/core/shared/household/data/models/ingredient_model.dart';
import 'package:tadbirrah/core/shared/household/data/repos/household_repo.dart';
import 'package:tadbirrah/features/auth/data/repos/auth_repo.dart';
import 'package:tadbirrah/features/family/presentation/widgets/family_voting_section.dart';
import 'package:tadbirrah/features/home/data/models/recipe_model.dart';
import 'package:tadbirrah/features/home/data/models/recommended_recipe_model.dart';
import 'package:tadbirrah/features/home/data/repos/home_repo.dart';
import 'package:tadbirrah/features/home/data/services/active_suggestions_store.dart';
import 'package:tadbirrah/features/home/data/services/recipe_recommendation_engine.dart';
import 'package:tadbirrah/features/kitchen/data/models/pantry_item_model.dart';
import 'package:tadbirrah/features/kitchen/data/repos/kitchen_repo.dart';

part 'family_state.dart';

class FamilyCubit extends Cubit<FamilyState> {
  FamilyCubit({
    required HouseholdRepo householdRepo,
    required HomeRepo homeRepo,
    required KitchenRepo kitchenRepo,
    required RecipeRecommendationEngine recommendationEngine,
    required ActiveSuggestionsStore activeSuggestionsStore,
    required AuthRepo authRepo,
  })  : _householdRepo = householdRepo,
        _homeRepo = homeRepo,
        _kitchenRepo = kitchenRepo,
        _recommendationEngine = recommendationEngine,
        _activeSuggestionsStore = activeSuggestionsStore,
        _authRepo = authRepo,
        super(const FamilyState()) {
    _pantrySub = _kitchenRepo.onPantryChanged.listen((_) => _refreshPantry());
    _householdSub =
        _householdRepo.onHouseholdChanged.listen(_onHouseholdChanged);
    _suggestionsSub =
        _activeSuggestionsStore.stream.listen(_onHomeSuggestionsUpdated);
  }

  final HouseholdRepo _householdRepo;
  final HomeRepo _homeRepo;
  final KitchenRepo _kitchenRepo;
  final RecipeRecommendationEngine _recommendationEngine;
  final ActiveSuggestionsStore _activeSuggestionsStore;
  final AuthRepo _authRepo;
  late final StreamSubscription<void> _pantrySub;
  late final StreamSubscription<HouseholdModel> _householdSub;
  late final StreamSubscription<ActiveSuggestionsSnapshot> _suggestionsSub;

  HouseholdModel? _cachedHousehold;
  List<RecipeModel> _cachedRecipes = const [];
  List<PantryItemModel> _cachedPantry = const [];
  List<MealLogSummary> _cachedMealHistory = const [];
  Set<String> _shownCandidateIds = const {};
  int _shuffleSeed = 0;
  int _totalEligibleCount = 0;

  MealType get activeVotingMealType =>
      _activeSuggestionsStore.current.hasSuggestions
          ? _activeSuggestionsStore.current.mealType
          : MealType.defaultForTime(DateTime.now());

  void _onHomeSuggestionsUpdated(ActiveSuggestionsSnapshot snapshot) {
    if (isClosed || !snapshot.hasSuggestions) return;
    _totalEligibleCount = snapshot.totalEligibleCount;

    final currentIds = state.candidates.map((c) => c.id).toSet();
    final nextIds =
        snapshot.visibleSuggestions.map((item) => item.recipe.id).toSet();
    final sameCandidates = currentIds.length == nextIds.length &&
        currentIds.containsAll(nextIds);

    final mapped = _mapRecommendedToCandidates(
      snapshot.visibleSuggestions,
      preserveVotes: sameCandidates,
    );

    emit(state.copyWith(
      candidates: mapped,
      canShuffleCandidates: snapshot.totalEligibleCount > 3,
      clearWinnerResult: !sameCandidates,
    ));
  }

  Future<void> _refreshPantry() async {
    if (isClosed || _cachedRecipes.isEmpty) return;
    // Read straight from Drift (0ms) — KitchenRepo already updated it before notifying.
    final items = await _kitchenRepo.getCachedPantryItems();
    if (isClosed) return;
    _cachedPantry = items;
    if (_activeSuggestionsStore.current.hasSuggestions) {
      // HomeCubit will publish updated visible suggestions on the same pantry event.
      return;
    }
    final household = _cachedHousehold ?? const HouseholdModel(id: '');
    emit(state.copyWith(
      candidates: _buildCandidates(household, preserveVotes: true),
    ));
  }

  void _onHouseholdChanged(HouseholdModel updated) {
    if (isClosed) return;
    _cachedHousehold = updated;
    if (_cachedRecipes.isEmpty ||
        _activeSuggestionsStore.current.hasSuggestions) {
      return;
    }
    emit(state.copyWith(
      candidates: _buildCandidates(updated, preserveVotes: true),
    ));
  }

  Future<void> loadFamilyData() async {
    emit(state.copyWith(
      status: FamilyStatus.loading,
      clearError: true,
      clearFeedback: true,
    ));

    final results = await Future.wait([
      _householdRepo.getHousehold(),
      _householdRepo.getAllIngredients(),
      _homeRepo.getAllRecipesWithIngredients(),
      _kitchenRepo.getPantryItems(),
      _homeRepo.getMealLogHistory(days: 60),
    ]);

    HouseholdModel? household;
    String? firstError;

    (results[0] as dynamic).fold(
      (err) => firstError ??= err.errorMessage as String,
      (data) => household = data as HouseholdModel,
    );

    List<IngredientModel> ingredients = state.allIngredients;
    (results[1] as dynamic).fold(
      (_) {},
      (data) => ingredients = data as List<IngredientModel>,
    );

    (results[2] as dynamic).fold(
      (err) => firstError ??= err.errorMessage as String,
      (data) => _cachedRecipes = data as List<RecipeModel>,
    );

    (results[3] as dynamic).fold(
      (_) {},
      (data) => _cachedPantry = data as List<PantryItemModel>,
    );

    (results[4] as dynamic).fold(
      (_) {},
      (data) => _cachedMealHistory = data as List<MealLogSummary>,
    );

    if (isClosed) return;
    if (household != null) {
      _cachedHousehold = household;
    }

    if (household == null && _cachedRecipes.isEmpty) {
      emit(state.copyWith(
        status: FamilyStatus.failure,
        allIngredients: ingredients,
        errorMessage: firstError ?? LocaleKeys.familyLoadError.tr(),
      ));
      return;
    }

    final candidates = _buildCandidates(
      household ?? const HouseholdModel(id: ''),
      preserveVotes: true,
    );

    emit(state.copyWith(
      status: FamilyStatus.loaded,
      candidates: candidates,
      canShuffleCandidates: _totalEligibleCount > 3,
      allIngredients: ingredients,
      clearError: true,
    ));
  }

  List<FamilyVotingCandidateUi> _buildCandidates(
    HouseholdModel household, {
    bool preserveVotes = false,
  }) {
    // Prefer Home's exact active 3 suggestions so Family Voting always matches
    // what the user currently sees on Home (including meal type, mood, skips, and shuffle).
    final liveSnapshot = _activeSuggestionsStore.current;
    if (liveSnapshot.hasSuggestions) {
      _totalEligibleCount = liveSnapshot.totalEligibleCount;
      return _mapRecommendedToCandidates(
        liveSnapshot.visibleSuggestions,
        preserveVotes: preserveVotes,
      );
    }

    if (_cachedRecipes.isEmpty) return const [];

    final recommended = _recommendationEngine.recommend(
      allRecipes: _cachedRecipes,
      household: household,
      pantryItems: _cachedPantry,
      mealHistory: _cachedMealHistory,
      recentlyShownRecipeIds: _shownCandidateIds,
      mealType: MealType.defaultForTime(DateTime.now()),
      shuffleSeed: _shuffleSeed,
    );

    _totalEligibleCount = recommended.length;
    if (recommended.isEmpty) return const [];

    final count = recommended.length < 3 ? recommended.length : 3;
    return _mapRecommendedToCandidates(
      recommended.take(count).toList(),
      preserveVotes: preserveVotes,
    );
  }

  List<FamilyVotingCandidateUi> _mapRecommendedToCandidates(
    List<RecommendedRecipeModel> slice, {
    required bool preserveVotes,
  }) {
    final existingVotes = preserveVotes
        ? {for (final c in state.candidates) c.id: c.votes}
        : const <String, int>{};
    final existingVoters = preserveVotes
        ? {for (final c in state.candidates) c.id: c.voterNames}
        : const <String, List<String>>{};

    return slice.map((item) {
      final costLabel = item.missingCostEgp == 0
          ? LocaleKeys.familyVotingNoExtraCost.tr()
          : LocaleKeys.familyEgpAmount.tr(
              namedArgs: {'amount': '${item.missingCostEgp}'},
            );
      final availabilityLabel = item.availableCount == item.totalRequiredCount
          ? LocaleKeys.familyVotingAllAvailable.tr()
          : LocaleKeys.familyVotingAvailableRatio.tr(
              namedArgs: {
                'available': '${item.availableCount}',
                'total': '${item.totalRequiredCount}',
              },
            );

      return FamilyVotingCandidateUi(
        id: item.recipe.id,
        title: item.recipe.nameAr,
        subtitle: '$costLabel • $availabilityLabel',
        votes: existingVotes[item.recipe.id] ?? 0,
        voterNames: existingVoters[item.recipe.id] ?? const [],
        recipe: item.recipe,
      );
    }).toList();
  }

  void selectTab(bool isVotingTab) {
    if (state.isVotingTab == isVotingTab) return;
    emit(state.copyWith(
      isVotingTab: isVotingTab,
      clearError: true,
      clearFeedback: true,
    ));
  }

  // Voting logic
  void castVote(
    String candidateId, {
    required int familySize,
    List<String> memberNames = const [],
  }) {
    final turnIndex = state.totalVotes;
    if (turnIndex >= familySize) return;
    final rawName =
        turnIndex < memberNames.length ? memberNames[turnIndex].trim() : '';
    final voterLabel = rawName.isNotEmpty
        ? rawName
        : LocaleKeys.familyMemberDefaultName.tr(
            namedArgs: {'number': '${turnIndex + 1}'},
          );

    final updated = state.candidates
        .map(
          (c) => c.id == candidateId
              ? c.copyWith(
                  votes: c.votes + 1,
                  voterNames: [...c.voterNames, voterLabel],
                )
              : c,
        )
        .toList();
    emit(state.copyWith(
      candidates: updated,
      clearError: true,
      clearFeedback: true,
    ));
  }

  void resetVotes() {
    final reset = state.candidates
        .map((c) => c.copyWith(votes: 0, voterNames: const []))
        .toList();
    emit(state.copyWith(
      candidates: reset,
      clearError: true,
      clearFeedback: true,
    ));
  }

  /// Generates a fresh, diverse batch of 3 meal candidates and starts a new vote.
  /// Delegates to HomeCubit via [ActiveSuggestionsStore] when active so Home
  /// and Family Voting stay 100% synchronized in both directions.
  void shuffleCandidates() {
    if (_totalEligibleCount <= 3) return;
    if (_activeSuggestionsStore.requestShuffle()) {
      emit(state.copyWith(
        clearError: true,
        clearFeedback: true,
        clearWinnerResult: true,
      ));
      return;
    }

    if (_cachedRecipes.isEmpty) return;
    final currentIds = state.candidates.map((c) => c.id).toSet();
    final updatedShown = Set<String>.of(_shownCandidateIds)..addAll(currentIds);
    _shownCandidateIds = updatedShown.length >= _totalEligibleCount - 1
        ? currentIds
        : updatedShown;
    _shuffleSeed++;
    final household = _cachedHousehold ?? const HouseholdModel(id: '');
    final nextCandidates = _buildCandidates(household, preserveVotes: false);
    emit(state.copyWith(
      candidates: nextCandidates,
      canShuffleCandidates: _totalEligibleCount > 3,
      clearError: true,
      clearFeedback: true,
      clearWinnerResult: true,
    ));
  }

  // Confirm the winner based on the highest votes
  void confirmWinner() {
    if (state.candidates.isEmpty) return;
    final maxVotes =
        state.candidates.map((c) => c.votes).reduce((a, b) => a > b ? a : b);
    if (maxVotes == 0) {
      emit(state.copyWith(
        errorMessage: LocaleKeys.familyVotingPickOneFirst.tr(),
        clearFeedback: true,
        clearWinnerResult: true,
      ));
      return;
    }
    final tied = state.candidates.where((c) => c.votes == maxVotes).toList();
    final winner = tied.first;
    emit(state.copyWith(
      winnerResult: VotingWinnerResult(
        winner: winner,
        totalVotes: state.totalVotes,
        isTieBreak: tied.length > 1,
      ),
      clearError: true,
      clearFeedback: true,
    ));
  }

  void clearWinnerResult() {
    if (state.winnerResult == null) return;
    emit(state.copyWith(clearWinnerResult: true));
  }

  // Household update logic
  Future<void> _persistHouseholdUpdate(
    HouseholdModel updated,
    HouseholdCubit householdCubit, {
    bool recomputeCandidates = false,
    String? successMessage,
  }) async {
    emit(state.copyWith(
      isUpdatingHousehold: true,
      clearError: true,
      clearFeedback: true,
    ));

    final ok = await householdCubit.updateHousehold(updated);
    if (isClosed) return;

    if (!ok) {
      emit(state.copyWith(
        isUpdatingHousehold: false,
        errorMessage: householdCubit.state.errorMessage ??
            LocaleKeys.familySaveError.tr(),
      ));
      return;
    }

    final refreshedHousehold = householdCubit.state.household ?? updated;
    emit(state.copyWith(
      isUpdatingHousehold: false,
      feedbackMessage: successMessage,
      candidates: recomputeCandidates
          ? _buildCandidates(refreshedHousehold, preserveVotes: true)
          : state.candidates,
    ));
  }

  // All the following methods are confirmed through the household cubit and then update the state accordingly.
  Future<void> updateHouseholdName(
    String newName,
    HouseholdCubit householdCubit,
  ) async {
    final trimmed = newName.trim();
    final current = householdCubit.state.household;
    if (current == null || trimmed.isEmpty || current.name == trimmed) return;
    await _persistHouseholdUpdate(
      current.copyWith(name: trimmed),
      householdCubit,
      recomputeCandidates: false,
      successMessage: LocaleKeys.familyEditNameSuccess.tr(),
    );
  }

  Future<void> updateFamilySize(
    int newSize,
    HouseholdCubit householdCubit,
  ) async {
    final current = householdCubit.state.household;
    if (current == null || current.familySize == newSize) return;
    final normalizedNames =
        HouseholdModel.normalizeMemberNames(current.memberNames, newSize);
    if (state.totalVotes > newSize) {
      resetVotes();
    }
    await _persistHouseholdUpdate(
      current.copyWith(familySize: newSize, memberNames: normalizedNames),
      householdCubit,
      recomputeCandidates: true,
    );
  }

  Future<void> updateMemberNames(
    List<String> names,
    HouseholdCubit householdCubit,
  ) async {
    final current = householdCubit.state.household;
    if (current == null) return;
    final normalized =
        HouseholdModel.normalizeMemberNames(names, current.familySize);
    await _persistHouseholdUpdate(
      current.copyWith(memberNames: normalized),
      householdCubit,
      recomputeCandidates: false,
      successMessage: LocaleKeys.familyEditMembersSuccess.tr(),
    );
  }

  Future<void> updateDailyBudget(
    int newBudget,
    HouseholdCubit householdCubit,
  ) async {
    final current = householdCubit.state.household;
    if (current == null || current.dailyBudget.round() == newBudget) return;
    await _persistHouseholdUpdate(
      current.copyWith(dailyBudget: newBudget.toDouble()),
      householdCubit,
      recomputeCandidates: true,
    );
  }

  Future<void> togglePreferredCategory(
    String category,
    HouseholdCubit householdCubit,
  ) async {
    final current = householdCubit.state.household;
    if (current == null) return;
    final updatedCategories = List<String>.from(current.preferredCategories);
    if (updatedCategories.contains(category)) {
      updatedCategories.remove(category);
    } else {
      updatedCategories.add(category);
    }
    await _persistHouseholdUpdate(
      current.copyWith(preferredCategories: updatedCategories),
      householdCubit,
      recomputeCandidates: true,
    );
  }

  Future<void> updateDislikedIngredients(
    List<String> dislikedIds,
    HouseholdCubit householdCubit,
  ) async {
    final current = householdCubit.state.household;
    if (current == null) return;
    await _persistHouseholdUpdate(
      current.copyWith(dislikedIngredientIds: dislikedIds),
      householdCubit,
      recomputeCandidates: true,
    );
  }

  Future<void> toggleNotifications(
    bool enabled,
    HouseholdCubit householdCubit,
  ) async {
    final current = householdCubit.state.household;
    if (current == null || current.notificationsEnabled == enabled) return;
    if (enabled) {
      await getIt<LocalNotificationService>().requestPermissions();
    }
    await _persistHouseholdUpdate(
      current.copyWith(notificationsEnabled: enabled),
      householdCubit,
    );
  }

  Future<void> updateReminderTime(
    TimeOfDay time,
    HouseholdCubit householdCubit,
  ) async {
    final current = householdCubit.state.household;
    if (current == null) return;
    final hh = time.hour.toString().padLeft(2, '0');
    final mm = time.minute.toString().padLeft(2, '0');
    final formatted = '$hh:$mm:00';
    if (current.reminderTime == formatted) return;

    getIt<NotificationSchedulerService>().allowReminderToday();
    await _persistHouseholdUpdate(
      current.copyWith(reminderTime: formatted),
      householdCubit,
    );
  }

  Future<void> logout() async {
    final result = await _authRepo.logout();
    if (isClosed) return;
    await result.fold(
      (error) async => emit(state.copyWith(errorMessage: error.errorMessage)),
      (_) async {
        _activeSuggestionsStore.clear();
        await getIt<NotificationSchedulerService>().clearAll();
        if (isClosed) return;
        emit(state.copyWith(isLoggedOut: true, clearError: true));
      },
    );
  }

  Future<void> deleteAccount() async {
    final result = await _authRepo.deleteAccount();
    if (isClosed) return;
    await result.fold(
      (error) async => emit(state.copyWith(errorMessage: error.errorMessage)),
      (_) async {
        _activeSuggestionsStore.clear();
        await getIt<NotificationSchedulerService>().clearAll();
        if (isClosed) return;
        emit(state.copyWith(isLoggedOut: true, clearError: true));
      },
    );
  }

  @override
  Future<void> close() {
    _pantrySub.cancel();
    _householdSub.cancel();
    _suggestionsSub.cancel();
    return super.close();
  }
}
