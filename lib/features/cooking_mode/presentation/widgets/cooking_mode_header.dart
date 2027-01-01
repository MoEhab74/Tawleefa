import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:tadbirrah/core/localization/locale_keys.dart';
import 'package:tadbirrah/core/theme/styles/app_colors.dart';
import 'package:tadbirrah/core/theme/styles/app_text_styles.dart';
import 'package:tadbirrah/core/theme/styles/theme_extensions.dart';
import 'package:tadbirrah/core/widgets/app_sized_box.dart';

class CookingModeHeader extends StatelessWidget {
  const CookingModeHeader({
    super.key,
    required this.recipeName,
    required this.currentStepIndex,
    required this.totalSteps,
    required this.progress,
    required this.onBackTap,
    required this.onSelectStep,
  });

  final String recipeName;
  final int currentStepIndex;
  final int totalSteps;
  final double progress;
  final VoidCallback onBackTap;
  final ValueChanged<int> onSelectStep;

  @override
  Widget build(BuildContext context) {
    final _ = context.locale;
    final currentNum = currentStepIndex + 1;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // 1. Calm Top Bar
        Row(
          children: [
            Material(
              color: context.cardBg,
              shape: CircleBorder(
                side: BorderSide(color: context.cardBorder),
              ),
              child: InkWell(
                onTap: onBackTap,
                customBorder: const CircleBorder(),
                child: SizedBox(
                  width: 42.w,
                  height: 42.w,
                  child: Icon(
                    Icons.arrow_back_ios_new_rounded,
                    size: 16.sp,
                    color: context.textPrimary,
                  ),
                ),
              ),
            ),
            const AppSizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    LocaleKeys.cookingModeTitle.tr(),
                    style: AppTextStyles.semiBold12.copyWith(
                      fontSize: 11.sp,
                      color: context.accentSecondary,
                    ),
                  ),
                  Text(
                    recipeName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTextStyles.semiBold16.copyWith(
                      color: context.textPrimary,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
            const AppSizedBox(width: 8),
            Container(
              padding: EdgeInsetsDirectional.symmetric(
                horizontal: 11.w,
                vertical: 5.h,
              ),
              decoration: BoxDecoration(
                color: context.oliveBadgeBg,
                borderRadius: BorderRadius.circular(100.r),
              ),
              child: Text(
                LocaleKeys.cookingModeStepBadge.tr(
                  namedArgs: {
                    'current': '$currentNum',
                    'total': '$totalSteps',
                  },
                ),
                style: AppTextStyles.semiBold12.copyWith(
                  fontSize: 11.sp,
                  color: context.oliveBadgeText,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
        const AppSizedBox(height: 16),

        // 2. Thin Step Progress Bar
        ClipRRect(
          borderRadius: BorderRadius.circular(100.r),
          child: Container(
            height: 6.h,
            color: context.containerSurface,
            alignment: AlignmentDirectional.centerStart,
            child: AnimatedFractionallySizedBox(
              duration: const Duration(milliseconds: 280),
              curve: Curves.easeOutCubic,
              widthFactor: progress,
              child: Container(
                decoration: BoxDecoration(
                  color: AppColors.primary,
                  borderRadius: BorderRadius.circular(100.r),
                ),
              ),
            ),
          ),
        ),
        const AppSizedBox(height: 12),

        // 3. Quick Step Selector Pills
        Row(
          children: List.generate(totalSteps, (idx) {
            final isCurrent = idx == currentStepIndex;
            final isDone = idx < currentStepIndex;

            return Expanded(
              child: Padding(
                padding: EdgeInsetsDirectional.only(
                  end: idx == totalSteps - 1 ? 0 : 6.w,
                ),
                child: InkWell(
                  onTap: () {
                    HapticFeedback.selectionClick();
                    onSelectStep(idx);
                  },
                  borderRadius: BorderRadius.circular(12.r),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
                    padding: EdgeInsets.symmetric(vertical: 7.h),
                    decoration: BoxDecoration(
                      color: isCurrent
                          ? AppColors.primary
                          : isDone
                              ? context.oliveBadgeBg
                              : context.cardBg,
                      borderRadius: BorderRadius.circular(12.r),
                      border: isCurrent || isDone
                          ? null
                          : Border.all(color: context.cardBorder),
                    ),
                    child: Center(
                      child: Text(
                        isDone ? '${idx + 1} ✓' : '${idx + 1}',
                        style: AppTextStyles.semiBold12.copyWith(
                          fontSize: 11.sp,
                          color: isCurrent
                              ? AppColors.onPrimary
                              : isDone
                                  ? context.oliveBadgeText
                                  : context.textSecondary,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            );
          }),
        ),
      ],
    );
  }
}
