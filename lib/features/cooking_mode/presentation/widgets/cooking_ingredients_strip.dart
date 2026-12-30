import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:tadbirrah/core/functions/pantry_unit_converter.dart';
import 'package:tadbirrah/core/localization/locale_keys.dart';
import 'package:tadbirrah/core/theme/styles/app_text_styles.dart';
import 'package:tadbirrah/core/theme/styles/theme_extensions.dart';
import 'package:tadbirrah/core/widgets/app_sized_box.dart';
import 'package:tadbirrah/features/home/data/models/recipe_ingredient_model.dart';

class CookingIngredientsStrip extends StatelessWidget {
  final List<RecipeIngredientModel> ingredients;
  final double scaleFactor;
  final int servings;

  const CookingIngredientsStrip({
    super.key,
    required this.ingredients,
    required this.scaleFactor,
    required this.servings,
  });

  @override
  Widget build(BuildContext context) {
    if (ingredients.isEmpty) return const SizedBox.shrink();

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
          Text(
            LocaleKeys.cookingModeIngredientsTitle.tr(
              namedArgs: {'servings': '$servings'},
            ),
            style: AppTextStyles.semiBold14.copyWith(
              color: context.textPrimary,
              fontWeight: FontWeight.w700,
            ),
          ),
          const AppSizedBox(height: 10),
          Wrap(
            spacing: 8.w,
            runSpacing: 8.h,
            children: ingredients.map((ing) {
              final name = ing.ingredient?.nameAr ?? '';
              final qtyLabel = formatQuantityWithUnit(
                ing.quantity * scaleFactor,
                ing.unit,
                category: ing.ingredient?.category,
              );
              return Container(
                padding: EdgeInsetsDirectional.symmetric(
                  horizontal: 11.w,
                  vertical: 6.h,
                ),
                decoration: BoxDecoration(
                  color: context.softSurface,
                  borderRadius: BorderRadius.circular(100.r),
                  border: Border.all(color: context.cardBorder),
                ),
                child: Text(
                  '$qtyLabel $name',
                  style: AppTextStyles.semiBold12.copyWith(
                    color: context.textSecondary,
                  ),
                ),
              );
            }).toList(),
          ),
        ],
      ),
    );
  }
}
