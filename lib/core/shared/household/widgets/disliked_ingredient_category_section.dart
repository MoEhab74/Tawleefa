import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:tadbirrah/core/localization/locale_keys.dart';
import 'package:tadbirrah/core/shared/household/data/models/ingredient_model.dart';
import 'package:tadbirrah/core/theme/styles/app_colors.dart';
import 'package:tadbirrah/core/theme/styles/app_text_styles.dart';
import 'package:tadbirrah/core/theme/styles/theme_extensions.dart';
import 'package:tadbirrah/core/widgets/app_sized_box.dart';

class DislikedIngredientCategorySection extends StatelessWidget {
  const DislikedIngredientCategorySection({
    super.key,
    required this.categoryKey,
    required this.ingredients,
    required this.selectedIds,
    required this.onToggleIngredient,
  });

  final String categoryKey;
  final List<IngredientModel> ingredients;
  final Set<String> selectedIds;
  final ValueChanged<String> onToggleIngredient;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final errColor = isDark ? AppColors.errorContainer : AppColors.error;
    final categoryLabel = LocaleKeys.translateCategory(categoryKey);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          categoryLabel,
          style: AppTextStyles.semiBold14.copyWith(
            color: AppColors.secondary,
          ),
        ),
        const AppSizedBox(height: 8),
        Wrap(
          spacing: 8.w,
          runSpacing: 8.h,
          children: ingredients.map((ingredient) {
            final isSelected = selectedIds.contains(ingredient.id);
            return InkWell(
              onTap: () => onToggleIngredient(ingredient.id),
              borderRadius: BorderRadius.circular(100.r),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 160),
                padding: EdgeInsetsDirectional.symmetric(
                  horizontal: 13.w,
                  vertical: 8.h,
                ),
                decoration: BoxDecoration(
                  color: isSelected
                      ? (isDark
                          ? AppColors.error.withValues(alpha: 0.28)
                          : AppColors.errorContainer.withValues(alpha: 0.65))
                      : context.cardBg,
                  borderRadius: BorderRadius.circular(100.r),
                  border: Border.all(
                    color: isSelected
                        ? errColor.withValues(alpha: 0.55)
                        : context.cardBorder,
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      isSelected ? Icons.close_rounded : Icons.add_rounded,
                      size: 14.sp,
                      color: isSelected ? errColor : context.textSecondary,
                    ),
                    const AppSizedBox(width: 5),
                    Text(
                      ingredient.nameAr,
                      style: AppTextStyles.semiBold12.copyWith(
                        color: isSelected ? errColor : context.textSecondary,
                        fontWeight:
                            isSelected ? FontWeight.w700 : FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
            );
          }).toList(),
        ),
      ],
    );
  }
}
