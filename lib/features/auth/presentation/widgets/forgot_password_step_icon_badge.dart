import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:hugeicons/hugeicons.dart';

class ForgotPasswordStepIconBadge extends StatelessWidget {
  const ForgotPasswordStepIconBadge({
    super.key,
    required this.icon,
    required this.bgColor,
    required this.iconColor,
  });

  final List<List<dynamic>> icon;
  final Color bgColor;
  final Color iconColor;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: AlignmentDirectional.centerStart,
      child: Container(
        width: 56.w,
        height: 56.w,
        decoration: BoxDecoration(
          color: bgColor,
          borderRadius: BorderRadius.circular(18.r),
        ),
        child: Center(
          child: HugeIcon(
            icon: icon,
            size: 26.sp,
            color: iconColor,
          ),
        ),
      ),
    );
  }
}
