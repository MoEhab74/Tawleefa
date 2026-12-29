import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:tadbirrah/core/localization/locale_keys.dart';
import 'package:tadbirrah/core/theme/styles/app_colors.dart';
import 'package:tadbirrah/core/theme/styles/app_text_styles.dart';
import 'package:tadbirrah/core/theme/styles/theme_extensions.dart';
import 'package:tadbirrah/core/widgets/app_buttom.dart';
import 'package:tadbirrah/core/widgets/app_sized_box.dart';
import 'package:tadbirrah/core/widgets/app_text_field_widget.dart';

class FamilyBasicsCard extends StatelessWidget {
  const FamilyBasicsCard({
    super.key,
    required this.householdName,
    required this.familySize,
    required this.memberNames,
    required this.dailyBudget,
    required this.onHouseholdNameChanged,
    required this.onFamilySizeChanged,
    required this.onMemberNamesChanged,
    required this.onBudgetChanged,
  });

  final String householdName;
  final int familySize;
  final List<String> memberNames;
  final int dailyBudget;
  final ValueChanged<String> onHouseholdNameChanged;
  final ValueChanged<int> onFamilySizeChanged;
  final ValueChanged<List<String>> onMemberNamesChanged;
  final ValueChanged<int> onBudgetChanged;

  static const List<int> _budgetPresets = [100, 150, 200, 300];

  Future<void> _showEditNameSheet(BuildContext context) async {
    final newName = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      useRootNavigator: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _EditHouseholdNameSheet(initialName: householdName),
    );

    if (newName != null && newName.isNotEmpty && newName != householdName) {
      onHouseholdNameChanged(newName);
    }
  }

  Future<void> _showEditMemberNamesSheet(BuildContext context) async {
    final updated = await showModalBottomSheet<List<String>>(
      context: context,
      isScrollControlled: true,
      useRootNavigator: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _EditMemberNamesSheet(
        familySize: familySize,
        initialNames: memberNames,
      ),
    );

    if (updated != null) {
      onMemberNamesChanged(updated);
    }
  }

  @override
  Widget build(BuildContext context) {
    final _ = context.locale;
    return Container(
      padding: EdgeInsetsDirectional.all(16.r),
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
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                LocaleKeys.familyBasicsTitle.tr(),
                style: AppTextStyles.semiBold14.copyWith(
                  color: context.textPrimary,
                  fontWeight: FontWeight.w700,
                ),
              ),
              Text(
                LocaleKeys.familyQuickEdit.tr(),
                style: AppTextStyles.semiBold12.copyWith(
                  color: context.accentPrimary,
                ),
              ),
            ],
          ),
          const AppSizedBox(height: 16),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      LocaleKeys.familyHouseholdName.tr(),
                      style: AppTextStyles.regular12.copyWith(
                        fontSize: 11.sp,
                        color: context.textSecondary,
                      ),
                    ),
                    const AppSizedBox(height: 2),
                    Text(
                      householdName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTextStyles.semiBold14.copyWith(
                        color: context.textPrimary,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
              const AppSizedBox(width: 10),
              InkWell(
                onTap: () => _showEditNameSheet(context),
                borderRadius: BorderRadius.circular(10.r),
                child: Container(
                  padding: EdgeInsetsDirectional.symmetric(
                    horizontal: 10.w,
                    vertical: 6.h,
                  ),
                  decoration: BoxDecoration(
                    color: context.softSurface,
                    borderRadius: BorderRadius.circular(10.r),
                    border: Border.all(
                      color: context.cardBorder,
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.edit_rounded,
                        size: 14.sp,
                        color: context.accentPrimary,
                      ),
                      const AppSizedBox(width: 4),
                      Text(
                        LocaleKeys.familyEdit.tr(),
                        style: AppTextStyles.semiBold12.copyWith(
                          color: context.accentPrimary,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const AppSizedBox(height: 14),
          Divider(
            color: context.subtleDivider,
            height: 1,
          ),
          const AppSizedBox(height: 14),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      LocaleKeys.familySize.tr(),
                      style: AppTextStyles.semiBold14.copyWith(
                        fontSize: 13.sp,
                        color: context.textPrimary,
                      ),
                    ),
                    const AppSizedBox(height: 2),
                    Text(
                      LocaleKeys.familySizeHint.tr(),
                      style: AppTextStyles.regular12.copyWith(
                        fontSize: 11.sp,
                        color: context.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                padding: EdgeInsetsDirectional.symmetric(
                  horizontal: 6.w,
                  vertical: 4.h,
                ),
                decoration: BoxDecoration(
                  color: context.softSurface,
                  borderRadius: BorderRadius.circular(12.r),
                  border: Border.all(
                    color: context.cardBorder,
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _StepperButton(
                      label: '+',
                      isPrimary: true,
                      onTap: () =>
                          onFamilySizeChanged((familySize + 1).clamp(1, 12)),
                    ),
                    SizedBox(
                      width: 72.w,
                      child: Text(
                        LocaleKeys.familyMembersCount.tr(
                          namedArgs: {'count': '$familySize'},
                        ),
                        textAlign: TextAlign.center,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTextStyles.semiBold14.copyWith(
                          fontSize: 13.sp,
                          color: context.textPrimary,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    _StepperButton(
                      label: '−',
                      isPrimary: false,
                      onTap: () =>
                          onFamilySizeChanged((familySize - 1).clamp(1, 12)),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const AppSizedBox(height: 12),
          // Member Names Row + Chips
          Container(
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
                      onTap: () => _showEditMemberNamesSheet(context),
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
                    onTap: () => _showEditMemberNamesSheet(context),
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
          ),
          const AppSizedBox(height: 14),
          Divider(
            color: context.subtleDivider,
            height: 1,
          ),
          const AppSizedBox(height: 14),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                LocaleKeys.familyDailyBudget.tr(),
                style: AppTextStyles.semiBold14.copyWith(
                  fontSize: 13.sp,
                  color: context.textPrimary,
                ),
              ),
              Text(
                LocaleKeys.familyEgpAmount.tr(
                  namedArgs: {'amount': '$dailyBudget'},
                ),
                style: AppTextStyles.semiBold14.copyWith(
                  color: context.accentPrimary,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          const AppSizedBox(height: 10),
          Row(
            children: List.generate(_budgetPresets.length, (index) {
              final preset = _budgetPresets[index];
              final isSelected = preset == dailyBudget;
              return Expanded(
                child: Padding(
                  padding: EdgeInsetsDirectional.only(
                    end: index == _budgetPresets.length - 1 ? 0 : 6.w,
                  ),
                  child: InkWell(
                    onTap: () => onBudgetChanged(preset),
                    borderRadius: BorderRadius.circular(12.r),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 180),
                      padding: EdgeInsets.symmetric(vertical: 7.h),
                      decoration: BoxDecoration(
                        color: isSelected
                            ? AppColors.primary
                            : context.softSurface,
                        borderRadius: BorderRadius.circular(12.r),
                        border: isSelected
                            ? null
                            : Border.all(
                                color: context.cardBorder,
                              ),
                      ),
                      child: Text(
                        '$preset',
                        textAlign: TextAlign.center,
                        style: AppTextStyles.semiBold12.copyWith(
                          color: isSelected
                              ? AppColors.onPrimary
                              : context.textSecondary,
                          fontWeight:
                              isSelected ? FontWeight.w700 : FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                ),
              );
            }),
          ),
        ],
      ),
    );
  }
}

class _StepperButton extends StatelessWidget {
  const _StepperButton({
    required this.label,
    required this.isPrimary,
    required this.onTap,
  });

  final String label;
  final bool isPrimary;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8.r),
      child: Container(
        width: 28.w,
        height: 28.w,
        decoration: BoxDecoration(
          color: isPrimary ? AppColors.primary : context.cardBg,
          borderRadius: BorderRadius.circular(8.r),
          border: isPrimary
              ? null
              : Border.all(
                  color: context.cardBorder,
                ),
        ),
        child: Center(
          child: Text(
            label,
            style: AppTextStyles.semiBold14.copyWith(
              color: isPrimary ? AppColors.onPrimary : context.textPrimary,
              fontWeight: FontWeight.w700,
              height: 1.0,
            ),
          ),
        ),
      ),
    );
  }
}

class _EditHouseholdNameSheet extends StatefulWidget {
  const _EditHouseholdNameSheet({required this.initialName});

  final String initialName;

  @override
  State<_EditHouseholdNameSheet> createState() =>
      _EditHouseholdNameSheetState();
}

class _EditHouseholdNameSheetState extends State<_EditHouseholdNameSheet> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialName);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    return Container(
      padding: EdgeInsetsDirectional.fromSTEB(
        20.w,
        14.h,
        20.w,
        bottomInset + 24.h,
      ),
      decoration: BoxDecoration(
        color: context.cardBg,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24.r)),
      ),
      child: SafeArea(
        top: false,
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 40.w,
                  height: 4.h,
                  decoration: BoxDecoration(
                    color: context.cardBorder,
                    borderRadius: BorderRadius.circular(999),
                  ),
                ),
              ),
              const AppSizedBox(height: 16),
              Text(
                LocaleKeys.familyEditNameTitle.tr(),
                style: AppTextStyles.semiBold16.copyWith(
                  color: context.textPrimary,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const AppSizedBox(height: 14),
              AppTextFormField(
                controller: _controller,
                hintText: LocaleKeys.familyEditNameHint.tr(),
                prefixIcon: Icon(
                  Icons.home_rounded,
                  color: context.accentPrimary,
                  size: 20.sp,
                ),
                validator: (value) {
                  final trimmed = value?.trim() ?? '';
                  if (trimmed.isEmpty) {
                    return LocaleKeys.familyEditNameEmptyError.tr();
                  }
                  return null;
                },
              ),
              const AppSizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: AppButton(
                      text: LocaleKeys.familyCancel.tr(),
                      height: 46.h,
                      fontSize: 13.sp,
                      backgroundColor: context.softSurface,
                      textColor: context.textSecondary,
                      borderColor: context.cardBorder,
                      onPressed: () => Navigator.of(context).pop(),
                    ),
                  ),
                  const AppSizedBox(width: 10),
                  Expanded(
                    flex: 2,
                    child: AppButton(
                      text: LocaleKeys.familySaveChanges.tr(),
                      height: 46.h,
                      fontSize: 13.sp,
                      onPressed: () {
                        if (!_formKey.currentState!.validate()) return;
                        Navigator.of(context).pop(_controller.text.trim());
                      },
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _EditMemberNamesSheet extends StatefulWidget {
  const _EditMemberNamesSheet({
    required this.familySize,
    required this.initialNames,
  });

  final int familySize;
  final List<String> initialNames;

  @override
  State<_EditMemberNamesSheet> createState() => _EditMemberNamesSheetState();
}

class _EditMemberNamesSheetState extends State<_EditMemberNamesSheet> {
  late final List<TextEditingController> _controllers;

  @override
  void initState() {
    super.initState();
    _controllers = List.generate(
      widget.familySize,
      (i) => TextEditingController(
        text: i < widget.initialNames.length ? widget.initialNames[i] : '',
      ),
    );
  }

  @override
  void dispose() {
    for (final c in _controllers) {
      c.dispose();
    }
    super.dispose();
  }

  void _fillQuickName(String name) {
    if (_controllers.any((c) => c.text.trim() == name)) return;
    final emptyIndex = _controllers.indexWhere((c) => c.text.trim().isEmpty);
    if (emptyIndex == -1) return;
    _controllers[emptyIndex].text = name;
    _controllers[emptyIndex].selection = TextSelection.collapsed(
      offset: name.length,
    );
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    final maxSheetHeight = MediaQuery.sizeOf(context).height * 0.78;
    final quickNames = [
      LocaleKeys.setupQuickNameDad.tr(),
      LocaleKeys.setupQuickNameMom.tr(),
    ];

    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: maxSheetHeight),
      child: Container(
        padding: EdgeInsetsDirectional.fromSTEB(
          20.w,
          14.h,
          20.w,
          bottomInset + 20.h,
        ),
        decoration: BoxDecoration(
          color: context.cardBg,
          borderRadius: BorderRadius.vertical(top: Radius.circular(24.r)),
        ),
        child: SafeArea(
          top: false,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 40.w,
                  height: 4.h,
                  decoration: BoxDecoration(
                    color: context.cardBorder,
                    borderRadius: BorderRadius.circular(999),
                  ),
                ),
              ),
              const AppSizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          LocaleKeys.familyEditMembersTitle.tr(),
                          style: AppTextStyles.semiBold16.copyWith(
                            color: context.textPrimary,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const AppSizedBox(height: 3),
                        Text(
                          LocaleKeys.familyEditMembersSubtitle.tr(),
                          style: AppTextStyles.regular12.copyWith(
                            fontSize: 11.sp,
                            color: context.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  ListenableBuilder(
                    listenable: Listenable.merge(_controllers),
                    builder: (context, _) {
                      final entered =
                          _controllers.map((c) => c.text.trim()).toSet();
                      final hasEmpty =
                          _controllers.any((c) => c.text.trim().isEmpty);
                      if (!hasEmpty) return const SizedBox.shrink();
                      return Row(
                        mainAxisSize: MainAxisSize.min,
                        children: quickNames
                            .where((name) => !entered.contains(name))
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
                                      borderRadius:
                                          BorderRadius.circular(100.r),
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
                      );
                    },
                  ),
                ],
              ),
              const AppSizedBox(height: 14),
              Flexible(
                child: SingleChildScrollView(
                  child: Column(
                    children: List.generate(widget.familySize, (index) {
                      return Padding(
                        padding: EdgeInsets.only(
                          bottom: index == widget.familySize - 1 ? 0 : 10.h,
                        ),
                        child: AppTextFormField(
                          controller: _controllers[index],
                          hintText: LocaleKeys.setupMemberPlaceholder.tr(
                            namedArgs: {'number': '${index + 1}'},
                          ),
                          keyboardType: TextInputType.name,
                          prefixIcon: SizedBox(
                            width: 40.w,
                            child: Center(
                              child: Container(
                                width: 24.w,
                                height: 24.w,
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
                        ),
                      );
                    }),
                  ),
                ),
              ),
              const AppSizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: AppButton(
                      text: LocaleKeys.familyCancel.tr(),
                      height: 46.h,
                      fontSize: 13.sp,
                      backgroundColor: context.softSurface,
                      textColor: context.textSecondary,
                      borderColor: context.cardBorder,
                      onPressed: () => Navigator.of(context).pop(),
                    ),
                  ),
                  const AppSizedBox(width: 10),
                  Expanded(
                    flex: 2,
                    child: AppButton(
                      text: LocaleKeys.familySaveChanges.tr(),
                      height: 46.h,
                      fontSize: 13.sp,
                      onPressed: () {
                        final names =
                            _controllers.map((c) => c.text.trim()).toList();
                        Navigator.of(context).pop(names);
                      },
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
