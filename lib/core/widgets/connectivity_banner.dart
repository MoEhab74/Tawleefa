import 'dart:async';

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:tadbirrah/core/localization/locale_keys.dart';
import 'package:tadbirrah/core/services/connectivity_service.dart';
import 'package:tadbirrah/core/services/get_it_service.dart';
import 'package:tadbirrah/core/theme/styles/app_colors.dart';
import 'package:tadbirrah/core/theme/styles/app_text_styles.dart';

enum _ConnectivityBannerMode { hidden, offline, backOnline }

/// Subtle global offline / back-online status bar for Tadbirrah's offline-first
/// experience. Slides in smoothly when the device loses internet without
/// blocking cached screens, and briefly confirms reconnection before hiding.
class ConnectivityBanner extends StatefulWidget {
  const ConnectivityBanner({
    super.key,
    required this.child,
    this.connectivityService,
    this.backOnlineDisplayDuration = const Duration(milliseconds: 2500),
  });

  final Widget child;
  final ConnectivityService? connectivityService;
  final Duration backOnlineDisplayDuration;

  @override
  State<ConnectivityBanner> createState() => _ConnectivityBannerState();
}

class _ConnectivityBannerState extends State<ConnectivityBanner> {
  late final ConnectivityService _connectivityService;
  StreamSubscription<bool>? _subscription;
  Timer? _hideTimer;
  _ConnectivityBannerMode _mode = _ConnectivityBannerMode.hidden;
  bool _wasOffline = false;

  @override
  void initState() {
    super.initState();
    _connectivityService =
        widget.connectivityService ?? getIt<ConnectivityService>();
    _checkInitialStatus();
    _subscription =
        _connectivityService.onConnectivityChanged.listen(_handleStatus);
  }

  Future<void> _checkInitialStatus() async {
    final connected = await _connectivityService.isConnected;
    if (!mounted) return;
    if (!connected) {
      _handleStatus(false);
    }
  }

  void _handleStatus(bool isConnected) {
    if (!mounted) return;
    _hideTimer?.cancel();

    if (!isConnected) {
      _wasOffline = true;
      if (_mode != _ConnectivityBannerMode.offline) {
        setState(() => _mode = _ConnectivityBannerMode.offline);
      }
      return;
    }

    if (_wasOffline) {
      _wasOffline = false;
      setState(() => _mode = _ConnectivityBannerMode.backOnline);
      _hideTimer = Timer(widget.backOnlineDisplayDuration, () {
        if (mounted && _mode == _ConnectivityBannerMode.backOnline) {
          setState(() => _mode = _ConnectivityBannerMode.hidden);
        }
      });
    } else if (_mode != _ConnectivityBannerMode.hidden) {
      setState(() => _mode = _ConnectivityBannerMode.hidden);
    }
  }

  @override
  void dispose() {
    _hideTimer?.cancel();
    _subscription?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final _ = context.locale;
    final isVisible = _mode != _ConnectivityBannerMode.hidden;
    final isBackOnline = _mode == _ConnectivityBannerMode.backOnline;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final bgColor = isBackOnline
        ? AppColors.tertiary
        : (isDark
            ? Theme.of(context).colorScheme.surfaceContainerHighest
            : AppColors.roastedEspresso);
    final iconColor =
        isBackOnline ? AppColors.onPrimary : AppColors.primaryFixed;
    const textColor = AppColors.onPrimary;
    final label = isBackOnline
        ? LocaleKeys.commonBackOnlineBanner.tr()
        : LocaleKeys.commonOfflineBanner.tr();

    return Column(
      children: [
        AnimatedSize(
          duration: const Duration(milliseconds: 260),
          curve: Curves.easeOutCubic,
          alignment: Alignment.topCenter,
          child: isVisible
              ? Material(
                  color: bgColor,
                  child: SafeArea(
                    bottom: false,
                    child: Container(
                      width: double.infinity,
                      padding: EdgeInsetsDirectional.symmetric(
                        horizontal: 14.w,
                        vertical: 7.h,
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            isBackOnline
                                ? Icons.wifi_rounded
                                : Icons.wifi_off_rounded,
                            size: 15.sp,
                            color: iconColor,
                          ),
                          SizedBox(width: 8.w),
                          Flexible(
                            child: Text(
                              label,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              textAlign: TextAlign.center,
                              style: AppTextStyles.semiBold12.copyWith(
                                color: textColor,
                                fontSize: 11.5.sp,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                )
              : const SizedBox(width: double.infinity, height: 0),
        ),
        Expanded(
          child: MediaQuery.removePadding(
            context: context,
            removeTop: isVisible,
            child: widget.child,
          ),
        ),
      ],
    );
  }
}
