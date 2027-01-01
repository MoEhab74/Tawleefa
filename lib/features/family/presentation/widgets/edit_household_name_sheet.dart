import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:tadbirrah/core/localization/locale_keys.dart';
import 'package:tadbirrah/core/theme/styles/app_text_styles.dart';
import 'package:tadbirrah/core/theme/styles/theme_extensions.dart';
import 'package:tadbirrah/core/widgets/app_buttom.dart';
import 'package:tadbirrah/core/widgets/app_sized_box.dart';
import 'package:tadbirrah/core/widgets/app_text_field_widget.dart';

class EditHouseholdNameSheet extends StatefulWidget {
  const EditHouseholdNameSheet({super.key, required this.initialName});

  final String initialName;

  static Future<String?> show(
    BuildContext context, {
    required String initialName,
  }) {
    return showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      useRootNavigator: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (_) => EditHouseholdNameSheet(initialName: initialName),
    );
  }

  @override
  State<EditHouseholdNameSheet> createState() => _EditHouseholdNameSheetState();
}

class _EditHouseholdNameSheetState extends State<EditHouseholdNameSheet> {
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
