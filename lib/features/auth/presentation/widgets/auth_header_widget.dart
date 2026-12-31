import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:tadbirrah/constants/assets.dart';
import 'package:tadbirrah/core/localization/locale_keys.dart';
import 'package:tadbirrah/core/theme/styles/app_colors.dart';
import 'package:tadbirrah/core/theme/styles/app_text_styles.dart';
import 'package:tadbirrah/core/theme/styles/theme_extensions.dart';
import 'package:tadbirrah/core/widgets/app_sized_box.dart';

class AuthHeaderWidget extends StatelessWidget {
  const AuthHeaderWidget({super.key});

  @override
  Widget build(BuildContext context) {
    final _ = context.locale;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        const AppSizedBox(height: 16),
        Container(
          height: 132.w,
          width: 132.w,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(30.r),
            boxShadow: [
              BoxShadow(
                color: context.isDarkMode
                    ? Colors.black.withValues(alpha: 0.40)
                    : AppColors.primary.withValues(alpha: 0.22),
                blurRadius: 24,
                offset: const Offset(0, 10),
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(30.r),
            child: Image.asset(
              context.isDarkMode
                  ? Assets.assetsImagesAppLogoDark
                  : Assets.assetsImagesAppLogoLight,
              fit: BoxFit.cover,
            ),
          ),
        ),
        const AppSizedBox(height: 18),
        Text(
          LocaleKeys.authWelcomeTitle.tr(),
          style: AppTextStyles.bold22.copyWith(
            color: context.textPrimary,
          ),
        ),
        const AppSizedBox(height: 8),
        Text(
          LocaleKeys.authWelcomeSubtitle.tr(),
          style: AppTextStyles.medium14.copyWith(
            color: context.textSecondary,
          ),
          textAlign: TextAlign.center,
        ),
      ],
    );
  }
}
