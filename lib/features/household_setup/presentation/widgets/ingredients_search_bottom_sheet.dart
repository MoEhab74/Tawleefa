import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:tadbirrah/core/localization/locale_keys.dart';
import 'package:tadbirrah/core/shared/household/widgets/disliked_ingredients_bottom_sheet.dart';
import 'package:tadbirrah/features/household_setup/presentation/manager/cubit/household_setup_cubit.dart';

class IngredientsSearchBottomSheet {
  IngredientsSearchBottomSheet._();

  static Future<void> show(BuildContext context) async {
    final cubit = context.read<HouseholdSetupCubit>();
    if (cubit.state.allIngredients.isEmpty &&
        !cubit.state.isLoadingIngredients) {
      await cubit.loadIngredients();
    }
    if (!context.mounted) return;

    return DislikedIngredientsBottomSheet.show(
      context,
      allIngredients: cubit.state.allIngredients,
      initialSelectedIds: cubit.state.dislikedIngredientIds,
      confirmButtonText: LocaleKeys.setupDoneBtn.tr(),
      useRootNavigator: false,
      onSelectionChanged: cubit.setDislikedIngredients,
      onConfirm: (ids) => cubit.setDislikedIngredients(ids.toSet()),
    );
  }
}
