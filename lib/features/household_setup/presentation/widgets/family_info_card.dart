import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:tadbirrah/core/localization/locale_keys.dart';
import 'package:tadbirrah/core/theme/styles/app_colors.dart';
import 'package:tadbirrah/core/theme/styles/app_text_styles.dart';
import 'package:tadbirrah/core/theme/styles/theme_extensions.dart';
import 'package:tadbirrah/core/widgets/app_sized_box.dart';
import 'package:tadbirrah/core/widgets/app_text_field_widget.dart';

class FamilyInfoCard extends StatefulWidget {
  const FamilyInfoCard({
    super.key,
    required this.nameController,
    required this.familySize,
    required this.memberNames,
    required this.onIncrement,
    required this.onDecrement,
    required this.onMemberNameChanged,
    this.onNameChanged,
  });

  final TextEditingController nameController;
  final int familySize;
  final List<String> memberNames;
  final VoidCallback onIncrement;
  final VoidCallback onDecrement;
  final void Function(int index, String name) onMemberNameChanged;
  final ValueChanged<String>? onNameChanged;

  @override
  State<FamilyInfoCard> createState() => _FamilyInfoCardState();
}

class _FamilyInfoCardState extends State<FamilyInfoCard> {
  final List<TextEditingController> _memberControllers = [];

  @override
  void initState() {
    super.initState();
    _syncControllers();
  }

  @override
  void didUpdateWidget(covariant FamilyInfoCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    _syncControllers();
  }

  void _syncControllers() {
    while (_memberControllers.length < widget.familySize) {
      final index = _memberControllers.length;
      final initial = index < widget.memberNames.length
          ? widget.memberNames[index]
          : '';
      _memberControllers.add(TextEditingController(text: initial));
    }
    while (_memberControllers.length > widget.familySize) {
      _memberControllers.removeLast().dispose();
    }
    for (var i = 0; i < _memberControllers.length; i++) {
      final desired = i < widget.memberNames.length ? widget.memberNames[i] : '';
      if (_memberControllers[i].text != desired) {
        _memberControllers[i].text = desired;
        _memberControllers[i].selection = TextSelection.collapsed(
          offset: desired.length,
        );
      }
    }
  }

  void _fillQuickName(String quickName) {
    // Avoid duplicates if already entered
    final alreadyExists = _memberControllers.any(
      (c) => c.text.trim() == quickName,
    );
    if (alreadyExists) return;

    final emptyIndex = _memberControllers.indexWhere(
      (c) => c.text.trim().isEmpty,
    );
    if (emptyIndex == -1) return;

    _memberControllers[emptyIndex].text = quickName;
    _memberControllers[emptyIndex].selection = TextSelection.collapsed(
      offset: quickName.length,
    );
    widget.onMemberNameChanged(emptyIndex, quickName);
  }

  @override
  void dispose() {
    for (final controller in _memberControllers) {
      controller.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final _ = context.locale;
    final quickNames = [
      LocaleKeys.setupQuickNameDad.tr(),
      LocaleKeys.setupQuickNameMom.tr(),
    ];
    final enteredNames =
        _memberControllers.map((c) => c.text.trim()).toSet();
    final hasEmptySlot =
        _memberControllers.any((c) => c.text.trim().isEmpty);

    return Container(
      width: double.infinity,
      padding: EdgeInsets.all(20.r),
      decoration: BoxDecoration(
        color: context.cardBg,
        borderRadius: BorderRadius.circular(24.r),
        border: Border.all(
          color: context.cardBorder,
          width: 1,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            LocaleKeys.setupHouseNameLabel.tr(),
            style: AppTextStyles.semiBold12.copyWith(
              color: context.textSecondary,
            ),
          ),
          const AppSizedBox(height: 8),
          AppTextFormField(
            controller: widget.nameController,
            hintText: LocaleKeys.setupHouseNameHint.tr(),
            keyboardType: TextInputType.name,
            onChanged: widget.onNameChanged,
          ),
          const AppSizedBox(height: 20),
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      LocaleKeys.familySize.tr(),
                      style: AppTextStyles.semiBold14.copyWith(
                        color: context.textPrimary,
                      ),
                    ),
                    const AppSizedBox(height: 4),
                    Text(
                      LocaleKeys.setupFamilySizeHint.tr(),
                      style: AppTextStyles.regular12.copyWith(
                        color: context.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              const AppSizedBox(width: 12),
              Container(
                padding: EdgeInsets.all(6.r),
                decoration: BoxDecoration(
                  color: context.softSurface,
                  borderRadius: BorderRadius.circular(16.r),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _StepperButton(
                      icon: Icons.add,
                      isPrimary: true,
                      onTap: widget.familySize < 12 ? widget.onIncrement : null,
                    ),
                    Padding(
                      padding: EdgeInsets.symmetric(horizontal: 12.w),
                      child: Text(
                        LocaleKeys.familyMembersCount.tr(
                          namedArgs: {'count': '${widget.familySize}'},
                        ),
                        style: AppTextStyles.semiBold14.copyWith(
                          color: context.textPrimary,
                        ),
                      ),
                    ),
                    _StepperButton(
                      icon: Icons.remove,
                      isPrimary: false,
                      onTap: widget.familySize > 1 ? widget.onDecrement : null,
                    ),
                  ],
                ),
              ),
            ],
          ),
          const AppSizedBox(height: 18),
          Divider(color: context.subtleDivider, height: 1),
          const AppSizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      LocaleKeys.setupMemberNamesTitle.tr(),
                      style: AppTextStyles.semiBold14.copyWith(
                        fontSize: 13.sp,
                        color: context.textPrimary,
                      ),
                    ),
                    const AppSizedBox(height: 2),
                    Text(
                      LocaleKeys.setupMemberNamesHint.tr(),
                      style: AppTextStyles.regular12.copyWith(
                        fontSize: 11.sp,
                        color: context.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              if (hasEmptySlot)
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: quickNames
                      .where((name) => !enteredNames.contains(name))
                      .map(
                        (name) => Padding(
                          padding: EdgeInsetsDirectional.only(start: 6.w),
                          child: InkWell(
                            onTap: () => _fillQuickName(name),
                            borderRadius: BorderRadius.circular(100.r),
                            child: Container(
                              padding: EdgeInsetsDirectional.symmetric(
                                horizontal: 10.w,
                                vertical: 5.h,
                              ),
                              decoration: BoxDecoration(
                                color: context.oliveBadgeBg,
                                borderRadius: BorderRadius.circular(100.r),
                              ),
                              child: Text(
                                '+ $name',
                                style: AppTextStyles.semiBold12.copyWith(
                                  fontSize: 11.sp,
                                  color: context.oliveBadgeText,
                                ),
                              ),
                            ),
                          ),
                        ),
                      )
                      .toList(),
                ),
            ],
          ),
          const AppSizedBox(height: 12),
          // 2-column compact grid of optional member name inputs
          for (var i = 0; i < widget.familySize; i += 2) ...[
            if (i > 0) const AppSizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: _MemberNameField(
                    index: i,
                    controller: _memberControllers[i],
                    onChanged: (value) => widget.onMemberNameChanged(i, value),
                  ),
                ),
                if (i + 1 < widget.familySize) ...[
                  const AppSizedBox(width: 10),
                  Expanded(
                    child: _MemberNameField(
                      index: i + 1,
                      controller: _memberControllers[i + 1],
                      onChanged: (value) =>
                          widget.onMemberNameChanged(i + 1, value),
                    ),
                  ),
                ] else
                  const Expanded(child: SizedBox.shrink()),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _MemberNameField extends StatelessWidget {
  const _MemberNameField({
    required this.index,
    required this.controller,
    required this.onChanged,
  });

  final int index;
  final TextEditingController controller;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    final hint = LocaleKeys.setupMemberPlaceholder.tr(
      namedArgs: {'number': '${index + 1}'},
    );
    return AppTextFormField(
      controller: controller,
      hintText: hint,
      keyboardType: TextInputType.name,
      onChanged: onChanged,
      prefixIcon: SizedBox(
        width: 36.w,
        child: Center(
          child: Container(
            width: 22.w,
            height: 22.w,
            decoration: BoxDecoration(
              color: context.softSurface,
              shape: BoxShape.circle,
              border: Border.all(color: context.cardBorder),
            ),
            alignment: Alignment.center,
            child: Text(
              '${index + 1}',
              style: AppTextStyles.semiBold12.copyWith(
                fontSize: 11.sp,
                color: context.accentPrimary,
                height: 1.0,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _StepperButton extends StatelessWidget {
  const _StepperButton({
    required this.icon,
    required this.isPrimary,
    this.onTap,
  });

  final IconData icon;
  final bool isPrimary;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final isDisabled = onTap == null;
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        width: 34.w,
        height: 34.w,
        decoration: BoxDecoration(
          color: isPrimary
              ? (isDisabled
                  ? AppColors.primary.withValues(alpha: 0.4)
                  : AppColors.primary)
              : context.cardBg,
          borderRadius: BorderRadius.circular(12.r),
          border: isPrimary
              ? null
              : Border.all(
                  color: context.cardBorder,
                ),
        ),
        child: Icon(
          icon,
          size: 18.sp,
          color: isPrimary
              ? AppColors.onPrimary
              : isDisabled
                  ? AppColors.outlineVariant
                  : context.accentPrimary,
        ),
      ),
    );
  }
}
