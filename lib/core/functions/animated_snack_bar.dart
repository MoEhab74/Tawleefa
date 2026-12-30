import 'dart:async';

import 'package:animated_snack_bar/animated_snack_bar.dart';
import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:tadbirrah/core/routing/app_router.dart';
import 'package:tadbirrah/core/theme/styles/app_colors.dart';
import 'package:tadbirrah/core/theme/styles/app_text_styles.dart';

class AppSnackBar {
  AppSnackBar._();

  static void showSuccess(
    BuildContext context, {
    required String message,
    Duration duration = const Duration(seconds: 3),
  }) {
    _show(
      context,
      message: message,
      duration: duration,
      accentColor: AppColors.tertiary,
      lightBg: const Color(0xFFF3F8EC),
      icon: Icons.check_circle_rounded,
    );
  }

  static void showError(
    BuildContext context, {
    required String message,
    Duration duration = const Duration(seconds: 4),
  }) {
    _show(
      context,
      message: message,
      duration: duration,
      accentColor: AppColors.error,
      lightBg: const Color(0xFFFFF0EE),
      icon: Icons.error_rounded,
    );
  }

  static void showWarning(
    BuildContext context, {
    required String message,
    Duration duration = const Duration(seconds: 3),
  }) {
    _show(
      context,
      message: message,
      duration: duration,
      accentColor: AppColors.secondary,
      lightBg: AppColors.surfaceContainerLow,
      icon: Icons.warning_rounded,
    );
  }

  static void showInfo(
    BuildContext context, {
    required String message,
    Duration duration = const Duration(seconds: 3),
  }) {
    _show(
      context,
      message: message,
      duration: duration,
      accentColor: AppColors.primary,
      lightBg: AppColors.surfaceContainerLow,
      icon: Icons.info_rounded,
    );
  }

  static Timer? _undoDismissTimer;
  static ScaffoldFeatureController<SnackBar, SnackBarClosedReason>?
      _activeUndoController;

  /// Bottom floating SnackBar with an Undo action that always auto-dismisses.
  static void showUndo(
    BuildContext context, {
    required String message,
    required VoidCallback onUndo,
    String actionLabel = 'تراجع',
    Duration duration = const Duration(seconds: 4),
  }) {
    _undoDismissTimer?.cancel();
    _undoDismissTimer = null;
    _activeUndoController = null;

    if (!context.mounted) return;
    final messenger = ScaffoldMessenger.maybeOf(context);
    if (messenger == null) return;
    messenger.clearSnackBars();
    final controller = messenger.showSnackBar(
      SnackBar(
        duration: duration,
        behavior: SnackBarBehavior.floating,
        backgroundColor: AppColors.inverseSurface,
        margin: EdgeInsetsDirectional.fromSTEB(16.w, 0, 16.w, 16.h),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14.r),
        ),
        content: Text(
          message,
          style: AppTextStyles.semiBold12.copyWith(
            color: AppColors.inverseOnSurface,
          ),
        ),
        action: SnackBarAction(
          label: actionLabel,
          textColor: AppColors.primaryFixedDim,
          onPressed: onUndo,
        ),
      ),
    );
    _activeUndoController = controller;

    controller.closed.whenComplete(() {
      if (_activeUndoController == controller) {
        _undoDismissTimer?.cancel();
        _undoDismissTimer = null;
        _activeUndoController = null;
      }
    });

    _undoDismissTimer = Timer(duration, () {
      if (_activeUndoController == controller) {
        _activeUndoController = null;
        _undoDismissTimer = null;
        if (messenger.mounted) {
          messenger.hideCurrentSnackBar(reason: SnackBarClosedReason.timeout);
        }
      }
    });
  }

  static void _show(
    BuildContext context, {
    required String message,
    required Duration duration,
    required Color accentColor,
    required Color lightBg,
    required IconData icon,
  }) {
    final rootCtx = AppRouter.rootNavigatorKey.currentContext;
    final targetContext = (rootCtx != null && rootCtx.mounted)
        ? rootCtx
        : (context.mounted ? context : null);
    if (targetContext == null) return;

    // Capture theme upfront from the always-mounted root navigator context so
    // the overlay builder never looks up an ancestor on a deactivated sheet/tab.
    final isDark = Theme.of(targetContext).brightness == Brightness.dark;

    AnimatedSnackBar(
      duration: duration,
      mobileSnackBarPosition: MobileSnackBarPosition.top,
      desktopSnackBarPosition: DesktopSnackBarPosition.topRight,
      builder: (_) {
        return Container(
          padding: EdgeInsetsDirectional.symmetric(
            horizontal: 14.w,
            vertical: 12.h,
          ),
          decoration: BoxDecoration(
            color: isDark ? AppColors.surfaceDark : lightBg,
            borderRadius: BorderRadius.circular(16.r),
            border: Border.all(
              color: accentColor.withValues(alpha: isDark ? 0.45 : 0.28),
              width: 1.2,
            ),
            boxShadow: [
              BoxShadow(
                color: AppColors.roastedEspresso.withValues(alpha: 0.08),
                blurRadius: 16,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          child: Row(
            children: [
              Container(
                width: 34.w,
                height: 34.w,
                decoration: BoxDecoration(
                  color: accentColor.withValues(alpha: 0.14),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  icon,
                  color: accentColor,
                  size: 20.sp,
                ),
              ),
              SizedBox(width: 10.w),
              Expanded(
                child: Text(
                  message,
                  style: AppTextStyles.semiBold14.copyWith(
                    color: isDark
                        ? AppColors.textPrimaryDark
                        : AppColors.onSurface,
                  ),
                ),
              ),
            ],
          ),
        );
      },
    ).show(targetContext);
  }
}
