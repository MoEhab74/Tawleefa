import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:tadbirrah/core/localization/locale_keys.dart';
import 'package:tadbirrah/core/theme/styles/app_text_styles.dart';
import 'package:tadbirrah/core/theme/styles/theme_extensions.dart';
import 'package:tadbirrah/core/widgets/app_sized_box.dart';

class FamilyMemberNamesPreview extends StatelessWidget {
  const FamilyMemberNamesPreview({
    super.key,
    required this.familySize,
    required this.memberNames,
    required this.onEditTap,
  });

  final int familySize;
  final List<String> memberNames;
  final VoidCallback onEditTap;

  @override
  Widget build(BuildContext context) {
    final _ = context.locale;
    return Container(
      padding: EdgeInsetsDirectional.all(12.r),
      decoration: BoxDecoration(
        color: context.softSurface,
        borderRadius: BorderRadius.circular(14.r),
        border: Border.all(color: context.cardBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                LocaleKeys.familyMemberNamesTitle.tr(),
                style: AppTextStyles.semiBold12.copyWith(
                  color: context.textPrimary,
                ),
              ),
              InkWell(
                onTap: onEditTap,
                borderRadius: BorderRadius.circular(8.r),
                child: Padding(
                  padding: EdgeInsetsDirectional.symmetric(
                    horizontal: 6.w,
                    vertical: 2.h,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.edit_rounded,
                        size: 13.sp,
                        color: context.accentPrimary,
                      ),
                      const AppSizedBox(width: 4),
                      Text(
                        LocaleKeys.familyEdit.tr(),
                        style: AppTextStyles.semiBold12.copyWith(
                          fontSize: 11.sp,
                          color: context.accentPrimary,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const AppSizedBox(height: 8),
          if (memberNames.every((n) => n.trim().isEmpty))
            InkWell(
              onTap: onEditTap,
              borderRadius: BorderRadius.circular(10.r),
              child: Text(
                LocaleKeys.familyMemberNamesEmptyHint.tr(),
                style: AppTextStyles.regular12.copyWith(
                  fontSize: 11.sp,
                  color: context.textSecondary,
                ),
              ),
            )
          else
            Wrap(
              spacing: 6.w,
              runSpacing: 6.h,
              children: List.generate(familySize, (index) {
                final raw = index < memberNames.length
                    ? memberNames[index].trim()
                    : '';
                final isNamed = raw.isNotEmpty;
                final label = isNamed
                    ? raw
                    : LocaleKeys.familyMemberDefaultName.tr(
                        namedArgs: {'number': '${index + 1}'},
                      );
                return Container(
                  padding: EdgeInsetsDirectional.fromSTEB(
                    6.w,
                    4.h,
                    10.w,
                    4.h,
                  ),
                  decoration: BoxDecoration(
                    color: isNamed ? context.cardBg : Colors.transparent,
                    borderRadius: BorderRadius.circular(100.r),
                    border: Border.all(
                      color: isNamed
                          ? context.accentPrimary.withValues(alpha: 0.3)
                          : context.cardBorder,
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 18.w,
                        height: 18.w,
                        decoration: BoxDecoration(
                          color: isNamed
                              ? context.oliveBadgeBg
                              : context.highSurface,
                          shape: BoxShape.circle,
                        ),
                        alignment: Alignment.center,
                        child: Text(
                          '${index + 1}',
                          style: AppTextStyles.semiBold12.copyWith(
                            fontSize: 10.sp,
                            color: isNamed
                                ? context.oliveBadgeText
                                : context.textSecondary,
                            height: 1.0,
                          ),
                        ),
                      ),
                      const AppSizedBox(width: 6),
                      Text(
                        label,
                        style: AppTextStyles.semiBold12.copyWith(
                          fontSize: 11.sp,
                          color: isNamed
                              ? context.textPrimary
                              : context.textSecondary,
                        ),
                      ),
                    ],
                  ),
                );
              }),
            ),
        ],
      ),
    );
  }
}
