import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:tadbirrah/core/localization/locale_keys.dart';
import 'package:tadbirrah/core/theme/styles/app_colors.dart';
import 'package:tadbirrah/core/theme/styles/app_text_styles.dart';
import 'package:tadbirrah/core/theme/styles/theme_extensions.dart';
import 'package:tadbirrah/core/widgets/app_sized_box.dart';

class HomeQuickActionsRow extends StatelessWidget {
  const HomeQuickActionsRow({
    super.key,
    this.familySize = 4,
    this.votingReadyCount = 0,
    this.weeklyMealsCount = 0,
    this.onMealHistoryTap,
    this.onFamilyVotingTap,
  });

  final int familySize;
  final int votingReadyCount;
  final int weeklyMealsCount;
  final VoidCallback? onMealHistoryTap;
  final VoidCallback? onFamilyVotingTap;

  @override
  Widget build(BuildContext context) {
    final _ = context.locale;
    final isDark = context.isDarkMode;

    final votingBadge = LocaleKeys.familyMembersCount.tr(
      namedArgs: {'count': '$familySize'},
    );
    final votingSubtitle = votingReadyCount > 0
        ? LocaleKeys.homeVotingReadySubtitle.tr(
            namedArgs: {'count': '$votingReadyCount'},
          )
        : LocaleKeys.homeFamilyVotingSubtitle.tr();

    final historyBadge = weeklyMealsCount <= 0
        ? LocaleKeys.homeHistoryWeeklyEmpty.tr()
        : weeklyMealsCount == 1
            ? LocaleKeys.homeHistoryWeeklyOne.tr()
            : LocaleKeys.homeHistoryWeeklyBadge.tr(
                namedArgs: {'count': '$weeklyMealsCount'},
              );

    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: _LiveBentoActionCard(
              icon: HugeIcons.strokeRoundedUserGroup,
              iconBgColor: context.oliveBadgeBg,
              accentColor: context.oliveBadgeText,
              badgeText: votingBadge,
              badgeBgColor: context.oliveBadgeBg,
              title: LocaleKeys.homeFamilyVoting.tr(),
              subtitle: votingSubtitle,
              ctaLabel: LocaleKeys.homeVotingCardCta.tr(),
              gradientColors: isDark
                  ? const [Color(0xFF323929), AppColors.surfaceDark]
                  : const [Color(0xFFF6FAF0), AppColors.surfaceContainerLowest],
              borderColor: isDark
                  ? AppColors.tertiaryFixed.withValues(alpha: 0.22)
                  : AppColors.tertiary.withValues(alpha: 0.22),
              onTap: onFamilyVotingTap,
            ),
          ),
          const AppSizedBox(width: 12),
          Expanded(
            child: _LiveBentoActionCard(
              icon: HugeIcons.strokeRoundedCalendar03,
              iconBgColor: context.highSurface,
              accentColor: context.accentPrimary,
              badgeText: historyBadge,
              badgeBgColor: context.highSurface,
              title: LocaleKeys.mealHistoryTitle.tr(),
              subtitle: LocaleKeys.homeHistoryCardSubtitle.tr(),
              ctaLabel: LocaleKeys.homeHistoryCardCta.tr(),
              gradientColors: isDark
                  ? const [Color(0xFF46322B), AppColors.surfaceDark]
                  : const [Color(0xFFFFF5F1), AppColors.surfaceContainerLowest],
              borderColor: isDark
                  ? AppColors.inversePrimary.withValues(alpha: 0.20)
                  : AppColors.primary.withValues(alpha: 0.18),
              onTap: onMealHistoryTap,
            ),
          ),
        ],
      ),
    );
  }
}

class _LiveBentoActionCard extends StatelessWidget {
  const _LiveBentoActionCard({
    required this.icon,
    required this.iconBgColor,
    required this.accentColor,
    required this.badgeText,
    required this.badgeBgColor,
    required this.title,
    required this.subtitle,
    required this.ctaLabel,
    required this.gradientColors,
    required this.borderColor,
    this.onTap,
  });

  final List<List<dynamic>> icon;
  final Color iconBgColor;
  final Color accentColor;
  final String badgeText;
  final Color badgeBgColor;
  final String title;
  final String subtitle;
  final String ctaLabel;
  final List<Color> gradientColors;
  final Color borderColor;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(20.r);

    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: radius,
        boxShadow: [
          BoxShadow(
            color: AppColors.roastedEspresso.withValues(
              alpha: context.isDarkMode ? 0.22 : 0.06,
            ),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: radius,
        clipBehavior: Clip.antiAlias,
        child: Ink(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: AlignmentDirectional.topStart,
              end: AlignmentDirectional.bottomEnd,
              colors: gradientColors,
            ),
            borderRadius: radius,
            border: Border.all(color: borderColor, width: 1),
          ),
          child: InkWell(
            onTap: onTap,
            borderRadius: radius,
            splashColor: accentColor.withValues(alpha: 0.10),
            highlightColor: accentColor.withValues(alpha: 0.05),
            child: Padding(
              padding: EdgeInsetsDirectional.all(14.r),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Container(
                            width: 40.w,
                            height: 40.w,
                            decoration: BoxDecoration(
                              color: iconBgColor,
                              borderRadius: BorderRadius.circular(13.r),
                            ),
                            child: Center(
                              child: HugeIcon(
                                icon: icon,
                                size: 20.sp,
                                color: accentColor,
                              ),
                            ),
                          ),
                          Flexible(
                            child: Container(
                              padding: EdgeInsetsDirectional.symmetric(
                                horizontal: 9.w,
                                vertical: 4.h,
                              ),
                              decoration: BoxDecoration(
                                color: badgeBgColor,
                                borderRadius: BorderRadius.circular(100.r),
                              ),
                              child: Text(
                                badgeText,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: AppTextStyles.semiBold12.copyWith(
                                  fontSize: 11.sp,
                                  color: accentColor,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const AppSizedBox(height: 12),
                      Text(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTextStyles.semiBold16.copyWith(
                          fontSize: 15.sp,
                          color: context.textPrimary,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const AppSizedBox(height: 4),
                      Text(
                        subtitle,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: AppTextStyles.regular12.copyWith(
                          color: context.textSecondary,
                          height: 1.35,
                        ),
                      ),
                    ],
                  ),
                  Padding(
                    padding: EdgeInsetsDirectional.only(top: 12.h),
                    child: Container(
                      padding: EdgeInsetsDirectional.only(top: 8.h),
                      decoration: BoxDecoration(
                        border: Border(
                          top: BorderSide(color: borderColor, width: 1),
                        ),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Flexible(
                            child: Text(
                              ctaLabel,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppTextStyles.semiBold12.copyWith(
                                color: accentColor,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          Icon(
                            Icons.arrow_forward_rounded,
                            size: 15.sp,
                            color: accentColor,
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
