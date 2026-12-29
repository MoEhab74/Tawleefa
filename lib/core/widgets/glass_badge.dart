import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:tadbirrah/core/theme/styles/app_colors.dart';

/// Sleek frosted smoked-glass pill for overlays on top of food photos.
///
/// Defaults [enableBlur] to `false` so scrollable cards (PageView / ListView)
/// avoid expensive per-frame GPU BackdropFilter passes while keeping the same
/// high-contrast smoked-glass look.
class GlassBadge extends StatelessWidget {
  final Widget child;
  final Color? tintColor;
  final EdgeInsetsGeometry? padding;
  final bool enableBlur;

  const GlassBadge({
    super.key,
    required this.child,
    this.tintColor,
    this.padding,
    this.enableBlur = false,
  });

  @override
  Widget build(BuildContext context) {
    final pill = Container(
      padding: padding ??
          EdgeInsetsDirectional.symmetric(horizontal: 11.w, vertical: 5.h),
      decoration: BoxDecoration(
        color: tintColor ??
            AppColors.roastedEspresso.withValues(alpha: enableBlur ? 0.56 : 0.70),
        borderRadius: BorderRadius.circular(100.r),
        border: Border.all(
          color: AppColors.onPrimary.withValues(alpha: 0.24),
          width: 1,
        ),
      ),
      child: child,
    );

    if (!enableBlur) return pill;

    return ClipRRect(
      borderRadius: BorderRadius.circular(100.r),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
        child: pill,
      ),
    );
  }
}

/// Sleek frosted smoked-glass circular icon button for photo overlays.
/// Automatically expands its invisible hit area to >= 44dp for mobile
/// accessibility while preserving the sleek visual circle size.
class GlassCircleButton extends StatelessWidget {
  final VoidCallback? onTap;
  final Widget child;
  final double? size;
  final bool enableBlur;
  final String? semanticsLabel;

  const GlassCircleButton({
    super.key,
    required this.onTap,
    required this.child,
    this.size,
    this.enableBlur = false,
    this.semanticsLabel,
  });

  @override
  Widget build(BuildContext context) {
    final dim = size ?? 36.w;
    final hitDim = dim < 44 ? 44.0 : dim;

    final visualCircle = Container(
      width: dim,
      height: dim,
      decoration: BoxDecoration(
        color: AppColors.roastedEspresso
            .withValues(alpha: enableBlur ? 0.54 : 0.68),
        shape: BoxShape.circle,
        border: Border.all(
          color: AppColors.onPrimary.withValues(alpha: 0.24),
          width: 1,
        ),
      ),
      child: Center(child: child),
    );

    final decorated = enableBlur
        ? ClipOval(
            child: BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
              child: visualCircle,
            ),
          )
        : visualCircle;

    return Semantics(
      button: true,
      enabled: onTap != null,
      label: semanticsLabel,
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          onTap: onTap == null
              ? null
              : () {
                  HapticFeedback.lightImpact();
                  onTap!();
                },
          customBorder: const CircleBorder(),
          child: SizedBox(
            width: hitDim,
            height: hitDim,
            child: Center(child: decorated),
          ),
        ),
      ),
    );
  }
}
