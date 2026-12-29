import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:tadbirrah/core/localization/locale_keys.dart';
import 'package:tadbirrah/core/theme/styles/app_colors.dart';
import 'package:tadbirrah/core/theme/styles/app_text_styles.dart';
import 'package:tadbirrah/core/theme/styles/theme_extensions.dart';
import 'package:tadbirrah/core/widgets/app_sized_box.dart';

class FamilyVotingStatusCard extends StatelessWidget {
  const FamilyVotingStatusCard({
    super.key,
    required this.votedCount,
    required this.totalVoters,
    this.memberNames = const [],
    this.leaderName,
  });

  final int votedCount;
  final int totalVoters;
  final List<String> memberNames;
  final String? leaderName;

  bool get _isComplete => totalVoters > 0 && votedCount >= totalVoters;

  String? _customNameAt(int index) {
    if (index < 0 || index >= memberNames.length) return null;
    final trimmed = memberNames[index].trim();
    return trimmed.isEmpty ? null : trimmed;
  }

  String _displayNameAt(int index) {
    return _customNameAt(index) ??
        LocaleKeys.familyMemberDefaultName.tr(
          namedArgs: {'number': '${index + 1}'},
        );
  }

  @override
  Widget build(BuildContext context) {
    final _ = context.locale;
    final clampedVoted = votedCount.clamp(0, totalVoters);
    final progress = totalVoters > 0 ? (clampedVoted / totalVoters) : 0.0;
    final currentCustomName = _isComplete ? null : _customNameAt(clampedVoted);
    final hasAnyCustomName = memberNames.any((n) => n.trim().isNotEmpty);

    final titleText = _isComplete
        ? LocaleKeys.familyVotingComplete.tr()
        : (currentCustomName != null
            ? LocaleKeys.familyVotingTurnNamed.tr(
                namedArgs: {'name': currentCustomName},
              )
            : LocaleKeys.familyVotingTurn.tr(
                namedArgs: {'turn': '${clampedVoted + 1}'},
              ));

    final subtitleText = _isComplete && leaderName != null
        ? LocaleKeys.familyVotingWinnerPrefix.tr(
            namedArgs: {'meal': leaderName!},
          )
        : (currentCustomName != null
            ? LocaleKeys.familyVotingPassPhoneNamed.tr(
                namedArgs: {'name': currentCustomName},
              )
            : LocaleKeys.familyVotingPassPhone.tr());

    return Container(
      padding: EdgeInsetsDirectional.symmetric(horizontal: 14.w, vertical: 14.h),
      decoration: BoxDecoration(
        color: context.cardBg,
        borderRadius: BorderRadius.circular(20.r),
        border: Border.all(
          color: context.cardBorder,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 40.w,
                height: 40.w,
                decoration: BoxDecoration(
                  color: context.highSurface,
                  borderRadius: BorderRadius.circular(12.r),
                ),
                child: Center(
                  child: HugeIcon(
                    icon: HugeIcons.strokeRoundedUserGroup03,
                    size: 20.sp,
                    color: context.accentPrimary,
                  ),
                ),
              ),
              const AppSizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      titleText,
                      style: AppTextStyles.semiBold14.copyWith(
                        color: context.textPrimary,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const AppSizedBox(height: 3),
                    Text(
                      subtitleText,
                      style: AppTextStyles.regular12.copyWith(
                        color: context.textSecondary,
                        height: 1.4,
                      ),
                    ),
                  ],
                ),
              ),
              const AppSizedBox(width: 12),
              SizedBox(
                width: 56.w,
                height: 56.w,
                child: Stack(
                  fit: StackFit.expand,
                  alignment: Alignment.center,
                  children: [
                    CircularProgressIndicator(
                      value: progress.clamp(0.0, 1.0),
                      strokeWidth: 4.5.w,
                      strokeCap: StrokeCap.round,
                      backgroundColor: context.highSurface,
                      valueColor: AlwaysStoppedAnimation<Color>(
                        context.isDarkMode
                            ? AppColors.tertiaryFixedDim
                            : AppColors.tertiary,
                      ),
                    ),
                    Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          '$clampedVoted/$totalVoters',
                          style: AppTextStyles.semiBold12.copyWith(
                            color: context.isDarkMode
                                ? AppColors.tertiaryFixedDim
                                : AppColors.tertiary,
                            fontWeight: FontWeight.w700,
                            height: 1.1,
                          ),
                        ),
                        Text(
                          LocaleKeys.familyVotedLabel.tr(),
                          style: AppTextStyles.regular12.copyWith(
                            fontSize: 10.sp,
                            color: context.textSecondary,
                            height: 1.1,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (totalVoters > 0 && hasAnyCustomName) ...[
            const AppSizedBox(height: 12),
            Divider(color: context.subtleDivider, height: 1),
            const AppSizedBox(height: 10),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: List.generate(totalVoters, (index) {
                  final hasVoted = index < clampedVoted;
                  final isCurrent = !_isComplete && index == clampedVoted;
                  final name = _displayNameAt(index);

                  final bgColor = hasVoted
                      ? context.oliveBadgeBg
                      : isCurrent
                          ? AppColors.primary.withValues(alpha: 0.14)
                          : context.softSurface;
                  final borderColor = hasVoted
                      ? (context.isDarkMode
                              ? AppColors.tertiaryFixedDim
                              : AppColors.tertiary)
                          .withValues(alpha: 0.35)
                      : isCurrent
                          ? context.accentPrimary
                          : context.cardBorder;
                  final textColor = hasVoted
                      ? context.oliveBadgeText
                      : isCurrent
                          ? context.accentPrimary
                          : context.textSecondary;

                  return Padding(
                    padding: EdgeInsetsDirectional.only(
                      end: index == totalVoters - 1 ? 0 : 6.w,
                    ),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 200),
                      padding: EdgeInsetsDirectional.symmetric(
                        horizontal: 10.w,
                        vertical: 5.h,
                      ),
                      decoration: BoxDecoration(
                        color: bgColor,
                        borderRadius: BorderRadius.circular(100.r),
                        border: Border.all(
                          color: borderColor,
                          width: isCurrent ? 1.4 : 1,
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (hasVoted) ...[
                            Icon(
                              Icons.check_rounded,
                              size: 13.sp,
                              color: textColor,
                            ),
                            const AppSizedBox(width: 4),
                          ] else if (isCurrent) ...[
                            Container(
                              width: 6.w,
                              height: 6.w,
                              decoration: BoxDecoration(
                                color: context.accentPrimary,
                                shape: BoxShape.circle,
                              ),
                            ),
                            const AppSizedBox(width: 5),
                          ],
                          Text(
                            name,
                            style: AppTextStyles.semiBold12.copyWith(
                              fontSize: 11.sp,
                              color: textColor,
                              fontWeight: isCurrent || hasVoted
                                  ? FontWeight.w700
                                  : FontWeight.w500,
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                }),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
