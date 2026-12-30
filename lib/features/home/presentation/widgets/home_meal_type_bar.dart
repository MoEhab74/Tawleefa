import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:tadbirrah/core/localization/locale_keys.dart';
import 'package:tadbirrah/core/theme/styles/app_colors.dart';
import 'package:tadbirrah/core/theme/styles/app_text_styles.dart';
import 'package:tadbirrah/core/theme/styles/theme_extensions.dart';
import 'package:tadbirrah/features/home/data/services/recommendation/recommendation_context.dart';

class HomeMealTypeBar extends StatelessWidget {
  const HomeMealTypeBar({
    super.key,
    required this.selectedMealType,
    required this.onMealTypeSelected,
  });

  final MealType selectedMealType;
  final ValueChanged<MealType> onMealTypeSelected;

  @override
  Widget build(BuildContext context) {
    final _ = context.locale;
    final items = [
      (
        type: MealType.breakfast,
        label: LocaleKeys.homeMealBreakfast.tr(),
        icon: Icons.wb_sunny_outlined,
      ),
      (
        type: MealType.lunch,
        label: LocaleKeys.homeMealLunch.tr(),
        icon: Icons.restaurant_rounded,
      ),
      (
        type: MealType.dinner,
        label: LocaleKeys.homeMealDinner.tr(),
        icon: Icons.nightlight_outlined,
      ),
      (
        type: MealType.side,
        label: LocaleKeys.homeMealSide.tr(),
        icon: Icons.local_dining_outlined,
      ),
    ];

    return Container(
      margin: EdgeInsetsDirectional.symmetric(horizontal: 16.w),
      padding: EdgeInsetsDirectional.all(4.r),
      decoration: BoxDecoration(
        color: context.softSurface,
        borderRadius: BorderRadius.circular(16.r),
        border: Border.all(color: context.cardBorder),
      ),
      child: Row(
        children: items.map((item) {
          final isSelected = item.type == selectedMealType;
          return Expanded(
            child: Semantics(
              button: true,
              selected: isSelected,
              label: item.label,
              child: GestureDetector(
                onTap: () {
                  if (!isSelected) {
                    HapticFeedback.selectionClick();
                    onMealTypeSelected(item.type);
                  }
                },
                behavior: HitTestBehavior.opaque,
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  curve: Curves.easeOutCubic,
                  padding: EdgeInsetsDirectional.symmetric(
                    vertical: 8.h,
                    horizontal: 4.w,
                  ),
                  decoration: BoxDecoration(
                    color: isSelected ? context.cardBg : Colors.transparent,
                    borderRadius: BorderRadius.circular(12.r),
                    boxShadow: isSelected
                        ? [
                            BoxShadow(
                              color: AppColors.roastedEspresso
                                  .withValues(alpha: 0.08),
                              blurRadius: 8,
                              offset: const Offset(0, 2),
                            ),
                          ]
                        : null,
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      ExcludeSemantics(
                        child: Icon(
                          item.icon,
                          size: 14.sp,
                          color: isSelected
                              ? context.accentPrimary
                              : context.textSecondary,
                        ),
                      ),
                      SizedBox(width: 4.w),
                      Flexible(
                        child: Text(
                          item.label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTextStyles.semiBold12.copyWith(
                            fontSize: 12.sp,
                            fontWeight:
                                isSelected ? FontWeight.w700 : FontWeight.w500,
                            color: isSelected
                                ? context.textPrimary
                                : context.textSecondary,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }
}
