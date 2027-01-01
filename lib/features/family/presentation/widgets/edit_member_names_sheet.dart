import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:tadbirrah/core/localization/locale_keys.dart';
import 'package:tadbirrah/core/theme/styles/app_text_styles.dart';
import 'package:tadbirrah/core/theme/styles/theme_extensions.dart';
import 'package:tadbirrah/core/widgets/app_buttom.dart';
import 'package:tadbirrah/core/widgets/app_sized_box.dart';
import 'package:tadbirrah/core/widgets/app_text_field_widget.dart';

class EditMemberNamesSheet extends StatefulWidget {
  const EditMemberNamesSheet({
    super.key,
    required this.familySize,
    required this.initialNames,
  });

  final int familySize;
  final List<String> initialNames;

  static Future<List<String>?> show(
    BuildContext context, {
    required int familySize,
    required List<String> initialNames,
  }) {
    return showModalBottomSheet<List<String>>(
      context: context,
      isScrollControlled: true,
      useRootNavigator: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (_) => EditMemberNamesSheet(
        familySize: familySize,
        initialNames: initialNames,
      ),
    );
  }

  @override
  State<EditMemberNamesSheet> createState() => _EditMemberNamesSheetState();
}

class _EditMemberNamesSheetState extends State<EditMemberNamesSheet> {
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
