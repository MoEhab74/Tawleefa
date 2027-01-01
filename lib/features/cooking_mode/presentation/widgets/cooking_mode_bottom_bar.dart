import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:tadbirrah/core/localization/locale_keys.dart';
import 'package:tadbirrah/core/theme/styles/theme_extensions.dart';
import 'package:tadbirrah/core/widgets/app_buttom.dart';
import 'package:tadbirrah/core/widgets/app_sized_box.dart';

class CookingModeBottomBar extends StatelessWidget {
  const CookingModeBottomBar({
    super.key,
    required this.isFirstStep,
    required this.isLastStep,
    required this.isCompleting,
    required this.onPreviousTap,
    required this.onPrimaryTap,
  });

  final bool isFirstStep;
  final bool isLastStep;
  final bool isCompleting;
  final VoidCallback onPreviousTap;
  final VoidCallback onPrimaryTap;

  @override
  Widget build(BuildContext context) {
    final _ = context.locale;
    return Container(
      padding: EdgeInsetsDirectional.fromSTEB(16.w, 12.h, 16.w, 16.h),
      decoration: BoxDecoration(
        color: context.scaffoldBg.withValues(alpha: 0.96),
        border: Border(top: BorderSide(color: context.cardBorder)),
      ),
      child: SafeArea(
        top: false,
        child: Row(
          children: [
            SizedBox(
              width: 100.w,
              child: AppButton(
                text: LocaleKeys.cookingModePrevBtn.tr(),
                height: 48.h,
                fontSize: 13.sp,
                backgroundColor: context.softSurface,
                textColor: isFirstStep
                    ? context.textSecondary.withValues(alpha: 0.45)
                    : context.textPrimary,
                borderColor: context.cardBorder,
                onPressed: isFirstStep ? null : onPreviousTap,
              ),
            ),
            const AppSizedBox(width: 10),
            Expanded(
              child: AppButton(
                text: isLastStep
                    ? LocaleKeys.cookingModeFinishBtn.tr()
                    : LocaleKeys.cookingModeNextBtn.tr(),
                height: 48.h,
                fontSize: 14.sp,
                isLoading: isCompleting,
                onPressed: onPrimaryTap,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
