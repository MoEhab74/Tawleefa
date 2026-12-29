import 'dart:ui';
import 'package:flutter/material.dart';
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
class GlassCircleButton extends StatelessWidget {
  final VoidCallback? onTap;
  final Widget child;
  final double? size;
  final bool enableBlur;

  const GlassCircleButton({
    super.key,
    required this.onTap,
    required this.child,
    this.size,
    this.enableBlur = false,
  });

  @override
  Widget build(BuildContext context) {
    final dim = size ?? 36.w;
    final button = Material(
      color:
          AppColors.roastedEspresso.withValues(alpha: enableBlur ? 0.54 : 0.68),
      shape: CircleBorder(
        side: BorderSide(
          color: AppColors.onPrimary.withValues(alpha: 0.24),
          width: 1,
        ),
      ),
      child: InkWell(
        onTap: onTap,
        customBorder: const CircleBorder(),
        child: SizedBox(
          width: dim,
          height: dim,
          child: Center(child: child),
        ),
      ),
    );

    if (!enableBlur) return button;

    return ClipOval(
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
        child: button,
      ),
    );
  }
}
