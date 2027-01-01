import 'package:easy_localization/easy_localization.dart' hide TextDirection;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:pinput/pinput.dart';
import 'package:tadbirrah/core/localization/locale_keys.dart';
import 'package:tadbirrah/core/theme/styles/app_colors.dart';
import 'package:tadbirrah/core/theme/styles/app_text_styles.dart';
import 'package:tadbirrah/core/theme/styles/theme_extensions.dart';
import 'package:tadbirrah/core/widgets/app_buttom.dart';
import 'package:tadbirrah/core/widgets/app_sized_box.dart';
import 'package:tadbirrah/features/auth/presentation/widgets/forgot_password_step_icon_badge.dart';

class ForgotPasswordOtpStep extends StatelessWidget {
  const ForgotPasswordOtpStep({
    super.key,
    required this.email,
    required this.otpController,
    required this.isLoading,
    required this.canResend,
    required this.resendSeconds,
    required this.onVerify,
    required this.onResend,
    required this.onChangeEmail,
  });

  final String email;
  final TextEditingController otpController;
  final bool isLoading;
  final bool canResend;
  final int resendSeconds;
  final ValueChanged<String?> onVerify;
  final VoidCallback onResend;
  final VoidCallback onChangeEmail;

  @override
  Widget build(BuildContext context) {
    final _ = context.locale;
    final defaultPinTheme = PinTheme(
      width: 46.w,
      height: 54.h,
      textStyle: AppTextStyles.semiBold20.copyWith(
        color: context.textPrimary,
        fontWeight: FontWeight.w700,
      ),
      decoration: BoxDecoration(
        color: context.scaffoldBg,
        borderRadius: BorderRadius.circular(14.r),
        border: Border.all(color: context.cardBorder, width: 1.4),
      ),
    );

    final focusedPinTheme = defaultPinTheme.copyWith(
      decoration: defaultPinTheme.decoration!.copyWith(
        border: Border.all(color: AppColors.primary, width: 1.8),
        boxShadow: [
          BoxShadow(
            color: AppColors.primary.withValues(alpha: 0.16),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
    );

    final submittedPinTheme = defaultPinTheme.copyWith(
      decoration: defaultPinTheme.decoration!.copyWith(
        color: context.softSurface,
        border: Border.all(color: context.accentSecondary, width: 1.4),
      ),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ForgotPasswordStepIconBadge(
          icon: HugeIcons.strokeRoundedMailOpen,
          bgColor: context.oliveBadgeBg,
          iconColor: context.oliveBadgeText,
        ),
        const AppSizedBox(height: 16),
        Text(
          LocaleKeys.authResetOtpTitle.tr(),
          style: AppTextStyles.semiBold24.copyWith(
            color: context.textPrimary,
            fontWeight: FontWeight.w700,
          ),
        ),
        const AppSizedBox(height: 6),
        Text(
          LocaleKeys.authResetOtpSubtitle.tr(namedArgs: {'email': email}),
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
                LocaleKeys.authResetOtpLabel.tr(),
                style: AppTextStyles.semiBold12.copyWith(
                  color: context.textSecondary,
                ),
              ),
              const AppSizedBox(height: 14),
              Center(
                child: Directionality(
                  textDirection: TextDirection.ltr,
                  child: Pinput(
                    length: 6,
                    controller: otpController,
                    keyboardType: TextInputType.number,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    defaultPinTheme: defaultPinTheme,
                    focusedPinTheme: focusedPinTheme,
                    submittedPinTheme: submittedPinTheme,
                    separatorBuilder: (_) => SizedBox(width: 6.w),
                    onCompleted: (pin) => onVerify(pin),
                  ),
                ),
              ),
              const AppSizedBox(height: 18),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    LocaleKeys.authResetResendHint.tr(),
                    style: AppTextStyles.regular12.copyWith(
                      color: context.textSecondary,
                    ),
                  ),
                  TextButton(
                    onPressed: canResend ? onResend : null,
                    style: TextButton.styleFrom(
                      padding: EdgeInsets.zero,
                      minimumSize: Size.zero,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    child: Text(
                      resendSeconds > 0
                          ? LocaleKeys.authResetResendCountdown.tr(
                              namedArgs: {'seconds': '$resendSeconds'},
                            )
                          : LocaleKeys.authResetResendCta.tr(),
                      style: AppTextStyles.semiBold12.copyWith(
                        color: canResend
                            ? context.accentPrimary
                            : context.textSecondary.withValues(alpha: 0.6),
                      ),
                    ),
                  ),
                ],
              ),
              const AppSizedBox(height: 18),
              AppButton(
                text: LocaleKeys.authResetVerifyCta.tr(),
                isLoading: isLoading,
                onPressed: () => onVerify(null),
              ),
            ],
          ),
        ),
        const AppSizedBox(height: 14),
        Center(
          child: TextButton(
            onPressed: onChangeEmail,
            child: Text(
              LocaleKeys.authResetChangeEmail.tr(),
              style: AppTextStyles.semiBold12.copyWith(
                color: context.textSecondary,
              ),
            ),
          ),
        ),
      ],
    );
  }
}
