import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:tadbirrah/core/functions/validate_auth_fields.dart';
import 'package:tadbirrah/core/localization/locale_keys.dart';
import 'package:tadbirrah/core/theme/styles/app_colors.dart';
import 'package:tadbirrah/core/theme/styles/app_text_styles.dart';
import 'package:tadbirrah/core/theme/styles/theme_extensions.dart';
import 'package:tadbirrah/core/widgets/app_buttom.dart';
import 'package:tadbirrah/core/widgets/app_sized_box.dart';
import 'package:tadbirrah/core/widgets/app_text_field_widget.dart';
import 'package:tadbirrah/features/auth/presentation/widgets/forgot_password_step_icon_badge.dart';

class ForgotPasswordEmailStep extends StatelessWidget {
  const ForgotPasswordEmailStep({
    super.key,
    required this.formKey,
    required this.emailController,
    required this.isLoading,
    required this.onSendOtp,
    required this.onBackToLogin,
  });

  final GlobalKey<FormState> formKey;
  final TextEditingController emailController;
  final bool isLoading;
  final VoidCallback onSendOtp;
  final VoidCallback onBackToLogin;

  @override
  Widget build(BuildContext context) {
    final _ = context.locale;
    return Form(
      key: formKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ForgotPasswordStepIconBadge(
            icon: HugeIcons.strokeRoundedKey01,
            bgColor: context.isDarkMode
                ? AppColors.primary.withValues(alpha: 0.22)
                : AppColors.primaryFixed,
            iconColor: context.accentPrimary,
          ),
          const AppSizedBox(height: 16),
          Text(
            LocaleKeys.authResetEmailTitle.tr(),
            style: AppTextStyles.semiBold24.copyWith(
              color: context.textPrimary,
              fontWeight: FontWeight.w700,
            ),
          ),
          const AppSizedBox(height: 6),
          Text(
            LocaleKeys.authResetEmailSubtitle.tr(),
            style: AppTextStyles.regular14.copyWith(
              color: context.textSecondary,
              height: 1.55,
            ),
          ),
          const AppSizedBox(height: 24),
          Container(
            padding: EdgeInsetsDirectional.all(18.r),
            decoration: BoxDecoration(
              color: context.cardBg,
              borderRadius: BorderRadius.circular(22.r),
              border: Border.all(color: context.cardBorder),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  LocaleKeys.authEmailLabel.tr(),
                  style: AppTextStyles.semiBold12.copyWith(
                    color: context.textSecondary,
                  ),
                ),
                const AppSizedBox(height: 8),
                AppTextFormField(
                  controller: emailController,
                  hintText: 'ahmed.family@email.com',
                  keyboardType: TextInputType.emailAddress,
                  validator: ValidateAuthFields.validateEmail,
                ),
                const AppSizedBox(height: 18),
                AppButton(
                  text: LocaleKeys.authResetSendCodeCta.tr(),
                  isLoading: isLoading,
                  onPressed: onSendOtp,
                ),
              ],
            ),
          ),
          const AppSizedBox(height: 20),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                LocaleKeys.authResetRememberedPrompt.tr(),
                style: AppTextStyles.regular12.copyWith(
                  color: context.textSecondary,
                ),
              ),
              TextButton(
                onPressed: onBackToLogin,
                child: Text(
                  LocaleKeys.authResetBackToLogin.tr(),
                  style: AppTextStyles.semiBold12.copyWith(
                    color: context.accentPrimary,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
