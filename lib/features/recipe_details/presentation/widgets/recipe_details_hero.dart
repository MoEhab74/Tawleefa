import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:tadbirrah/core/localization/locale_keys.dart';
import 'package:tadbirrah/core/theme/styles/app_colors.dart';
import 'package:tadbirrah/core/theme/styles/app_text_styles.dart';
import 'package:tadbirrah/core/widgets/app_sized_box.dart';
import 'package:tadbirrah/core/widgets/glass_badge.dart';
import 'package:tadbirrah/features/recipe_details/presentation/widgets/recipe_open_container.dart';

class RecipeDetailsHero extends StatelessWidget {
  final String? imageUrl;
  final String? heroTag;
  final int matchPercent;
  final int totalMinutes;
  final String category;
  final bool isFavorite;
  final VoidCallback onBackTap;
  final VoidCallback onFavoriteTap;

  const RecipeDetailsHero({
    super.key,
    required this.imageUrl,
    this.heroTag,
    required this.matchPercent,
    required this.totalMinutes,
    required this.category,
    required this.isFavorite,
    required this.onBackTap,
    required this.onFavoriteTap,
  });

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(24.r);
    final routeAnimation = ModalRoute.of(context)?.animation;

    final overlayLayer = Stack(
      fit: StackFit.expand,
      children: [
        // Subtle dark scrim at top & bottom for readability
        DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                AppColors.roastedEspresso.withValues(alpha: 0.28),
                Colors.transparent,
                AppColors.roastedEspresso.withValues(alpha: 0.48),
              ],
              stops: const [0.0, 0.45, 1.0],
            ),
          ),
        ),

        // Floating Top Buttons (Back + Favorite)
        Positioned(
          top: 14.h,
          left: 14.w,
          right: 14.w,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              GlassCircleButton(
                size: 38.w,
                semanticsLabel:
                    MaterialLocalizations.of(context).backButtonTooltip,
                onTap: onBackTap,
                child: Icon(
                  Icons.arrow_back_ios_new_rounded,
                  size: 16.sp,
                  color: AppColors.onPrimary,
                ),
              ),
              GlassCircleButton(
                size: 38.w,
                semanticsLabel: LocaleKeys.navFavorites.tr(),
                onTap: onFavoriteTap,
                child: Icon(
                  isFavorite
                      ? Icons.favorite_rounded
                      : Icons.favorite_border_rounded,
                  size: 19.sp,
                  color: isFavorite
                      ? AppColors.favoriteHeart
                      : AppColors.onPrimary,
                ),
              ),
            ],
          ),
        ),

        // Floating Bottom Badges (Match % + Time & Category)
        Positioned(
          bottom: 12.h,
          left: 14.w,
          right: 14.w,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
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
                      LocaleKeys.recipeMatchBadge.tr(
                        namedArgs: {'percent': '$matchPercent'},
                      ),
                      style: AppTextStyles.semiBold12.copyWith(
                        color: AppColors.onPrimary,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
              GlassBadge(
                child: Text(
                  LocaleKeys.recipeTimeCategory.tr(
                    namedArgs: {
                      'minutes': '$totalMinutes',
                      'category': LocaleKeys.translateCategory(category),
                    },
                  ),
                  style: AppTextStyles.semiBold12.copyWith(
                    color: AppColors.onPrimary,
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );

    return ClipRRect(
      borderRadius: radius,
      child: SizedBox(
        height: 215.h,
        width: double.infinity,
        child: Stack(
          fit: StackFit.expand,
          children: [
            // Background image wrapped in photo-only Hero for smooth flight
            RecipeHeroImage(
              imageUrl: imageUrl,
              heroTag: heroTag,
              borderRadius: radius,
            ),

            // Overlay scrim & controls fade in after Hero lands and fade out
            // early on pop so they never collide with the shrinking photo.
            if (routeAnimation != null)
              FadeTransition(
                opacity: CurvedAnimation(
                  parent: routeAnimation,
                  curve: const Interval(0.32, 1.0, curve: Curves.easeOut),
                  reverseCurve:
                      const Interval(0.45, 1.0, curve: Curves.easeIn),
                ),
                child: overlayLayer,
              )
            else
              overlayLayer,
          ],
        ),
      ),
    );
  }
}
