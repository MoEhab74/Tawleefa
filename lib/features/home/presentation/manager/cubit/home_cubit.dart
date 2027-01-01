import 'dart:async';

import 'package:bloc/bloc.dart';
import 'package:tadbirrah/core/services/local_notification_service.dart';
import 'package:tadbirrah/core/services/notification_scheduler_service.dart';
import 'package:tadbirrah/core/shared/household/data/models/household_model.dart';
import 'package:tadbirrah/core/shared/household/data/repos/household_repo.dart';
import 'package:tadbirrah/features/favorites/data/repos/favorites_repo.dart';
import 'package:tadbirrah/features/home/data/models/recipe_model.dart';
import 'package:tadbirrah/features/home/data/models/recommended_recipe_model.dart';
import 'package:tadbirrah/features/home/data/repos/home_repo.dart';
import 'package:tadbirrah/features/home/data/services/active_suggestions_store.dart';
import 'package:tadbirrah/features/home/data/services/recipe_recommendation_engine.dart';
import 'package:tadbirrah/features/kitchen/data/models/pantry_item_model.dart';
import 'package:tadbirrah/features/kitchen/data/repos/kitchen_repo.dart';
import 'package:tadbirrah/features/recipe_details/data/repos/recipe_details_repo.dart';

part 'home_state.dart';

class HomeCubit extends Cubit<HomeState> {
  final HomeRepo homeRepo;
  final KitchenRepo kitchenRepo;
  final HouseholdRepo householdRepo;
  final FavoritesRepo favoritesRepo;
  final RecipeDetailsRepo recipeDetailsRepo;
  final RecipeRecommendationEngine recommendationEngine;
  final ActiveSuggestionsStore activeSuggestionsStore;
  late final StreamSubscription<FavoriteChangeEvent> _favoritesSub;
  late final StreamSubscription<void> _pantrySub;
  late final StreamSubscription<HouseholdModel> _householdSub;
  late final StreamSubscription<MealLoggedEvent> _mealLoggedSub;
  late final StreamSubscription<List<RecipeModel>> _recipesCatalogSub;
  late final StreamSubscription<void> _votingShuffleSub;
  final NotificationSchedulerService notificationScheduler;
  final LocalNotificationService localNotifications;
  String _lastComputedDateIso = _todayIso();

  static String _todayIso([DateTime? reference]) {
    final now = reference ?? DateTime.now();
    return '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
  }

  HomeCubit({
    required this.homeRepo,
    required this.kitchenRepo,
    required this.householdRepo,
    required this.favoritesRepo,
    required this.recipeDetailsRepo,
    required this.recommendationEngine,
    required this.activeSuggestionsStore,
    required this.notificationScheduler,
    required this.localNotifications,
  }) : super(
          HomeState(
            selectedMealType: MealType.defaultForTime(DateTime.now()),
          ),
        ) {
    _favoritesSub = favoritesRepo.onFavoritesChanged.listen(_onFavoriteChanged);
    _pantrySub = kitchenRepo.onPantryChanged.listen((_) => _refreshPantry());
    _householdSub =
        householdRepo.onHouseholdChanged.listen(_onHouseholdChanged);
    _mealLoggedSub = recipeDetailsRepo.onMealLogged.listen(_onMealLogged);
    _recipesCatalogSub =
        homeRepo.onRecipesCatalogUpdated.listen(_onRecipesCatalogUpdated);
    _votingShuffleSub = activeSuggestionsStore.onShuffleRequested.listen((_) {
      if (!isClosed) shuffleSuggestions();
    });
  }

  void _emitAndPublish(HomeState nextState) {
    emit(nextState);
    if (nextState.recommendedRecipes.isNotEmpty) {
      activeSuggestionsStore.publish(
        visibleSuggestions: nextState.visibleSuggestions,
        totalEligibleCount: nextState.recommendedRecipes.length,
        mealType: nextState.selectedMealType,
        mood: nextState.selectedMood,
      );
    } else if (nextState.allRecipes.isNotEmpty) {
      activeSuggestionsStore.clear();
    }
  }

  void _onRecipesCatalogUpdated(List<RecipeModel> updatedRecipes) {
    if (isClosed || updatedRecipes.isEmpty) return;
    final household = state.household;
    if (household == null) {
      emit(state.copyWith(allRecipes: updatedRecipes));
      return;
    }

    final recommendations = _computeRecommendations(
      allRecipes: updatedRecipes,
      household: household,
      pantryItems: state.pantryItems,
      mealHistory: state.mealHistory,
      recentMealLogIds: state.recentMealLogIds,
      favoriteRecipeIds: state.favoriteRecipeIds,
      skippedRecipeIds: state.skippedRecipeIds,
      shownRecipeIds: state.shownRecipeIds,
      mood: state.selectedMood,
      shuffleSeed: state.shuffleSeed,
      budgetOverride: state.activeBudget,
    );

    _emitAndPublish(state.copyWith(
      allRecipes: updatedRecipes,
      recommendedRecipes: recommendations,
    ));
    _syncNotifications(
      household: household,
      allRecipes: updatedRecipes,
      pantryItems: state.pantryItems,
      recentMealLogRecipeIds: state.recentMealLogIds,
    );
  }

  List<RecommendedRecipeModel> _computeRecommendations({
    required List<RecipeModel> allRecipes,
    required HouseholdModel household,
    required List<PantryItemModel> pantryItems,
    required List<MealLogSummary> mealHistory,
    required Set<String> recentMealLogIds,
    required Set<String> favoriteRecipeIds,
    required Set<String> skippedRecipeIds,
    required Set<String> shownRecipeIds,
    required RecommendationMood mood,
    required int shuffleSeed,
    MealType? mealType,
    double? budgetOverride,
  }) {
    _lastComputedDateIso = _todayIso();
    return recommendationEngine.recommend(
      allRecipes: allRecipes,
      household: household,
      pantryItems: pantryItems,
      mealHistory: mealHistory,
      recentMealLogRecipeIds: recentMealLogIds,
      favoriteRecipeIds: favoriteRecipeIds,
      skippedRecipeIds: skippedRecipeIds,
      recentlyShownRecipeIds: shownRecipeIds,
      budgetOverride: budgetOverride,
      mealType: mealType ?? state.selectedMealType,
      mood: mood,
      shuffleSeed: shuffleSeed,
    );
  }

  Set<String> _recentIdsFromHistory(List<MealLogSummary> history) {
    final cutoff = DateTime.now().subtract(const Duration(days: 7));
    return history
        .where((e) => !e.cookedAt.isBefore(cutoff))
        .map((e) => e.recipeId)
        .toSet();
  }

  void _onHouseholdChanged(HouseholdModel updatedHousehold) {
    if (isClosed) return;
    if (state.allRecipes.isEmpty) {
      emit(state.copyWith(
        household: updatedHousehold,
        activeBudget: updatedHousehold.dailyBudget,
      ));
      return;
    }

    final recommendations = _computeRecommendations(
      allRecipes: state.allRecipes,
      household: updatedHousehold,
      pantryItems: state.pantryItems,
      mealHistory: state.mealHistory,
      recentMealLogIds: state.recentMealLogIds,
      favoriteRecipeIds: state.favoriteRecipeIds,
      skippedRecipeIds: state.skippedRecipeIds,
      shownRecipeIds: const {},
      mood: state.selectedMood,
      shuffleSeed: 0,
      budgetOverride: updatedHousehold.dailyBudget,
    );

    _emitAndPublish(state.copyWith(
      household: updatedHousehold,
      activeBudget: updatedHousehold.dailyBudget,
      recommendedRecipes: recommendations,
      shownRecipeIds: const {},
      shuffleSeed: 0,
      currentOffset: 0,
    ));
    _syncNotifications(
      household: updatedHousehold,
      allRecipes: state.allRecipes,
      pantryItems: state.pantryItems,
      recentMealLogRecipeIds: state.recentMealLogIds,
    );
  }

  void _onMealLogged(MealLoggedEvent event) {
    if (isClosed) return;
    final recipeId = event.recipeId;
    final updatedMealIds = Set<String>.of(state.recentMealLogIds)
      ..add(recipeId);
    final updatedHistory = [
      MealLogSummary(recipeId: recipeId, cookedAt: DateTime.now()),
      ...state.mealHistory,
    ];
    final cookedRecipe = event.recipe ??
        state.allRecipes
            .where((r) => r.id == recipeId)
            .cast<RecipeModel?>()
            .firstOrNull;
    if (state.allRecipes.isEmpty) {
      emit(state.copyWith(
        recentMealLogIds: updatedMealIds,
        mealHistory: updatedHistory,
      ));
      if (cookedRecipe != null) {
        unawaited(
          notificationScheduler.markRecipeCooked(
            cookedRecipe,
            mealType: event.mealType,
          ),
        );
      }
      return;
    }

    final household = state.household ?? const HouseholdModel(id: '');
    final recommendations = _computeRecommendations(
      allRecipes: state.allRecipes,
      household: household,
      pantryItems: state.pantryItems,
      mealHistory: updatedHistory,
      recentMealLogIds: updatedMealIds,
      favoriteRecipeIds: state.favoriteRecipeIds,
      skippedRecipeIds: state.skippedRecipeIds,
      shownRecipeIds: const {},
      mood: state.selectedMood,
      shuffleSeed: 0,
      budgetOverride: state.activeBudget,
    );

    _emitAndPublish(state.copyWith(
      recentMealLogIds: updatedMealIds,
      mealHistory: updatedHistory,
      recommendedRecipes: recommendations,
      shownRecipeIds: const {},
      shuffleSeed: 0,
      currentOffset: 0,
    ));

    unawaited(() async {
      if (cookedRecipe != null) {
        await notificationScheduler.markRecipeCooked(
          cookedRecipe,
          mealType: event.mealType,
        );
      }
      await notificationScheduler.syncAll(
        household: household,
        allRecipes: state.allRecipes,
        pantryItems: state.pantryItems,
        recentMealLogRecipeIds: updatedMealIds,
      );
    }());
  }

  Future<void> _refreshPantry() async {
    if (isClosed || state.allRecipes.isEmpty) return;
    // Read straight from Drift (0ms) — KitchenRepo already updated it before notifying.
    final pantryItems = await kitchenRepo.getCachedPantryItems();
    if (isClosed) return;

    final household = state.household ?? const HouseholdModel(id: '');
    final recommendations = _computeRecommendations(
      allRecipes: state.allRecipes,
      household: household,
      pantryItems: pantryItems,
      mealHistory: state.mealHistory,
      recentMealLogIds: state.recentMealLogIds,
      favoriteRecipeIds: state.favoriteRecipeIds,
      skippedRecipeIds: state.skippedRecipeIds,
      shownRecipeIds: const {},
      mood: state.selectedMood,
      shuffleSeed: 0,
      budgetOverride: state.activeBudget,
    );

    _emitAndPublish(
      state.copyWith(
        pantryItems: pantryItems,
        recommendedRecipes: recommendations,
        shownRecipeIds: const {},
        shuffleSeed: 0,
        currentOffset: 0,
      ),
    );

    _syncNotifications(
      household: household,
      allRecipes: state.allRecipes,
      pantryItems: pantryItems,
      recentMealLogRecipeIds: state.recentMealLogIds,
    );
  }

  void _onFavoriteChanged(FavoriteChangeEvent event) {
    if (isClosed) return;
    final updated = Set<String>.of(state.favoriteRecipeIds);
    if (event.isFavorite) {
      updated.add(event.recipeId);
    } else {
      updated.remove(event.recipeId);
    }
    emit(state.copyWith(favoriteRecipeIds: updated));
  }

  Future<void> loadHomeData() async {
    emit(state.copyWith(status: HomeStatus.loading));

    // Fetch all 5 data sources in parallel
    final householdFuture = householdRepo.getHousehold();
    final pantryFuture = kitchenRepo.getPantryItems();
    final recipesFuture = homeRepo.getAllRecipesWithIngredients();
    final mealHistoryFuture = homeRepo.getMealLogHistory(days: 60);
    final favoritesFuture = favoritesRepo.getFavoriteRecipeIds();

    final householdResult = await householdFuture;
    final pantryResult = await pantryFuture;
    final recipesResult = await recipesFuture;
    final mealHistoryResult = await mealHistoryFuture;
    final favoritesResult = await favoritesFuture;
    if (isClosed) return;

    recipesResult.fold(
      (error) => emit(
        state.copyWith(
          status: HomeStatus.failure,
          errorMessage: error.errorMessage,
        ),
      ),
      (allRecipes) {
        final household = householdResult.fold(
          (_) => state.household ?? const HouseholdModel(id: ''),
          (h) => h,
        );
        final pantryItems = pantryResult.getOrElse(() => const []);
        final mealHistory = mealHistoryResult.getOrElse(() => const []);
        final recentMealLogs = _recentIdsFromHistory(mealHistory);
        final favoriteIds = favoritesResult.getOrElse(() => const {});

        final recommendations = _computeRecommendations(
          allRecipes: allRecipes,
          household: household,
          pantryItems: pantryItems,
          mealHistory: mealHistory,
          recentMealLogIds: recentMealLogs,
          favoriteRecipeIds: favoriteIds,
          skippedRecipeIds: state.skippedRecipeIds,
          shownRecipeIds: const {},
          mood: state.selectedMood,
          shuffleSeed: 0,
        );

        _emitAndPublish(
          state.copyWith(
            status: HomeStatus.success,
            household: household,
            allRecipes: allRecipes,
            recommendedRecipes: recommendations,
            pantryItems: pantryItems,
            mealHistory: mealHistory,
            recentMealLogIds: recentMealLogs,
            favoriteRecipeIds: favoriteIds,
            shownRecipeIds: const {},
            shuffleSeed: 0,
            currentOffset: 0,
            activeBudget: household.dailyBudget,
          ),
        );

        _syncNotifications(
          household: household,
          allRecipes: allRecipes,
          pantryItems: pantryItems,
          recentMealLogRecipeIds: recentMealLogs,
          requestPermissionIfEnabled: true,
        );
      },
    );
  }

  /// Switch active meal slot (breakfast/lunch/dinner/side) with 0ms local re-rank
  void selectMealType(MealType mealType) {
    if (state.selectedMealType == mealType) return;
    if (state.allRecipes.isEmpty) {
      emit(state.copyWith(selectedMealType: mealType));
      return;
    }

    final household = state.household ?? const HouseholdModel(id: '');
    final recommendations = _computeRecommendations(
      allRecipes: state.allRecipes,
      household: household,
      pantryItems: state.pantryItems,
      mealHistory: state.mealHistory,
      recentMealLogIds: state.recentMealLogIds,
      favoriteRecipeIds: state.favoriteRecipeIds,
      skippedRecipeIds: state.skippedRecipeIds,
      shownRecipeIds: const {},
      mealType: mealType,
      mood: state.selectedMood,
      shuffleSeed: 0,
      budgetOverride: state.activeBudget,
    );

    _emitAndPublish(
      state.copyWith(
        selectedMealType: mealType,
        recommendedRecipes: recommendations,
        shownRecipeIds: const {},
        shuffleSeed: 0,
        currentOffset: 0,
      ),
    );
  }

  /// Switch today's recommendation mood (0ms local re-rank)
  void selectMood(RecommendationMood mood) {
    if (state.selectedMood == mood) return;
    if (state.allRecipes.isEmpty) {
      emit(state.copyWith(selectedMood: mood));
      return;
    }

    final household = state.household ?? const HouseholdModel(id: '');
    final recommendations = _computeRecommendations(
      allRecipes: state.allRecipes,
      household: household,
      pantryItems: state.pantryItems,
      mealHistory: state.mealHistory,
      recentMealLogIds: state.recentMealLogIds,
      favoriteRecipeIds: state.favoriteRecipeIds,
      skippedRecipeIds: state.skippedRecipeIds,
      shownRecipeIds: const {},
      mood: mood,
      shuffleSeed: 0,
      budgetOverride: state.activeBudget,
    );

    _emitAndPublish(
      state.copyWith(
        selectedMood: mood,
        recommendedRecipes: recommendations,
        shownRecipeIds: const {},
        shuffleSeed: 0,
        currentOffset: 0,
      ),
    );
  }

  /// Temporarily deprioritize a recipe for this session ("مش النهارده")
  void skipRecipe(String recipeId) {
    if (state.allRecipes.isEmpty) return;

    final updatedSkipped = Set<String>.of(state.skippedRecipeIds)
      ..add(recipeId);
    final household = state.household ?? const HouseholdModel(id: '');

    final recommendations = _computeRecommendations(
      allRecipes: state.allRecipes,
      household: household,
      pantryItems: state.pantryItems,
      mealHistory: state.mealHistory,
      recentMealLogIds: state.recentMealLogIds,
      favoriteRecipeIds: state.favoriteRecipeIds,
      skippedRecipeIds: updatedSkipped,
      shownRecipeIds: state.shownRecipeIds,
      mood: state.selectedMood,
      shuffleSeed: state.shuffleSeed,
      budgetOverride: state.activeBudget,
    );

    _emitAndPublish(
      state.copyWith(
        skippedRecipeIds: updatedSkipped,
        recommendedRecipes: recommendations,
        currentOffset: 0,
      ),
    );
  }

  /// Restore a skipped recipe in this session (supports Undo)
  void undoSkipRecipe(String recipeId) {
    if (!state.skippedRecipeIds.contains(recipeId) || state.allRecipes.isEmpty) {
      return;
    }

    final updatedSkipped = Set<String>.of(state.skippedRecipeIds)
      ..remove(recipeId);
    final household = state.household ?? const HouseholdModel(id: '');

    final recommendations = _computeRecommendations(
      allRecipes: state.allRecipes,
      household: household,
      pantryItems: state.pantryItems,
      mealHistory: state.mealHistory,
      recentMealLogIds: state.recentMealLogIds,
      favoriteRecipeIds: state.favoriteRecipeIds,
      skippedRecipeIds: updatedSkipped,
      shownRecipeIds: state.shownRecipeIds,
      mood: state.selectedMood,
      shuffleSeed: state.shuffleSeed,
      budgetOverride: state.activeBudget,
    );

    _emitAndPublish(
      state.copyWith(
        skippedRecipeIds: updatedSkipped,
        recommendedRecipes: recommendations,
        currentOffset: 0,
      ),
    );
  }

  /// Smart Refresh: remembers already-seen picks and generates a fresh,
  /// category-diverse batch of 3 suggestions without calling Supabase.
  void shuffleSuggestions() {
    if (state.recommendedRecipes.length <= 3 || state.allRecipes.isEmpty) {
      return;
    }

    final currentVisibleIds =
        state.visibleSuggestions.map((e) => e.recipe.id).toSet();
    final updatedShown = Set<String>.of(state.shownRecipeIds)
      ..addAll(currentVisibleIds);

    // If the user has cycled through almost all eligible recipes, reset the
    // seen memory (keeping only the current 3) so the next batch stays fresh.
    final effectiveShown =
        updatedShown.length >= state.recommendedRecipes.length - 1
            ? currentVisibleIds
            : updatedShown;

    final nextSeed = state.shuffleSeed + 1;
    final household = state.household ?? const HouseholdModel(id: '');

    final refreshed = _computeRecommendations(
      allRecipes: state.allRecipes,
      household: household,
      pantryItems: state.pantryItems,
      mealHistory: state.mealHistory,
      recentMealLogIds: state.recentMealLogIds,
      favoriteRecipeIds: state.favoriteRecipeIds,
      skippedRecipeIds: state.skippedRecipeIds,
      shownRecipeIds: effectiveShown,
      mood: state.selectedMood,
      shuffleSeed: nextSeed,
      budgetOverride: state.activeBudget,
    );

    _emitAndPublish(
      state.copyWith(
        recommendedRecipes: refreshed,
        shownRecipeIds: effectiveShown,
        shuffleSeed: nextSeed,
        currentOffset: 0,
      ),
    );
  }

  /// Optimistic favorite toggle with rollback if Supabase fails
  Future<void> toggleFavorite(String recipeId) async {
    final previousFavs = state.favoriteRecipeIds;
    final isCurrentlyFav = previousFavs.contains(recipeId);
    final updatedFavs = Set<String>.of(previousFavs);

    if (isCurrentlyFav) {
      updatedFavs.remove(recipeId);
    } else {
      updatedFavs.add(recipeId);
    }

    emit(state.copyWith(favoriteRecipeIds: updatedFavs));

    final recipe = state.allRecipes
        .where((r) => r.id == recipeId)
        .cast<RecipeModel?>()
        .firstOrNull;

    final result = await favoritesRepo.toggleFavorite(
      recipeId: recipeId,
      isCurrentlyFavorite: isCurrentlyFav,
      recipe: recipe,
    );
    if (isClosed) return;

    result.fold(
      (error) {
        emit(
          state.copyWith(
            favoriteRecipeIds: previousFavs,
            errorMessage: error.errorMessage,
          ),
        );
      },
      (_) {},
    );
  }

  /// Recomputes recommendations & resyncs notifications if the calendar day
  /// rolled over while the app stayed alive in the background, ensuring newly
  /// expired items immediately drop out of suggestions and rescue badges.
  void refreshIfDayChanged() {
    final todayIso = _todayIso();
    if (isClosed || todayIso == _lastComputedDateIso) return;
    _lastComputedDateIso = todayIso;
    if (state.allRecipes.isEmpty || state.household == null) return;

    final household = state.household!;
    final recommendations = _computeRecommendations(
      allRecipes: state.allRecipes,
      household: household,
      pantryItems: state.pantryItems,
      mealHistory: state.mealHistory,
      recentMealLogIds: state.recentMealLogIds,
      favoriteRecipeIds: state.favoriteRecipeIds,
      skippedRecipeIds: state.skippedRecipeIds,
      shownRecipeIds: const {},
      mood: state.selectedMood,
      shuffleSeed: 0,
      budgetOverride: state.activeBudget,
    );

    _emitAndPublish(
      state.copyWith(
        recommendedRecipes: recommendations,
        shownRecipeIds: const {},
        shuffleSeed: 0,
        currentOffset: 0,
      ),
    );

    _syncNotifications(
      household: household,
      allRecipes: state.allRecipes,
      pantryItems: state.pantryItems,
      recentMealLogRecipeIds: state.recentMealLogIds,
    );
  }

  /// Quickly adjust today's budget and re-rank suggestions immediately
  Future<void> updateDailyBudget(double newBudget) async {
    final household = state.household;
    if (household == null) return;

    final updatedHousehold = household.copyWith(dailyBudget: newBudget);
    final newRecommendations = _computeRecommendations(
      allRecipes: state.allRecipes,
      household: updatedHousehold,
      pantryItems: state.pantryItems,
      mealHistory: state.mealHistory,
      recentMealLogIds: state.recentMealLogIds,
      favoriteRecipeIds: state.favoriteRecipeIds,
      skippedRecipeIds: state.skippedRecipeIds,
      shownRecipeIds: const {},
      mood: state.selectedMood,
      shuffleSeed: 0,
      budgetOverride: newBudget,
    );

    _emitAndPublish(
      state.copyWith(
        household: updatedHousehold,
        activeBudget: newBudget,
        recommendedRecipes: newRecommendations,
        shownRecipeIds: const {},
        shuffleSeed: 0,
        currentOffset: 0,
      ),
    );

    await householdRepo.updateHousehold(updatedHousehold);
  }

  /// بتعيد جدولة الإشعارات في الخلفية بدون ما تعطل الـ UI
  void _syncNotifications({
    required HouseholdModel household,
    required List<RecipeModel> allRecipes,
    required List<PantryItemModel> pantryItems,
    required Set<String> recentMealLogRecipeIds,
    bool requestPermissionIfEnabled = false,
  }) {
    if (allRecipes.isEmpty) return;
    // Run in a separate microtask to avoid blocking the UI so that we use unawaited()
    unawaited(() async {
      if (requestPermissionIfEnabled && household.notificationsEnabled) {
        await localNotifications.requestPermissions();
      }
      await notificationScheduler.syncAll(
        household: household,
        allRecipes: allRecipes,
        pantryItems: pantryItems,
        recentMealLogRecipeIds: recentMealLogRecipeIds,
      );
    }());
  }

  @override
  Future<void> close() {
    _favoritesSub.cancel();
    _pantrySub.cancel();
    _householdSub.cancel();
    _mealLoggedSub.cancel();
    _recipesCatalogSub.cancel();
    _votingShuffleSub.cancel();
    return super.close();
  }
}
