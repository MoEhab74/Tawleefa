import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:tadbirrah/core/theme/styles/app_colors.dart';
import 'package:tadbirrah/core/theme/styles/app_text_styles.dart';
import 'package:tadbirrah/core/theme/styles/theme_extensions.dart';
import 'package:tadbirrah/core/widgets/app_sized_box.dart';

class KitchenQuantityUnitCard extends StatelessWidget {
  const KitchenQuantityUnitCard({
    super.key,
    required this.formattedQuantity,
    required this.units,
    required this.selectedUnit,
    required this.onIncrement,
    required this.onDecrement,
    required this.onUnitSelected,
  });

  final String formattedQuantity;
  final List<String> units;
  final String selectedUnit;
  final VoidCallback onIncrement;
  final VoidCallback onDecrement;
  final ValueChanged<String> onUnitSelected;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsetsDirectional.all(16.r),
      decoration: BoxDecoration(
        color: context.cardBg,
        borderRadius: BorderRadius.circular(20.r),
        border: Border.all(color: context.cardBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'الكمية والوحدة',
            style: AppTextStyles.semiBold14.copyWith(
              color: context.textPrimary,
            ),
          ),
          const AppSizedBox(height: 14),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              _QuantityButton(
                icon: Icons.add_rounded,
                isPrimary: true,
                onTap: onIncrement,
              ),
              Text(
                formattedQuantity,
                style: AppTextStyles.semiBold24.copyWith(
                  color: context.textPrimary,
                ),
              ),
              _QuantityButton(
                icon: Icons.remove_rounded,
                isPrimary: false,
                onTap: onDecrement,
              ),
            ],
          ),
          const AppSizedBox(height: 14),
          KitchenSelectableChipsWrap(
            items: units,
            selectedItem: selectedUnit,
            onSelected: onUnitSelected,
          ),
        ],
      ),
    );
  }
}

class KitchenSelectableChipsWrap extends StatelessWidget {
  const KitchenSelectableChipsWrap({
    super.key,
    required this.items,
    required this.selectedItem,
    required this.onSelected,
  });

  final List<String> items;
  final String selectedItem;
  final ValueChanged<String> onSelected;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 8.w,
      runSpacing: 8.h,
      children: items.map((item) {
        final isSelected = item == selectedItem;
        return GestureDetector(
          onTap: () => onSelected(item),
          child: Container(
            padding: EdgeInsetsDirectional.symmetric(
              horizontal: 14.w,
              vertical: 8.h,
            ),
            decoration: BoxDecoration(
              color: isSelected ? AppColors.primary : context.softSurface,
              borderRadius: BorderRadius.circular(100.r),
              border: Border.all(
                color: isSelected ? AppColors.primary : context.cardBorder,
              ),
            ),
            child: Text(
              item,
              style: AppTextStyles.semiBold12.copyWith(
                color: isSelected
                    ? AppColors.onPrimary
                    : context.textSecondary,
              ),
            ),
          ),
        );
      }).toList(),
    );
  }
}

class _QuantityButton extends StatelessWidget {
  const _QuantityButton({
    required this.icon,
    required this.isPrimary,
    required this.onTap,
  });

  final IconData icon;
  final bool isPrimary;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 44.w,
        height: 44.w,
        decoration: BoxDecoration(
          color: isPrimary ? AppColors.primary : context.softSurface,
          borderRadius: BorderRadius.circular(14.r),
        ),
        child: Icon(
          icon,
          color: isPrimary ? AppColors.onPrimary : context.accentPrimary,
          size: 22.sp,
        ),
      ),
    );
  }
}
