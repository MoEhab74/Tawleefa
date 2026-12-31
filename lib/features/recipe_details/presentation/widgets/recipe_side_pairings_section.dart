import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:tadbirrah/core/localization/locale_keys.dart';
import 'package:tadbirrah/core/theme/styles/app_text_styles.dart';
import 'package:tadbirrah/core/theme/styles/theme_extensions.dart';
import 'package:tadbirrah/core/widgets/app_sized_box.dart';
import 'package:tadbirrah/features/home/data/models/recommended_recipe_model.dart';
import 'package:tadbirrah/features/home/data/services/recommendation/recommendation_context.dart';
import 'package:tadbirrah/features/recipe_details/presentation/widgets/recipe_open_container.dart';

class RecipeSidePairingsSection extends StatelessWidget {
  const RecipeSidePairingsSection({
    super.key,
    required this.sides,
  });

  final List<RecommendedRecipeModel> sides;

  @override
  Widget build(BuildContext context) {
    if (sides.isEmpty) return const SizedBox.shrink();

    return Container(
      padding: EdgeInsetsDirectional.all(16.w),
      decoration: BoxDecoration(
        color: context.cardBg,
        borderRadius: BorderRadius.circular(20.r),
        border: Border.all(color: context.cardBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(
                Icons.local_dining_rounded,
                size: 18.sp,
                color: context.accentPrimary,
              ),
              SizedBox(width: 6.w),
              Expanded(
                child: Text(
                  LocaleKeys.recipeSidesTitle.tr(),
                  style: AppTextStyles.semiBold16.copyWith(
                    color: context.textPrimary,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const AppSizedBox(height: 3),
          Text(
            LocaleKeys.recipeSidesSubtitle.tr(),
            style: AppTextStyles.regular12.copyWith(
              color: context.textSecondary,
            ),
          ),
          const AppSizedBox(height: 12),
          SizedBox(
            height: 162.h,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: sides.length,
              separatorBuilder: (_, __) => SizedBox(width: 10.w),
              itemBuilder: (context, index) {
                final side = sides[index];
                final recipe = side.recipe;
                final isReady = side.missingCostEgp == 0;

                final sideHeroTag = 'side_recipe_${recipe.id}';

                return SizedBox(
                  width: 152.w,
                  child: RecipeOpenContainer(
                    recipe: recipe,
                    mealType: MealType.side,
                    showSidePairings: false,
                    heroTag: sideHeroTag,
                    closedBuilder: (openContainer) => InkWell(
                      onTap: openContainer,
                      borderRadius: BorderRadius.circular(16.r),
                      child: Container(
                        decoration: BoxDecoration(
                          color: context.softSurface,
                          borderRadius: BorderRadius.circular(16.r),
                          border: Border.all(color: context.cardBorder),
                        ),
                        clipBehavior: Clip.antiAlias,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            SizedBox(
                              height: 82.h,
                              child: RecipeHeroImage(
                                imageUrl: recipe.imageUrl,
                                heroTag: sideHeroTag,
                                borderRadius: BorderRadius.vertical(
                                  top: Radius.circular(16.r),
                                ),
                              ),
                            ),
                            Expanded(
                              child: Padding(
                                padding: EdgeInsetsDirectional.fromSTEB(
                                  9.w,
                                  7.h,
                                  9.w,
                                  7.h,
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceBetween,
                                  children: [
                                    Text(
                                      recipe.nameAr,
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: AppTextStyles.semiBold12.copyWith(
                                        color: context.textPrimary,
                                        height: 1.25,
                                      ),
                                    ),
                                    Row(
                                      mainAxisAlignment:
                                          MainAxisAlignment.spaceBetween,
                                      children: [
                                        Container(
                                          padding:
                                              EdgeInsetsDirectional.symmetric(
                                            horizontal: 7.w,
                                            vertical: 2.h,
                                          ),
                                          decoration: BoxDecoration(
                                            color: isReady
                                                ? context.oliveBadgeBg
                                                : context.containerSurface,
                                            borderRadius:
                                                BorderRadius.circular(100.r),
                                          ),
                                          child: Text(
                                            isReady
                                                ? LocaleKeys
                                                    .recipeSideReadyShort
                                                    .tr()
                                                : LocaleKeys.recipeEgpAmount.tr(
                                                    namedArgs: {
                                                      'amount':
                                                          '${side.missingCostEgp}',
                                                    },
                                                  ),
                                            style: AppTextStyles.semiBold12
                                                .copyWith(
                                              fontSize: 10.sp,
                                              color: isReady
                                                  ? context.oliveBadgeText
                                                  : context.accentPrimary,
                                            ),
                                          ),
                                        ),
                                        Text(
                                          LocaleKeys.homeMinutesShort.tr(
                                            namedArgs: {
                                              'minutes':
                                                  '${recipe.totalTimeMin}',
                                            },
                                          ),
                                          style: AppTextStyles.regular12
                                              .copyWith(
                                            fontSize: 10.sp,
                                            color: context.textSecondary,
                                          ),
                                        ),
                                      ],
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
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
