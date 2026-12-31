import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:tadbirrah/core/localization/locale_keys.dart';
import 'package:tadbirrah/core/services/notification_scheduler_service.dart';
import 'package:tadbirrah/core/theme/styles/app_colors.dart';
import 'package:tadbirrah/core/theme/styles/app_text_styles.dart';
import 'package:tadbirrah/core/theme/styles/theme_extensions.dart';
import 'package:tadbirrah/core/widgets/app_sized_box.dart';
import 'package:tadbirrah/features/home/data/services/recommendation/recommendation_context.dart';
import 'package:tadbirrah/features/kitchen/data/models/pantry_item_model.dart';

class CookedTodayBanner extends StatelessWidget {
  const CookedTodayBanner({
    super.key,
    required this.cookedMeals,
    this.leftoverExpiringItems = const [],
    this.onOpenKitchenTap,
  });

  final List<CookedMealEntry> cookedMeals;
  final List<PantryItemModel> leftoverExpiringItems;
  final VoidCallback? onOpenKitchenTap;

  String _expiryStatusText(PantryItemModel item) {
    final days = item.daysUntilExpiry() ?? 0;
    if (days <= 0) return LocaleKeys.notificationsExpiryToday.tr();
    if (days == 1) return LocaleKeys.notificationsExpiryTomorrow.tr();
    return LocaleKeys.notificationsExpiryDaysLeft.tr(
      namedArgs: {'days': '$days'},
    );
  }

  String _mealTypeLabel(MealType mealType) {
    switch (mealType) {
      case MealType.breakfast:
        return LocaleKeys.homeMealBreakfast.tr();
      case MealType.lunch:
        return LocaleKeys.homeMealLunch.tr();
      case MealType.dinner:
        return LocaleKeys.homeMealDinner.tr();
      case MealType.side:
        return LocaleKeys.homeMealSide.tr();
    }
  }

  IconData _mealTypeIcon(MealType mealType) {
    switch (mealType) {
      case MealType.breakfast:
        return Icons.wb_sunny_outlined;
      case MealType.lunch:
        return Icons.restaurant_rounded;
      case MealType.dinner:
        return Icons.nightlight_outlined;
      case MealType.side:
        return Icons.local_dining_outlined;
    }
  }

  String _singleMealSubtitle(CookedMealEntry entry) {
    final args = {'recipe': entry.recipeName};
    switch (entry.mealType) {
      case MealType.breakfast:
        return LocaleKeys.notificationsCookedTodayBreakfastSubtitle
            .tr(namedArgs: args);
      case MealType.lunch:
        return LocaleKeys.notificationsCookedTodaySubtitle.tr(namedArgs: args);
      case MealType.dinner:
        return LocaleKeys.notificationsCookedTodayDinnerSubtitle
            .tr(namedArgs: args);
      case MealType.side:
        return LocaleKeys.notificationsCookedTodaySideSubtitle
            .tr(namedArgs: args);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (cookedMeals.isEmpty) return const SizedBox.shrink();

    final isSingle = cookedMeals.length == 1;
    final singleEntry = isSingle ? cookedMeals.first : null;
    final hasCookedLunch =
        cookedMeals.any((entry) => entry.mealType == MealType.lunch);
    final headerIcon = isSingle
        ? _mealTypeIcon(singleEntry!.mealType)
        : Icons.restaurant_rounded;
    final subtitleText = isSingle
        ? _singleMealSubtitle(singleEntry!)
        : (hasCookedLunch
            ? LocaleKeys.notificationsCookedTodayMultiLunchDone.tr()
            : LocaleKeys.notificationsCookedTodayMultiLunchPending.tr());

    return Container(
      padding: EdgeInsetsDirectional.all(16.r),
      decoration: BoxDecoration(
        color: context.cardBg,
        borderRadius: BorderRadius.circular(18.r),
        border: Border.all(
          color: (context.isDarkMode
                  ? AppColors.tertiaryFixedDim
                  : AppColors.tertiary)
              .withValues(alpha: 0.35),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 40.w,
                height: 40.w,
                decoration: BoxDecoration(
                  color: context.oliveBadgeBg,
                  borderRadius: BorderRadius.circular(12.r),
                ),
                child: Icon(
                  headerIcon,
                  size: 20.sp,
                  color: context.oliveBadgeText,
                ),
              ),
              const AppSizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text(
                          LocaleKeys.notificationsCookedTodayTitle.tr(),
                          style: AppTextStyles.semiBold14.copyWith(
                            color: context.textPrimary,
                          ),
                        ),
                        if (isSingle) ...[
                          const AppSizedBox(width: 8),
                          Container(
                            padding: EdgeInsetsDirectional.symmetric(
                              horizontal: 8.w,
                              vertical: 2.h,
                            ),
                            decoration: BoxDecoration(
                              color: context.oliveBadgeBg,
                              borderRadius: BorderRadius.circular(100.r),
                            ),
                            child: Text(
                              _mealTypeLabel(singleEntry!.mealType),
                              style: AppTextStyles.semiBold12.copyWith(
                                fontSize: 10.sp,
                                color: context.oliveBadgeText,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                    const AppSizedBox(height: 2),
                    Text(
                      subtitleText,
                      style: AppTextStyles.regular12.copyWith(
                        fontSize: 11.sp,
                        color: context.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (!isSingle) ...[
            const AppSizedBox(height: 10),
            ...cookedMeals.map(
              (entry) => Padding(
                padding: EdgeInsetsDirectional.only(bottom: 6.h),
                child: Row(
                  children: [
                    Container(
                      padding: EdgeInsetsDirectional.symmetric(
                        horizontal: 8.w,
                        vertical: 3.h,
                      ),
                      decoration: BoxDecoration(
                        color: context.oliveBadgeBg,
                        borderRadius: BorderRadius.circular(100.r),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            _mealTypeIcon(entry.mealType),
                            size: 11.sp,
                            color: context.oliveBadgeText,
                          ),
                          SizedBox(width: 4.w),
                          Text(
                            _mealTypeLabel(entry.mealType),
                            style: AppTextStyles.semiBold12.copyWith(
                              fontSize: 10.sp,
                              color: context.oliveBadgeText,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const AppSizedBox(width: 8),
                    Expanded(
                      child: Text(
                        entry.recipeName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTextStyles.semiBold12.copyWith(
                          color: context.textPrimary,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
          if (leftoverExpiringItems.isNotEmpty) ...[
            const AppSizedBox(height: 12),
            Divider(color: context.subtleDivider, height: 1),
            const AppSizedBox(height: 10),
            ...leftoverExpiringItems.map(
              (item) => Padding(
                padding: EdgeInsetsDirectional.only(bottom: 6.h),
                child: InkWell(
                  onTap: onOpenKitchenTap,
                  borderRadius: BorderRadius.circular(12.r),
                  child: Container(
                    padding: EdgeInsetsDirectional.symmetric(
                      horizontal: 10.w,
                      vertical: 8.h,
                    ),
                    decoration: BoxDecoration(
                      color: context.softSurface,
                      borderRadius: BorderRadius.circular(12.r),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          Icons.lightbulb_outline_rounded,
                          size: 15.sp,
                          color: context.accentPrimary,
                        ),
                        const AppSizedBox(width: 8),
                        Expanded(
                          child: Text(
                            LocaleKeys.notificationsLeftoverExpiringHint.tr(
                              namedArgs: {
                                'item': item.displayName,
                                'quantity': item.formattedQuantity,
                                'status': _expiryStatusText(item),
                              },
                            ),
                            style: AppTextStyles.regular12.copyWith(
                              fontSize: 11.sp,
                              color: context.textPrimary,
                            ),
                          ),
                        ),
                        Icon(
                          Icons.arrow_forward_ios_rounded,
                          size: 12.sp,
                          color: context.textSecondary,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
