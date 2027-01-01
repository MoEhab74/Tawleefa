import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:tadbirrah/core/localization/locale_keys.dart';
import 'package:tadbirrah/core/theme/styles/app_colors.dart';
import 'package:tadbirrah/core/theme/styles/app_text_styles.dart';
import 'package:tadbirrah/core/theme/styles/theme_extensions.dart';
import 'package:tadbirrah/core/widgets/app_sized_box.dart';
import 'package:tadbirrah/features/kitchen/presentation/widgets/kitchen_quantity_unit_card.dart';

class KitchenStorageExpiryCard extends StatelessWidget {
  const KitchenStorageExpiryCard({
    super.key,
    required this.locations,
    required this.selectedLocation,
    required this.expiryDate,
    required this.onLocationSelected,
    required this.onPickDate,
    required this.onExpiryChanged,
  });

  final List<String> locations;
  final String selectedLocation;
  final DateTime? expiryDate;
  final ValueChanged<String> onLocationSelected;
  final VoidCallback onPickDate;
  final ValueChanged<DateTime?> onExpiryChanged;

  @override
  Widget build(BuildContext context) {
    final _ = context.locale;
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
            'مكان التخزين في البيت',
            style: AppTextStyles.semiBold14.copyWith(
              color: context.textPrimary,
            ),
          ),
          const AppSizedBox(height: 12),
          KitchenSelectableChipsWrap(
            items: locations,
            selectedItem: selectedLocation,
            onSelected: onLocationSelected,
          ),
          const AppSizedBox(height: 12),
          GestureDetector(
            onTap: onPickDate,
            child: Container(
              padding: EdgeInsetsDirectional.symmetric(
                horizontal: 14.w,
                vertical: 11.h,
              ),
              decoration: BoxDecoration(
                color: context.softSurface,
                borderRadius: BorderRadius.circular(14.r),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'تاريخ الصلاحية (اختياري)',
                    style: AppTextStyles.regular12.copyWith(
                      color: context.textSecondary,
                    ),
                  ),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        expiryDate != null
                            ? '${expiryDate!.day}/${expiryDate!.month}/${expiryDate!.year}'
                            : 'اختاري التاريخ',
                        style: AppTextStyles.semiBold12.copyWith(
                          color: context.accentPrimary,
                        ),
                      ),
                      if (expiryDate != null) ...[
                        const AppSizedBox(width: 6),
                        GestureDetector(
                          onTap: () => onExpiryChanged(null),
                          child: Icon(
                            Icons.close_rounded,
                            size: 16.sp,
                            color: context.textSecondary,
                          ),
                        ),
                      ],
                      const AppSizedBox(width: 6),
                      HugeIcon(
                        icon: HugeIcons.strokeRoundedCalendarPlus01,
                        size: 16.sp,
                        color: context.accentPrimary,
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const AppSizedBox(height: 10),
          Wrap(
            spacing: 8.w,
            runSpacing: 8.h,
            children: [
              (1, LocaleKeys.kitchenExpiryQuickTomorrow.tr()),
              (3, LocaleKeys.kitchenExpiryQuick3Days.tr()),
              (7, LocaleKeys.kitchenExpiryQuick1Week.tr()),
              (14, LocaleKeys.kitchenExpiryQuick2Weeks.tr()),
            ].map((preset) {
              final now = DateTime.now();
              final target = DateTime(
                now.year,
                now.month,
                now.day,
              ).add(Duration(days: preset.$1));
              final isSelected = expiryDate != null &&
                  expiryDate!.year == target.year &&
                  expiryDate!.month == target.month &&
                  expiryDate!.day == target.day;
              return GestureDetector(
                onTap: () => onExpiryChanged(isSelected ? null : target),
                child: Container(
                  padding: EdgeInsetsDirectional.symmetric(
                    horizontal: 11.w,
                    vertical: 6.h,
                  ),
                  decoration: BoxDecoration(
                    color: isSelected ? AppColors.primary : context.softSurface,
                    borderRadius: BorderRadius.circular(100.r),
                    border: Border.all(
                      color:
                          isSelected ? AppColors.primary : context.cardBorder,
                    ),
                  ),
                  child: Text(
                    preset.$2,
                    style: AppTextStyles.semiBold12.copyWith(
                      fontSize: 11.sp,
                      color: isSelected
                          ? AppColors.onPrimary
                          : context.textSecondary,
                    ),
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
