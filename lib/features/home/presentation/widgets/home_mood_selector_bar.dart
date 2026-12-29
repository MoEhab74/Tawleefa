import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:tadbirrah/core/localization/locale_keys.dart';
import 'package:tadbirrah/core/theme/styles/app_colors.dart';
import 'package:tadbirrah/core/theme/styles/app_text_styles.dart';
import 'package:tadbirrah/core/theme/styles/theme_extensions.dart';
import 'package:tadbirrah/features/home/data/services/recommendation/recommendation_context.dart';

class HomeMoodSelectorBar extends StatelessWidget {
  const HomeMoodSelectorBar({
    super.key,
    required this.selectedMood,
    required this.onMoodSelected,
  });

  final RecommendationMood selectedMood;
  final ValueChanged<RecommendationMood> onMoodSelected;

  @override
  Widget build(BuildContext context) {
    final _ = context.locale;
    final items = [
      (
        mood: RecommendationMood.balanced,
        label: LocaleKeys.homeMoodBalanced.tr(),
        icon: Icons.auto_awesome_rounded,
      ),
      (
        mood: RecommendationMood.quick,
        label: LocaleKeys.homeMoodQuick.tr(),
        icon: Icons.bolt_rounded,
      ),
      (
        mood: RecommendationMood.superEconomical,
        label: LocaleKeys.homeMoodEconomical.tr(),
        icon: Icons.savings_outlined,
      ),
      (
        mood: RecommendationMood.pantryRescue,
        label: LocaleKeys.homeMoodPantryRescue.tr(),
        icon: Icons.eco_rounded,
      ),
    ];

    return SizedBox(
      height: 42.h,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: EdgeInsetsDirectional.symmetric(horizontal: 16.w),
        itemCount: items.length,
        separatorBuilder: (_, __) => SizedBox(width: 8.w),
        itemBuilder: (context, index) {
          final item = items[index];
          final isSelected = item.mood == selectedMood;

          return Semantics(
            button: true,
            selected: isSelected,
            label: item.label,
            child: Material(
              color: isSelected ? AppColors.primary : context.cardBg,
              shape: StadiumBorder(
                side: BorderSide(
                  color: isSelected ? AppColors.primary : context.cardBorder,
                ),
              ),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: () {
                  if (!isSelected) {
                    HapticFeedback.selectionClick();
                  }
                  onMoodSelected(item.mood);
                },
                child: Padding(
                  padding: EdgeInsetsDirectional.symmetric(
                    horizontal: 14.w,
                    vertical: 9.h,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      ExcludeSemantics(
                        child: Icon(
                          item.icon,
                          size: 16.sp,
                          color: isSelected
                              ? AppColors.onPrimary
                              : context.accentPrimary,
                        ),
                      ),
                      SizedBox(width: 6.w),
                      Text(
                        item.label,
                        style: AppTextStyles.semiBold12.copyWith(
                          color: isSelected
                              ? AppColors.onPrimary
                              : context.textPrimary,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}
