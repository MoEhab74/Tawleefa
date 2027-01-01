import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:go_router/go_router.dart';
import 'package:tadbirrah/core/functions/animated_snack_bar.dart';
import 'package:tadbirrah/core/localization/locale_keys.dart';
import 'package:tadbirrah/core/theme/styles/app_colors.dart';
import 'package:tadbirrah/core/theme/styles/app_text_styles.dart';
import 'package:tadbirrah/core/theme/styles/theme_extensions.dart';
import 'package:tadbirrah/core/widgets/app_sized_box.dart';
import 'package:tadbirrah/features/auth/presentation/manager/cubit/forgot_password_cubit.dart';
import 'package:tadbirrah/features/auth/presentation/widgets/forgot_password_email_step.dart';
import 'package:tadbirrah/features/auth/presentation/widgets/forgot_password_new_password_step.dart';
import 'package:tadbirrah/features/auth/presentation/widgets/forgot_password_otp_step.dart';

class ForgotPasswordView extends StatefulWidget {
  const ForgotPasswordView({super.key});

  @override
  State<ForgotPasswordView> createState() => _ForgotPasswordViewState();
}

class _ForgotPasswordViewState extends State<ForgotPasswordView> {
  final _emailFormKey = GlobalKey<FormState>();
  final _passwordFormKey = GlobalKey<FormState>();

  final _emailController = TextEditingController();
  final _otpController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();

  @override
  void dispose() {
    _emailController.dispose();
    _otpController.dispose();
    _passwordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }

  void _handleBack(ForgotPasswordState state, ForgotPasswordCubit cubit) {
    if (state.step > 1) {
      cubit.goToStep(state.step - 1);
    } else {
      context.pop();
    }
  }

  void _onSendOtp(ForgotPasswordCubit cubit) {
    if (_emailFormKey.currentState?.validate() ?? false) {
      FocusScope.of(context).unfocus();
      _otpController.clear();
      cubit.sendOtp(
        email: _emailController.text.trim(),
        sentMessage: LocaleKeys.authResetCodeSentSuccess.tr(),
      );
    }
  }

  void _onVerifyOtp(ForgotPasswordCubit cubit, [String? pin]) {
    final code = (pin ?? _otpController.text).trim();
    if (code.length < 6) {
      AppSnackBar.showWarning(
        context,
        message: LocaleKeys.authResetOtpIncompleteError.tr(),
      );
      return;
    }
    FocusScope.of(context).unfocus();
    cubit.verifyOtp(
      token: code,
      verifiedMessage: LocaleKeys.authResetCodeVerifiedSuccess.tr(),
    );
  }

  void _onSavePassword(ForgotPasswordCubit cubit) {
    if (_passwordFormKey.currentState?.validate() ?? false) {
      FocusScope.of(context).unfocus();
      cubit.updatePassword(
        newPassword: _passwordController.text,
        successMessage: LocaleKeys.authResetPasswordUpdatedSuccess.tr(),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final _ = context.locale;
    final cubit = context.read<ForgotPasswordCubit>();

    return BlocConsumer<ForgotPasswordCubit, ForgotPasswordState>(
      listenWhen: (prev, curr) =>
          curr.isCompleted != prev.isCompleted ||
          (curr.errorMessage != null &&
              curr.errorMessage != prev.errorMessage) ||
          (curr.feedbackMessage != null &&
              curr.feedbackMessage != prev.feedbackMessage),
      listener: (context, state) {
        if (state.errorMessage != null) {
          AppSnackBar.showError(context, message: state.errorMessage!);
        } else if (state.feedbackMessage != null) {
          AppSnackBar.showSuccess(context, message: state.feedbackMessage!);
        }

        if (state.isCompleted && context.mounted) {
          context.pop();
        }
      },
      builder: (context, state) {
        final progress = state.step / 3.0;

        return GestureDetector(
          onTap: () => FocusScope.of(context).unfocus(),
          child: Scaffold(
            backgroundColor: context.scaffoldBg,
            body: SafeArea(
              child: SingleChildScrollView(
                padding: EdgeInsetsDirectional.fromSTEB(18.w, 14.h, 18.w, 24.h),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // 1. Calm Top Bar (Back + Step Pill)
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Material(
                          color: context.cardBg,
                          shape: CircleBorder(
                            side: BorderSide(color: context.cardBorder),
                          ),
                          child: InkWell(
                            onTap: () => _handleBack(state, cubit),
                            customBorder: const CircleBorder(),
                            child: SizedBox(
                              width: 40.w,
                              height: 40.w,
                              child: Icon(
                                Icons.arrow_back_ios_new_rounded,
                                size: 16.sp,
                                color: context.textPrimary,
                              ),
                            ),
                          ),
                        ),
                        Container(
                          padding: EdgeInsetsDirectional.symmetric(
                            horizontal: 12.w,
                            vertical: 6.h,
                          ),
                          decoration: BoxDecoration(
                            color: context.oliveBadgeBg,
                            borderRadius: BorderRadius.circular(100.r),
                          ),
                          child: Text(
                            LocaleKeys.authResetStepBadge.tr(
                              namedArgs: {'step': '${state.step}'},
                            ),
                            style: AppTextStyles.semiBold12.copyWith(
                              color: context.oliveBadgeText,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const AppSizedBox(height: 16),

                    // 2. Thin Animated Progress Bar
                    ClipRRect(
                      borderRadius: BorderRadius.circular(100.r),
                      child: Container(
                        height: 6.h,
                        color: context.softSurface,
                        alignment: AlignmentDirectional.centerStart,
                        child: AnimatedFractionallySizedBox(
                          duration: const Duration(milliseconds: 280),
                          curve: Curves.easeOutCubic,
                          widthFactor: progress,
                          child: Container(
                            decoration: BoxDecoration(
                              color: AppColors.primary,
                              borderRadius: BorderRadius.circular(100.r),
                            ),
                          ),
                        ),
                      ),
                    ),
                    const AppSizedBox(height: 24),

                    // 3. Step Content
                    AnimatedSwitcher(
                      duration: const Duration(milliseconds: 260),
                      switchInCurve: Curves.easeOut,
                      switchOutCurve: Curves.easeIn,
                      child: switch (state.step) {
                        1 => ForgotPasswordEmailStep(
                            key: const ValueKey('forgot_step_1'),
                            formKey: _emailFormKey,
                            emailController: _emailController,
                            isLoading: state.isLoading,
                            onSendOtp: () => _onSendOtp(cubit),
                            onBackToLogin: () => context.pop(),
                          ),
                        2 => ForgotPasswordOtpStep(
                            key: const ValueKey('forgot_step_2'),
                            email: state.email,
                            otpController: _otpController,
                            isLoading: state.isLoading,
                            canResend: state.canResend,
                            resendSeconds: state.resendSeconds,
                            onVerify: (pin) => _onVerifyOtp(cubit, pin),
                            onResend: () => cubit.resendOtp(
                              sentMessage:
                                  LocaleKeys.authResetCodeSentSuccess.tr(),
                            ),
                            onChangeEmail: () => cubit.goToStep(1),
                          ),
                        _ => ForgotPasswordNewPasswordStep(
                            key: const ValueKey('forgot_step_3'),
                            formKey: _passwordFormKey,
                            passwordController: _passwordController,
                            confirmPasswordController:
                                _confirmPasswordController,
                            isLoading: state.isLoading,
                            onSavePassword: () => _onSavePassword(cubit),
                          ),
                      },
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
