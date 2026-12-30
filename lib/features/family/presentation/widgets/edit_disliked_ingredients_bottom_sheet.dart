import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:tadbirrah/core/localization/locale_keys.dart';
import 'package:tadbirrah/core/shared/household/data/models/ingredient_model.dart';
import 'package:tadbirrah/core/shared/household/widgets/disliked_ingredients_bottom_sheet.dart';

class EditDislikedIngredientsBottomSheet {
  EditDislikedIngredientsBottomSheet._();

  static Future<void> show(
    BuildContext context, {
    required List<IngredientModel> allIngredients,
    required List<String> initialSelectedIds,
    required ValueChanged<List<String>> onSave,
  }) {
    return DislikedIngredientsBottomSheet.show(
      context,
      allIngredients: allIngredients,
      initialSelectedIds: initialSelectedIds.toSet(),
      confirmButtonText: LocaleKeys.familySaveChanges.tr(),
      onConfirm: onSave,
    );
  }
}
