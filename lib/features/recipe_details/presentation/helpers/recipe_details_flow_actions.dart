import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:tadbirrah/core/functions/animated_snack_bar.dart';
import 'package:tadbirrah/core/functions/app_warning_dialog.dart';
import 'package:tadbirrah/core/localization/locale_keys.dart';
import 'package:tadbirrah/core/services/get_it_service.dart';
import 'package:tadbirrah/features/cooking_mode/presentation/manager/cubit/cooking_mode_cubit.dart';
import 'package:tadbirrah/features/cooking_mode/presentation/views/cooking_mode_view.dart';
import 'package:tadbirrah/features/home/data/models/recipe_model.dart';
import 'package:tadbirrah/features/recipe_details/presentation/manager/cubit/recipe_details_cubit.dart';
import 'package:tadbirrah/features/recipe_details/presentation/widgets/post_cooking_quick_note_sheet.dart';
import 'package:tadbirrah/features/shopping_list/data/models/shopping_item_model.dart';
import 'package:tadbirrah/features/shopping_list/data/repos/shopping_repo.dart';
import 'package:tadbirrah/features/shopping_list/presentation/manager/cubit/shopping_cubit.dart';
import 'package:tadbirrah/features/shopping_list/presentation/views/shopping_list_view.dart';

/// Orchestrates multi-step user flows triggered from [RecipeDetailsView]
/// (shopping list sync, cooked-today pantry deduction & quick note, and cooking mode).
abstract final class RecipeDetailsFlowActions {
  static Future<void> addMissingToShopping(
    BuildContext context, {
    required RecipeDetailsCubit cubit,
    required RecipeDetailsState state,
    required RecipeModel recipe,
  }) async {
    if (state.missingCount == 0) {
      AppSnackBar.showSuccess(
        context,
        message: LocaleKeys.recipeNoMissingItems.tr(),
      );
      return;
    }

    // Only add missing ingredients that aren't already in the shopping list.
    final newMissingItems = state.requiredIngredients
        .where(
          (ing) =>
              !state.isIngredientAvailable(ing) &&
              !state.shoppingItemIds.contains(ing.ingredientId),
        )
        .map(
          (ing) => ShoppingItemModel(
            ingredientId: ing.ingredientId,
            nameAr: ing.ingredient?.nameAr ?? '',
            category: ing.ingredient?.category ?? '',
            quantity: state.missingQuantity(ing),
            unit: ing.unit,
            estimatedCostEgp: state.missingIngredientCostEgp(ing),
          ),
        )
        .toList();

    if (newMissingItems.isNotEmpty) {
      await getIt<ShoppingRepo>().addOrMergeItems(newMissingItems);
      if (!context.mounted) return;
      AppSnackBar.showSuccess(
        context,
        message: LocaleKeys.shoppingAddedFromRecipe.tr(
          namedArgs: {'count': '${newMissingItems.length}'},
        ),
      );
    }

    if (!context.mounted) return;
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => BlocProvider(
          create: (_) => getIt<ShoppingCubit>()..loadItems(),
          child: const ShoppingListView(),
        ),
      ),
    );

    if (context.mounted) {
      cubit.loadRecipe(recipe, preserveServings: true);
    }
  }

  static Future<void> markCookedToday(
    BuildContext context, {
    required RecipeDetailsCubit cubit,
    required RecipeModel recipe,
  }) async {
    final logged = await cubit.markCookedToday(
      successMessage: LocaleKeys.recipeCookedTodaySuccess.tr(),
    );
    if (!logged || !context.mounted) return;

    if (cubit.hasPantryIngredientsForRecipe) {
      final shouldDeduct = await showAppWarningDialog(
        context,
        title: LocaleKeys.recipeDeductPantryTitle.tr(),
        message: LocaleKeys.recipeDeductPantryMessage.tr(
          namedArgs: {'name': recipe.nameAr},
        ),
        confirmText: LocaleKeys.recipeDeductPantryConfirm.tr(),
        cancelText: LocaleKeys.recipeDeductPantrySkip.tr(),
      );

      if (shouldDeduct == true && context.mounted) {
        final count = await cubit.deductUsedIngredientsFromPantry();
        if (count > 0 && context.mounted) {
          AppSnackBar.showSuccess(
            context,
            message: LocaleKeys.recipeDeductPantrySuccess.tr(
              namedArgs: {'count': '$count'},
            ),
          );
        }
      }
    }

    if (!context.mounted) return;
    final quickNote = await PostCookingQuickNoteSheet.show(context);
    if (quickNote != null && quickNote.isNotEmpty && context.mounted) {
      await cubit.addNote(quickNote);
      if (context.mounted) {
        AppSnackBar.showSuccess(
          context,
          message: LocaleKeys.recipeQuickNoteSavedSuccess.tr(),
        );
      }
    }
  }

  static Future<void> startCooking(
    BuildContext context, {
    required RecipeDetailsCubit cubit,
    required RecipeDetailsState state,
    required RecipeModel recipe,
  }) async {
    if (state.missingCount > 0) {
      final missingNames = state.requiredIngredients
          .where((ing) => !state.isIngredientAvailable(ing))
          .map((ing) => ing.ingredient?.nameAr ?? '')
          .where((name) => name.isNotEmpty)
          .take(3)
          .join('، ');

      final proceed = await showAppWarningDialog(
        context,
        title: LocaleKeys.recipeMissingCookTitle.tr(),
        message: LocaleKeys.recipeMissingCookMessage.tr(
          namedArgs: {
            'count': '${state.missingCount}',
            'items': missingNames,
          },
        ),
        confirmText: LocaleKeys.recipeMissingCookConfirm.tr(),
        cancelText: LocaleKeys.recipeMissingCookCancel.tr(),
      );

      if (proceed != true || !context.mounted) return;
    }

    final finished = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => BlocProvider(
          create: (_) => getIt<CookingModeCubit>()
            ..startCooking(
              recipe: recipe,
              servings: state.servings,
              mealType: cubit.mealType,
            ),
          child: const CookingModeView(),
        ),
      ),
    );

    if (finished == true && context.mounted) {
      cubit.loadRecipe(recipe, preserveServings: true);
    }
  }
}
