import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:tadbirrah/core/localization/locale_keys.dart';
import 'package:tadbirrah/core/theme/styles/app_text_styles.dart';
import 'package:tadbirrah/core/theme/styles/theme_extensions.dart';
import 'package:tadbirrah/core/widgets/app_sized_box.dart';

class CookingModeLastNoteBanner extends StatelessWidget {
  const CookingModeLastNoteBanner({super.key, required this.note});

  final String note;

  @override
  Widget build(BuildContext context) {
    final _ = context.locale;
    return Container(
      padding: EdgeInsetsDirectional.symmetric(
        horizontal: 14.w,
        vertical: 11.h,
      ),
      decoration: BoxDecoration(
        color: context.softSurface,
        borderRadius: BorderRadius.circular(16.r),
        border: Border.all(
          color: context.accentPrimary.withValues(alpha: 0.32),
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            Icons.lightbulb_outline_rounded,
            size: 18.sp,
            color: context.accentPrimary,
          ),
          const AppSizedBox(width: 8),
          Expanded(
            child: Text.rich(
              TextSpan(
                children: [
                  TextSpan(
                    text: '${LocaleKeys.cookingModeLastNotePrefix.tr()} ',
                    style: AppTextStyles.semiBold12.copyWith(
                      color: context.accentPrimary,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  TextSpan(
                    text: note,
                    style: AppTextStyles.regular12.copyWith(
                      color: context.textPrimary,
                      height: 1.45,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
