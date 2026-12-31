import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:tadbirrah/core/services/notification_scheduler_service.dart';
import 'package:tadbirrah/core/shared/household/data/repos/household_repo.dart';
import 'package:tadbirrah/features/meal_history/data/models/meal_log_model.dart';
import 'package:tadbirrah/features/meal_history/data/repos/meal_history_repo.dart';
import 'package:tadbirrah/features/recipe_details/data/repos/recipe_details_repo.dart';

part 'meal_history_state.dart';

class MealHistoryCubit extends Cubit<MealHistoryState> {
  final MealHistoryRepo mealHistoryRepo;
  final HouseholdRepo householdRepo;
  final RecipeDetailsRepo recipeDetailsRepo;
  final NotificationSchedulerService notificationScheduler;
  late final StreamSubscription<void> _notesSub;

  MealHistoryCubit({
    required this.mealHistoryRepo,
    required this.householdRepo,
    required this.recipeDetailsRepo,
    required this.notificationScheduler,
  }) : super(const MealHistoryState()) {
    _notesSub = recipeDetailsRepo.onNotesChanged.listen((_) => _refreshNotes());
  }

  Future<void> _refreshNotes() async {
    if (isClosed) return;
    final res = await recipeDetailsRepo.getRecipeIdsWithNotes();
    if (isClosed) return;
    res.fold(
      (_) {},
      (ids) => emit(state.copyWith(recipeIdsWithNotes: ids)),
    );
  }

  Future<void> loadMealHistory() async {
    emit(state.copyWith(
      status: MealHistoryStatus.loading,
      clearError: true,
    ));

    final logsFuture = mealHistoryRepo.getRecentMealLogs(days: 7);
    final householdFuture = householdRepo.getHousehold();
    final notesFuture = recipeDetailsRepo.getRecipeIdsWithNotes();

    final logsRes = await logsFuture;
    final householdRes = await householdFuture;
    final notesRes = await notesFuture;

    if (isClosed) return;

    final noteIds = notesRes.getOrElse(() => state.recipeIdsWithNotes);

    int familySize = state.familySize;
    double dailyBudget = state.dailyBudget;
    householdRes.fold(
      (_) {},
      (household) {
        if (household.familySize > 0) familySize = household.familySize;
        if (household.dailyBudget > 0) dailyBudget = household.dailyBudget;
      },
    );

    logsRes.fold(
      (err) => emit(state.copyWith(
        status: MealHistoryStatus.failure,
        familySize: familySize,
        dailyBudget: dailyBudget,
        errorMessage: err.errorMessage,
      )),
      (logs) => emit(state.copyWith(
        status: MealHistoryStatus.loaded,
        logs: logs,
        recipeIdsWithNotes: noteIds,
        familySize: familySize,
        dailyBudget: dailyBudget,
        clearError: true,
      )),
    );
  }

  Future<void> deleteMealLog(String logId) async {
    final previousLogs = state.logs;
    final deletedLog =
        previousLogs.where((log) => log.id == logId).firstOrNull;
    emit(state.copyWith(
      logs: previousLogs.where((log) => log.id != logId).toList(),
      clearError: true,
    ));

    final result = await mealHistoryRepo.deleteMealLog(logId);
    if (isClosed) return;

    result.fold(
      (err) => emit(state.copyWith(
        logs: previousLogs,
        errorMessage: err.errorMessage,
      )),
      (_) {
        if (deletedLog != null) {
          final now = DateTime.now();
          final cooked = deletedLog.cookedAt;
          final isToday = cooked.year == now.year &&
              cooked.month == now.month &&
              cooked.day == now.day;
          if (isToday) {
            recipeDetailsRepo.clearCookedTodayCacheFor(deletedLog.recipe.id);
            unawaited(
              notificationScheduler.unmarkRecipeCooked(deletedLog.recipe.id),
            );
          }
        }
      },
    );
  }

  @override
  Future<void> close() {
    _notesSub.cancel();
    return super.close();
  }
}
