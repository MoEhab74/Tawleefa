import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:tadbirrah/core/functions/animated_snack_bar.dart';
import 'package:tadbirrah/core/functions/app_warning_dialog.dart';
import 'package:tadbirrah/core/localization/locale_keys.dart';
import 'package:tadbirrah/core/theme/styles/theme_extensions.dart';
import 'package:tadbirrah/core/widgets/app_sized_box.dart';
import 'package:tadbirrah/features/cooking_mode/presentation/manager/cubit/cooking_mode_cubit.dart';
import 'package:tadbirrah/features/cooking_mode/presentation/widgets/cooking_ingredients_strip.dart';
import 'package:tadbirrah/features/cooking_mode/presentation/widgets/cooking_mode_bottom_bar.dart';
import 'package:tadbirrah/features/cooking_mode/presentation/widgets/cooking_mode_header.dart';
import 'package:tadbirrah/features/cooking_mode/presentation/widgets/cooking_mode_last_note_banner.dart';
import 'package:tadbirrah/features/cooking_mode/presentation/widgets/cooking_step_card.dart';
import 'package:tadbirrah/features/cooking_mode/presentation/widgets/cooking_timer_card.dart';
import 'package:tadbirrah/features/recipe_details/presentation/widgets/post_cooking_quick_note_sheet.dart';

class CookingModeView extends StatelessWidget {
  const CookingModeView({super.key});

  Future<void> _handleCompletionFlow(
    BuildContext context,
    CookingModeCubit cubit,
    String recipeName,
  ) async {
    final hasPantryItems = await cubit.hasPantryIngredientsForRecipe();
    if (hasPantryItems && context.mounted) {
      final shouldDeduct = await showAppWarningDialog(
        context,
        title: LocaleKeys.recipeDeductPantryTitle.tr(),
        message: LocaleKeys.recipeDeductPantryMessage.tr(
          namedArgs: {'name': recipeName},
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
    if (context.mounted) {
      final quickNote = await PostCookingQuickNoteSheet.show(context);
      if (quickNote != null && quickNote.isNotEmpty && context.mounted) {
        final saved = await cubit.saveQuickNote(quickNote);
        if (saved && context.mounted) {
          AppSnackBar.showSuccess(
            context,
            message: LocaleKeys.recipeQuickNoteSavedSuccess.tr(),
          );
        }
      }
    }
    if (context.mounted) {
      Navigator.of(context).maybePop(true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final _ = context.locale;
    final cubit = context.read<CookingModeCubit>();

    return BlocConsumer<CookingModeCubit, CookingModeState>(
      listenWhen: (prev, curr) =>
          (curr.errorMessage != null &&
              prev.errorMessage != curr.errorMessage) ||
          (curr.feedbackMessage != null &&
              prev.feedbackMessage != curr.feedbackMessage),
      listener: (context, state) async {
        if (state.errorMessage != null) {
          AppSnackBar.showError(context, message: state.errorMessage!);
        } else if (state.feedbackMessage != null) {
          AppSnackBar.showSuccess(context, message: state.feedbackMessage!);
          if (state.isCompleted) {
            await _handleCompletionFlow(
              context,
              cubit,
              state.recipe?.nameAr ?? '',
            );
          }
        }
      },
      builder: (context, state) {
        final recipe = state.recipe;
        if (recipe == null) {
          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          );
        }

        final currentNum = state.currentStepIndex + 1;
        final hasActiveProgress = !state.isCompleted &&
            (state.isTimerRunning || state.currentStepIndex > 0);

        Future<void> handleExitAttempt() async {
          if (!hasActiveProgress) {
            Navigator.of(context).pop();
            return;
          }
          final leave = await showAppWarningDialog(
            context,
            title: LocaleKeys.cookingModeExitTitle.tr(),
            message: LocaleKeys.cookingModeExitMessage.tr(),
            confirmText: LocaleKeys.cookingModeExitConfirm.tr(),
            cancelText: LocaleKeys.cookingModeExitStay.tr(),
          );
          if (leave == true && context.mounted) {
            Navigator.of(context).pop();
          }
        }

        return PopScope(
          canPop: !hasActiveProgress,
          onPopInvokedWithResult: (didPop, _) {
            if (didPop) return;
            handleExitAttempt();
          },
          child: Scaffold(
            backgroundColor: context.scaffoldBg,
            body: SafeArea(
              bottom: false,
              child: SingleChildScrollView(
                padding: EdgeInsetsDirectional.fromSTEB(16.w, 12.h, 16.w, 28.h),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    CookingModeHeader(
                      recipeName: recipe.nameAr,
                      currentStepIndex: state.currentStepIndex,
                      totalSteps: state.totalSteps,
                      progress: state.progress,
                      onBackTap: handleExitAttempt,
                      onSelectStep: cubit.goToStep,
                    ),
                    const AppSizedBox(height: 16),
                    if (state.latestNote != null &&
                        state.latestNote!.trim().isNotEmpty) ...[
                      CookingModeLastNoteBanner(note: state.latestNote!),
                      const AppSizedBox(height: 14),
                    ],
                    CookingStepCard(
                      stepNumber: currentNum,
                      stepMinutes: state.stepMinutes,
                      stepText: state.currentStepText,
                    ),
                    const AppSizedBox(height: 14),
                    CookingTimerCard(
                      formattedTime: state.formattedTimer,
                      isRunning: state.isTimerRunning,
                      onToggleTap: () => cubit.toggleTimer(
                        timerFinishedMessage:
                            LocaleKeys.cookingModeTimerDone.tr(),
                      ),
                      onResetTap: cubit.resetTimer,
                    ),
                    const AppSizedBox(height: 14),
                    CookingIngredientsStrip(
                      ingredients: recipe.ingredients,
                      scaleFactor: state.scaleFactor,
                      servings: state.servings,
                    ),
                  ],
                ),
              ),
            ),
            bottomNavigationBar: CookingModeBottomBar(
              isFirstStep: state.isFirstStep,
              isLastStep: state.isLastStep,
              isCompleting: state.isCompleting,
              onPreviousTap: cubit.previousStep,
              onPrimaryTap: state.isLastStep
                  ? () => cubit.finishCooking(
                        successMessage: LocaleKeys.cookingModeFinishSuccess.tr(
                          namedArgs: {'name': recipe.nameAr},
                        ),
                      )
                  : cubit.nextStep,
            ),
          ),
        );
      },
    );
  }
}
