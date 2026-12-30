import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:tadbirrah/core/localization/locale_keys.dart';
import 'package:tadbirrah/core/theme/styles/app_colors.dart';
import 'package:tadbirrah/core/theme/styles/app_text_styles.dart';
import 'package:tadbirrah/core/theme/styles/theme_extensions.dart';
import 'package:tadbirrah/core/widgets/app_buttom.dart';
import 'package:tadbirrah/core/widgets/app_sized_box.dart';
import 'package:tadbirrah/core/widgets/glass_badge.dart';
import 'package:tadbirrah/features/home/data/services/recommendation/score_breakdown.dart';
import 'package:tadbirrah/features/recipe_details/presentation/widgets/recipe_open_container.dart';

class RecipeSuggestionCard extends StatelessWidget {
  const RecipeSuggestionCard({
    super.key,
    required this.title,
    required this.matchPercent,
    required this.totalMinutes,
    required this.availableCount,
    required this.totalIngredientsCount,
    required this.missingCostEgp,
    this.imageUrl,
    this.heroTag,
    this.rescuedIngredientNames = const [],
    this.reasons = const [],
    this.isFavorite = false,
    this.onFavoriteTap,
    this.onSkipTap,
    this.onViewRecipeTap,
  });

  final String title;
  final int matchPercent;
  final int totalMinutes;
  final int availableCount;
  final int totalIngredientsCount;
  final int missingCostEgp;
  final String? imageUrl;
  final String? heroTag;
  final List<String> rescuedIngredientNames;
  final List<RecommendationReason> reasons;
  final bool isFavorite;
  final VoidCallback? onFavoriteTap;
  final VoidCallback? onSkipTap;
  final VoidCallback? onViewRecipeTap;

  @override
  Widget build(BuildContext context) {
    final _ = context.locale;
    final isReadyFromPantry = missingCostEgp <= 0;
    final effectiveReasons = _resolveReasons();

    return GestureDetector(
      onTap: onViewRecipeTap,
      child: Container(
        decoration: BoxDecoration(
          color: context.cardBg,
          borderRadius: BorderRadius.circular(22.r),
          border: Border.all(
            color: context.cardBorder,
          ),
        ),
        clipBehavior: Clip.hardEdge,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final isBounded = constraints.hasBoundedHeight;
            final imageSection = Stack(
              fit: StackFit.expand,
              children: [
                _buildRecipeImage(),

                // Top Overlay Row: Match % (Start) + Time & Favorite (End)
                // Single Row guarantees exact vertical alignment across all badges & buttons.
                PositionedDirectional(
                  top: 6.h,
                  start: 10.w,
                  end: 6.w,
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      GlassBadge(
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              width: 7.w,
                              height: 7.w,
                              decoration: const BoxDecoration(
                                color: AppColors.tertiaryFixed,
                                shape: BoxShape.circle,
                              ),
                            ),
                            const AppSizedBox(width: 6),
                            Text(
                              LocaleKeys.homeMatchFromKitchen.tr(
                                namedArgs: {'percent': '$matchPercent'},
                              ),
                              style: AppTextStyles.semiBold12.copyWith(
                                color: AppColors.onPrimary,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const Spacer(),
                      GlassBadge(
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            HugeIcon(
                              icon: HugeIcons.strokeRoundedStopWatch,
                              size: 13.sp,
                              color: AppColors.onPrimary,
                            ),
                            const AppSizedBox(width: 4),
                            Text(
                              LocaleKeys.homeMinutesShort.tr(
                                namedArgs: {'minutes': '$totalMinutes'},
                              ),
                              style: AppTextStyles.semiBold12.copyWith(
                                color: AppColors.onPrimary,
                              ),
                            ),
                          ],
                        ),
                      ),
                      SizedBox(width: 2.w),
                      GlassCircleButton(
                        size: 34.w,
                        semanticsLabel: LocaleKeys.navFavorites.tr(),
                        onTap: onFavoriteTap,
                        child: isFavorite
                            ? Icon(
                                Icons.favorite_rounded,
                                size: 18.sp,
                                color: AppColors.favoriteHeart,
                              )
                            : HugeIcon(
                                icon: HugeIcons.strokeRoundedFavourite,
                                size: 17.sp,
                                color: AppColors.onPrimary,
                              ),
                      ),
                    ],
                  ),
                ),

                // Lightweight "Not Today" Skip button (Bottom End)
                if (onSkipTap != null)
                  PositionedDirectional(
                    bottom: 6.h,
                    end: 6.w,
                    child: Tooltip(
                      message: LocaleKeys.homeSkipTooltip.tr(),
                      child: GlassCircleButton(
                        size: 32.w,
                        semanticsLabel: LocaleKeys.homeSkipTooltip.tr(),
                        onTap: onSkipTap,
                        child: Icon(
                          Icons.close_rounded,
                          size: 16.sp,
                          color: AppColors.onPrimary,
                        ),
                      ),
                    ),
                  ),
              ],
            );

            return Column(
              mainAxisSize: isBounded ? MainAxisSize.max : MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Recipe Image + Overlay Badges
                if (isBounded)
                  Expanded(child: imageSection)
                else
                  SizedBox(height: 150.h, child: imageSection),

                // Details & Primary CTA
                Padding(
                  padding: EdgeInsetsDirectional.all(14.r),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTextStyles.semiBold16.copyWith(
                          color: context.textPrimary,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const AppSizedBox(height: 6),
                      Row(
                        children: [
                          Text(
                            LocaleKeys.homeAvailableIngredientsRatio.tr(
                              namedArgs: {
                                'available': '$availableCount',
                                'total': '$totalIngredientsCount',
                              },
                            ),
                            style: AppTextStyles.regular12.copyWith(
                              color: context.textSecondary,
                            ),
                          ),
                          Text(
                            '  •  ',
                            style: AppTextStyles.regular12.copyWith(
                              color: AppColors.outline,
                            ),
                          ),
                          Flexible(
                            child: Text(
                              isReadyFromPantry
                                  ? LocaleKeys.homeReadyFromPantry.tr()
                                  : LocaleKeys.homeMissingCostApprox.tr(
                                      namedArgs: {'cost': '$missingCostEgp'},
                                    ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppTextStyles.semiBold12.copyWith(
                                color: isReadyFromPantry
                                    ? (context.isDarkMode
                                        ? AppColors.tertiaryFixedDim
                                        : AppColors.tertiary)
                                    : context.accentPrimary,
                              ),
                            ),
                          ),
                        ],
                      ),
                      if (effectiveReasons.isNotEmpty) ...[
                        const AppSizedBox(height: 8),
                        SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: Row(
                            children: [
                              for (int i = 0;
                                  i < effectiveReasons.length;
                                  i++) ...[
                                if (i > 0) SizedBox(width: 6.w),
                                _ReasonPill(reason: effectiveReasons[i]),
                              ],
                            ],
                          ),
                        ),
                      ],
                      const AppSizedBox(height: 12),
                      AppButton(
                        text: LocaleKeys.homeViewRecipeCta.tr(),
                        height: 52.h,
                        icon: HugeIcons.strokeRoundedChefHat,
                        onPressed: onViewRecipeTap,
                      ),
                    ],
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  List<RecommendationReason> _resolveReasons() {
    if (reasons.isNotEmpty) return reasons.take(2).toList();
    if (rescuedIngredientNames.isNotEmpty) {
      return [
        RecommendationReason(
          type: RecommendationReasonType.rescuesExpiring,
          itemNames: rescuedIngredientNames.take(2).toList(),
        ),
      ];
    }
    return const [];
  }

  Widget _buildRecipeImage() {
    return RecipeHeroImage(
      imageUrl: imageUrl,
      heroTag: heroTag,
      borderRadius: BorderRadius.vertical(top: Radius.circular(22.r)),
    );
  }
}

class _ReasonPill extends StatelessWidget {
  const _ReasonPill({required this.reason});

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
