import 'package:bloc/bloc.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:tadbirrah/core/localization/locale_keys.dart';
import 'package:tadbirrah/core/services/household_setup_service.dart';
import 'package:tadbirrah/core/shared/household/data/models/ingredient_model.dart';
import 'package:tadbirrah/core/shared/household/data/repos/household_repo.dart';
import 'package:tadbirrah/core/shared/household/utils/household_preferences_helper.dart';

part 'household_setup_state.dart';

class HouseholdSetupCubit extends Cubit<HouseholdSetupState> {
  final HouseholdSetupService householdSetupService;
  final HouseholdRepo householdRepo;

  HouseholdSetupCubit({
    required this.householdSetupService,
    required this.householdRepo,
  }) : super(const HouseholdSetupState());

  Future<void> loadIngredients({int previewLimit = 8}) async {
    if (state.allIngredients.isNotEmpty) return;
    emit(state.copyWith(isLoadingIngredients: true));

    final ingredientsFuture = householdRepo.getAllIngredients();
    final householdFuture = householdRepo.getHousehold();

    final result = await ingredientsFuture;
    final householdRes = await householdFuture;
    if (isClosed) return;

    // Pre-fill family name captured during Sign Up (skip generic default 'بيتنا').
    String? prefilledName;
    if (state.familyName.trim().isEmpty) {
      householdRes.fold((_) {}, (household) {
        final trimmed = household.name.trim();
        if (trimmed.isNotEmpty && trimmed != 'بيتنا') {
          prefilledName = trimmed;
        }
      });
    }

    result.fold(
      (error) => emit(state.copyWith(
        familyName: prefilledName ?? state.familyName,
        isLoadingIngredients: false,
      )),
      (ingredients) {
        final preview = HouseholdPreferencesHelper.pickCuratedDislikedPreview(
          ingredients,
          limit: previewLimit,
        );
        emit(state.copyWith(
          familyName: prefilledName ?? state.familyName,
          allIngredients: ingredients,
          previewDislikedIngredients: preview,
          isLoadingIngredients: false,
        ));
      },
    );
  }

  void updateFamilyName(String name) {
    if (state.familyName == name) return;
    emit(state.copyWith(
      familyName: name,
      status: HouseholdSetupStatus.initial,
    ));
  }

  void incrementFamilySize() {
    if (state.familySize >= 12) return;
    emit(state.copyWith(
      familySize: state.familySize + 1,
      status: HouseholdSetupStatus.initial,
    ));
  }

  void decrementFamilySize() {
    if (state.familySize <= 1) return;
    final nextSize = state.familySize - 1;
    final trimmedNames = state.memberNames.length > nextSize
        ? state.memberNames.sublist(0, nextSize)
        : state.memberNames;
    emit(state.copyWith(
      familySize: nextSize,
      memberNames: trimmedNames,
      status: HouseholdSetupStatus.initial,
    ));
  }

  void updateMemberName(int index, String name) {
    if (index < 0 || index >= state.familySize) return;
    final updated = List<String>.of(state.memberNames);
    while (updated.length <= index) {
      updated.add('');
    }
    if (updated[index] == name) return;
    updated[index] = name;
    emit(state.copyWith(
      memberNames: updated,
      status: HouseholdSetupStatus.initial,
    ));
  }

  void selectBudget(int budget) {
    if (state.selectedBudget == budget) return;
    emit(state.copyWith(
      selectedBudget: budget,
      status: HouseholdSetupStatus.initial,
    ));
  }

  void toggleCategory(String categoryKey) {
    final updated = Set<String>.of(state.selectedCategories);
    if (!updated.remove(categoryKey)) {
      updated.add(categoryKey);
    }
    emit(state.copyWith(
      selectedCategories: updated,
      status: HouseholdSetupStatus.initial,
    ));
  }

  void toggleDislikedIngredient(String ingredientId) {
    final updated = Set<String>.of(state.dislikedIngredientIds);
    if (!updated.remove(ingredientId)) {
      updated.add(ingredientId);
    }
    emit(state.copyWith(
      dislikedIngredientIds: updated,
      status: HouseholdSetupStatus.initial,
    ));
  }

  void setDislikedIngredients(Set<String> ingredientIds) {
    emit(state.copyWith(
      dislikedIngredientIds: Set<String>.of(ingredientIds),
      status: HouseholdSetupStatus.initial,
    ));
  }

  Future<void> completeHouseholdSetup() async {
    if (!state.isFormComplete) {
      emit(state.copyWith(
        status: HouseholdSetupStatus.failure,
        errorMessage: LocaleKeys.setupIncompleteError.tr(),
      ));
      return;
    }

    emit(state.copyWith(status: HouseholdSetupStatus.loading));
    final result = await householdRepo.saveHouseholdSetup(
      name: state.familyName.trim(),
      familySize: state.familySize,
      memberNames: state.memberNames,
      dailyBudget: state.selectedBudget!.toDouble(),
      preferredCategories: state.selectedCategories.toList(),
      dislikedIngredientIds: state.dislikedIngredientIds.toList(),
    );
    if (isClosed) return;
    await result.fold(
      (error) async {
        emit(state.copyWith(
          status: HouseholdSetupStatus.failure,
          errorMessage: error.errorMessage,
        ));
      },
      (_) async {
        await householdSetupService.setHouseholdSetupScreenSeen();
        if (isClosed) return;
        emit(state.copyWith(status: HouseholdSetupStatus.success));
      },
    );
  }
}
