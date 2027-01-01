import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:tadbirrah/core/functions/validate_auth_fields.dart';
import 'package:tadbirrah/core/localization/locale_keys.dart';
import 'package:tadbirrah/core/theme/styles/app_text_styles.dart';
import 'package:tadbirrah/core/theme/styles/theme_extensions.dart';
import 'package:tadbirrah/core/widgets/app_buttom.dart';
import 'package:tadbirrah/core/widgets/app_sized_box.dart';
import 'package:tadbirrah/core/widgets/app_text_field_widget.dart';
import 'package:tadbirrah/features/auth/presentation/widgets/forgot_password_step_icon_badge.dart';

class ForgotPasswordNewPasswordStep extends StatefulWidget {
  const ForgotPasswordNewPasswordStep({
    super.key,
    required this.formKey,
    required this.passwordController,
    required this.confirmPasswordController,
    required this.isLoading,
    required this.onSavePassword,
  });

  final GlobalKey<FormState> formKey;
  final TextEditingController passwordController;
  final TextEditingController confirmPasswordController;
  final bool isLoading;
  final VoidCallback onSavePassword;

  @override
  State<ForgotPasswordNewPasswordStep> createState() =>
      _ForgotPasswordNewPasswordStepState();
}

class _ForgotPasswordNewPasswordStepState
    extends State<ForgotPasswordNewPasswordStep> {
  bool _obscurePassword = true;
  bool _obscureConfirmPassword = true;

  @override
  Widget build(BuildContext context) {
    final _ = context.locale;
    return Form(
      key: widget.formKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ForgotPasswordStepIconBadge(
            icon: HugeIcons.strokeRoundedSecurityCheck,
            bgColor: context.oliveBadgeBg,
            iconColor: context.oliveBadgeText,
          ),
          const AppSizedBox(height: 16),
          Text(
            LocaleKeys.authResetNewPassTitle.tr(),
            style: AppTextStyles.semiBold24.copyWith(
              color: context.textPrimary,
              fontWeight: FontWeight.w700,
            ),
          ),
          const AppSizedBox(height: 6),
          Text(
            LocaleKeys.authResetNewPassSubtitle.tr(),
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
                  LocaleKeys.authResetNewPassLabel.tr(),
                  style: AppTextStyles.semiBold12.copyWith(
                    color: context.textSecondary,
                  ),
                ),
                const AppSizedBox(height: 8),
                AppTextFormField(
                  controller: widget.passwordController,
                  hintText: '••••••••••',
                  obscureText: _obscurePassword,
                  suffixIcon: IconButton(
                    onPressed: () =>
                        setState(() => _obscurePassword = !_obscurePassword),
                    icon: Icon(
                      _obscurePassword
                          ? Icons.visibility_off_outlined
                          : Icons.visibility_outlined,
                      color: context.textSecondary,
                    ),
                  ),
                  validator: ValidateAuthFields.validatePassword,
                ),
                const AppSizedBox(height: 6),
                Row(
                  children: [
                    Icon(
                      Icons.check_circle_outline_rounded,
                      size: 14.sp,
                      color: context.oliveBadgeText,
                    ),
                    const AppSizedBox(width: 6),
                    Text(
                      LocaleKeys.authResetPassRule.tr(),
                      style: AppTextStyles.regular12.copyWith(
                        color: context.oliveBadgeText,
                      ),
                    ),
                  ],
                ),
                const AppSizedBox(height: 16),
                Text(
                  LocaleKeys.authConfirmPasswordLabel.tr(),
                  style: AppTextStyles.semiBold12.copyWith(
                    color: context.textSecondary,
                  ),
                ),
                const AppSizedBox(height: 8),
                AppTextFormField(
                  controller: widget.confirmPasswordController,
                  hintText: '••••••••••',
                  obscureText: _obscureConfirmPassword,
                  suffixIcon: IconButton(
                    onPressed: () => setState(
                      () => _obscureConfirmPassword = !_obscureConfirmPassword,
                    ),
                    icon: Icon(
                      _obscureConfirmPassword
                          ? Icons.visibility_off_outlined
                          : Icons.visibility_outlined,
                      color: context.textSecondary,
                    ),
                  ),
                  validator: (value) =>
                      ValidateAuthFields.validateConfirmPassword(
                    value,
                    widget.passwordController.text,
                  ),
                ),
                const AppSizedBox(height: 20),
                AppButton(
                  text: LocaleKeys.authResetSavePassCta.tr(),
                  isLoading: widget.isLoading,
                  onPressed: widget.onSavePassword,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
