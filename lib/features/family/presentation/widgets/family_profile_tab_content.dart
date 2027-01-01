import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:tadbirrah/core/functions/app_warning_dialog.dart';
import 'package:tadbirrah/core/functions/screen_transition_overlay.dart';
import 'package:tadbirrah/core/localization/locale_keys.dart';
import 'package:tadbirrah/core/shared/household/cubit/household_cubit.dart';
import 'package:tadbirrah/core/shared/household/data/models/household_model.dart';
import 'package:tadbirrah/core/theme/styles/app_colors.dart';
import 'package:tadbirrah/core/theme/theme_cubit.dart';
import 'package:tadbirrah/features/family/presentation/manager/cubit/family_cubit.dart';
import 'package:tadbirrah/features/family/presentation/widgets/edit_disliked_ingredients_bottom_sheet.dart';
import 'package:tadbirrah/features/family/presentation/widgets/family_profile_section.dart';

class FamilyProfileTabContent extends StatelessWidget {
  const FamilyProfileTabContent({
    super.key,
    required this.household,
    required this.familyState,
    required this.allCategories,
  });

  final HouseholdModel household;
  final FamilyState familyState;
  final List<String> allCategories;

  Future<void> _pickReminderTime(
    BuildContext context,
    FamilyCubit familyCubit,
    HouseholdCubit householdCubit,
  ) async {
    final parts = household.reminderTime.split(':');
    final initial = TimeOfDay(
      hour: (parts.isNotEmpty ? int.tryParse(parts[0]) : null) ?? 11,
      minute: (parts.length > 1 ? int.tryParse(parts[1]) : null) ?? 0,
    );
    final picked = await showTimePicker(
      context: context,
      initialTime: initial,
    );
    if (picked != null && context.mounted) {
      familyCubit.updateReminderTime(picked, householdCubit);
    }
  }

  void _changeLanguage(BuildContext context, bool isArabic) {
    final currentIsArabic = context.locale.languageCode == 'ar';
    if (isArabic == currentIsArabic) return;
    final isDark = context.read<ThemeCubit>().state == ThemeMode.dark;
    runScreenSweepTransition(
      context,
      sweepColor: isDark ? AppColors.backgroundDark : AppColors.surface,
      icon: Icons.translate_rounded,
      iconColor: isDark ? AppColors.inversePrimary : AppColors.primary,
      onApplyChange: () => context.setLocale(Locale(isArabic ? 'ar' : 'en')),
    );
  }

  void _changeTheme(BuildContext context, bool isLight) {
    final currentIsLight = context.read<ThemeCubit>().state != ThemeMode.dark;
    if (isLight == currentIsLight) return;
    runScreenSweepTransition(
      context,
      sweepColor: isLight ? AppColors.surface : AppColors.backgroundDark,
      icon: isLight ? Icons.wb_sunny_rounded : Icons.nightlight_round,
      iconColor: isLight ? AppColors.primary : AppColors.inversePrimary,
      onApplyChange: () => context.read<ThemeCubit>().setTheme(isLight),
    );
  }

  @override
  Widget build(BuildContext context) {
    final familyCubit = context.read<FamilyCubit>();
    final householdCubit = context.read<HouseholdCubit>();

    return FamilyProfileSection(
      householdName: household.name,
      familySize: household.familySize,
      memberNames: household.memberNames,
      dailyBudget: household.dailyBudget.round(),
      allCategories: allCategories,
      selectedCategories: household.preferredCategories.toSet(),
      dislikedSummary: familyState.dislikedSummaryFor(
        household.dislikedIngredientIds,
      ),
      notificationsEnabled: household.notificationsEnabled,
      reminderTime: household.reminderTime,
      isArabic: context.locale.languageCode == 'ar',
      isLightTheme: context.watch<ThemeCubit>().state != ThemeMode.dark,
      onHouseholdNameChanged: (value) =>
          familyCubit.updateHouseholdName(value, householdCubit),
      onFamilySizeChanged: (value) =>
          familyCubit.updateFamilySize(value, householdCubit),
      onMemberNamesChanged: (names) =>
          familyCubit.updateMemberNames(names, householdCubit),
      onBudgetChanged: (value) =>
          familyCubit.updateDailyBudget(value, householdCubit),
      onToggleCategory: (category) =>
          familyCubit.togglePreferredCategory(category, householdCubit),
      onEditDislikedTap: () => EditDislikedIngredientsBottomSheet.show(
        context,
        allIngredients: familyState.allIngredients,
        initialSelectedIds: household.dislikedIngredientIds,
        onSave: (ids) =>
            familyCubit.updateDislikedIngredients(ids, householdCubit),
      ),
      onNotificationsChanged: (enabled) =>
          familyCubit.toggleNotifications(enabled, householdCubit),
      onReminderTimeTap: () =>
          _pickReminderTime(context, familyCubit, householdCubit),
      onLanguageChanged: (isArabic) => _changeLanguage(context, isArabic),
      onThemeChanged: (isLight) => _changeTheme(context, isLight),
      onLogoutTap: () => showAppWarningDialog(
        context,
        title: LocaleKeys.familyLogout.tr(),
        message: LocaleKeys.familyLogoutConfirmMessage.tr(),
        confirmText: LocaleKeys.familyLogout.tr(),
        cancelText: LocaleKeys.familyCancel.tr(),
        isDestructive: true,
        onConfirm: familyCubit.logout,
      ),
      onDeleteAccountTap: () => showAppWarningDialog(
        context,
        title: LocaleKeys.familyDeleteAccountConfirmTitle.tr(),
        message: LocaleKeys.familyDeleteAccountConfirmMessage.tr(),
        confirmText: LocaleKeys.familyDeleteAccountConfirmCta.tr(),
        cancelText: LocaleKeys.familyCancel.tr(),
        isDestructive: true,
        onConfirm: familyCubit.deleteAccount,
      ),
    );
  }
}
