import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:tadbirrah/core/localization/locale_keys.dart';
import 'package:tadbirrah/core/theme/styles/app_colors.dart';
import 'package:tadbirrah/core/theme/styles/app_text_styles.dart';
import 'package:tadbirrah/core/theme/styles/theme_extensions.dart';
import 'package:tadbirrah/features/home/data/services/recommendation/score_breakdown.dart';

class RecommendationReasonPill extends StatelessWidget {
  const RecommendationReasonPill({super.key, required this.reason});

  final RecommendationReason reason;

  @override
  Widget build(BuildContext context) {
    final (label, icon, bgColor, fgColor) = _styleFor(context, reason);

    return Container(
      padding: EdgeInsetsDirectional.symmetric(
        horizontal: 9.w,
        vertical: 4.h,
      ),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(100.r),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            icon,
            size: 13.sp,
            color: fgColor,
          ),
          SizedBox(width: 4.w),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppTextStyles.semiBold12.copyWith(
              fontSize: 11.sp,
              color: fgColor,
            ),
          ),
        ],
      ),
    );
  }

  (String, IconData, Color, Color) _styleFor(
    BuildContext context,
    RecommendationReason reason,
  ) {
    final isDark = context.isDarkMode;
    switch (reason.type) {
      case RecommendationReasonType.rescuesExpiring:
        return (
          LocaleKeys.homeRescueBadge.tr(
            namedArgs: {'items': reason.itemNames.take(2).join('، ')},
          ),
          Icons.eco_rounded,
          context.oliveBadgeBg,
          context.oliveBadgeText,
        );

      case RecommendationReasonType.slightlyOverBudget:
        return (
          LocaleKeys.homeReasonSlightlyOverBudget.tr(
            namedArgs: {'amount': '${reason.numericValue ?? 0}'},
          ),
          Icons.info_outline_rounded,
          isDark
              ? AppColors.secondary.withValues(alpha: 0.32)
              : AppColors.secondaryFixed.withValues(alpha: 0.85),
          isDark
              ? AppColors.secondaryFixedDim
              : AppColors.onSecondaryFixedVariant,
        );

      case RecommendationReasonType.readyFromPantry:
        return (
          LocaleKeys.homeReasonReadyFromPantry.tr(),
          Icons.check_circle_outline_rounded,
          context.oliveBadgeBg,
          context.oliveBadgeText,
        );

      case RecommendationReasonType.familyFavorite:
        return (
          LocaleKeys.homeReasonFamilyFavorite.tr(),
          Icons.favorite_rounded,
          isDark
              ? AppColors.primary.withValues(alpha: 0.30)
              : AppColors.primaryFixed.withValues(alpha: 0.72),
          isDark ? AppColors.primaryFixedDim : AppColors.primary,
        );

      case RecommendationReasonType.quickMeal:
        return (
          LocaleKeys.homeReasonQuickMeal.tr(
            namedArgs: {'minutes': '${reason.numericValue ?? 30}'},
          ),
          Icons.bolt_rounded,
          context.softSurface,
          context.accentPrimary,
        );

      case RecommendationReasonType.tasteMatch:
        return (
          LocaleKeys.homeReasonTasteMatch.tr(),
          Icons.auto_awesome_rounded,
          context.softSurface,
          context.accentPrimary,
        );

      case RecommendationReasonType.budgetFriendly:
        return (
          LocaleKeys.homeReasonBudgetFriendly.tr(),
          Icons.savings_outlined,
          context.oliveBadgeBg,
          context.oliveBadgeText,
        );

      case RecommendationReasonType.newToTry:
        return (
          LocaleKeys.homeReasonNewToTry.tr(),
          Icons.explore_outlined,
          context.containerSurface,
          context.textPrimary,
        );
    }
  }
}
