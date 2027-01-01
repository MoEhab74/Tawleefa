import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:tadbirrah/core/localization/locale_keys.dart';
import 'package:tadbirrah/core/shared/household/utils/household_preferences_helper.dart';
import 'package:tadbirrah/core/theme/styles/app_colors.dart';
import 'package:tadbirrah/core/theme/styles/app_text_styles.dart';
import 'package:tadbirrah/core/theme/styles/theme_extensions.dart';
import 'package:tadbirrah/core/widgets/app_sized_box.dart';

class DislikedQuickExcludeGroups extends StatelessWidget {
  const DislikedQuickExcludeGroups({
    super.key,
    required this.groups,
    required this.selectedIds,
    required this.onToggleGroup,
  });

  final List<DislikedIngredientGroup> groups;
  final Set<String> selectedIds;
  final ValueChanged<DislikedIngredientGroup> onToggleGroup;

  @override
  Widget build(BuildContext context) {
    final _ = context.locale;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final errColor = isDark ? AppColors.errorContainer : AppColors.error;

    return Padding(
      padding: EdgeInsetsDirectional.fromSTEB(20.w, 0, 20.w, 12.h),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            LocaleKeys.setupQuickExcludeGroupsTitle.tr(),
            style: AppTextStyles.semiBold12.copyWith(
              color: context.textSecondary,
            ),
          ),
          const AppSizedBox(height: 8),
          Wrap(
            spacing: 8.w,
            runSpacing: 8.h,
            children: groups.map((group) {
              final isFull = group.isFullySelected(selectedIds);
              final count = group.ingredientIds.length;
              return InkWell(
                onTap: () => onToggleGroup(group),
                borderRadius: BorderRadius.circular(100.r),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  padding: EdgeInsetsDirectional.symmetric(
                    horizontal: 12.w,
                    vertical: 7.h,
                  ),
                  decoration: BoxDecoration(
                    color: isFull
                        ? (isDark
                            ? AppColors.error.withValues(alpha: 0.30)
                            : AppColors.errorContainer.withValues(alpha: 0.75))
                        : context.softSurface,
                    borderRadius: BorderRadius.circular(100.r),
                    border: Border.all(
                      color: isFull
                          ? errColor.withValues(alpha: 0.65)
                          : context.cardBorder,
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        isFull
                            ? Icons.check_circle_rounded
                            : Icons.block_rounded,
                        size: 14.sp,
                        color: isFull ? errColor : context.textSecondary,
                      ),
                      const AppSizedBox(width: 6),
                      Text(
                        '${group.labelKey.tr()} ($count)',
                        style: AppTextStyles.semiBold12.copyWith(
                          color: isFull ? errColor : context.textPrimary,
                        ),
                      ),
                    ],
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
