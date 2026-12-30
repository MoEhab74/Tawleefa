import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:tadbirrah/core/functions/animated_snack_bar.dart';
import 'package:tadbirrah/core/functions/pantry_unit_converter.dart';
import 'package:tadbirrah/core/localization/locale_keys.dart';
import 'package:tadbirrah/core/shared/household/data/models/ingredient_model.dart';
import 'package:tadbirrah/core/shared/household/utils/household_preferences_helper.dart';
import 'package:tadbirrah/core/theme/styles/app_colors.dart';
import 'package:tadbirrah/core/theme/styles/app_text_styles.dart';
import 'package:tadbirrah/core/theme/styles/theme_extensions.dart';
import 'package:tadbirrah/core/widgets/app_buttom.dart';
import 'package:tadbirrah/core/widgets/app_sized_box.dart';
import 'package:tadbirrah/features/kitchen/presentation/manager/cubit/kitchen_cubit.dart';

/// Quick-start bottom sheet shown from [KitchenEmptyState] so new households
/// can check off everyday Egyptian pantry staples in seconds without creating
/// false positives.
class KitchenStarterStaplesSheet extends StatefulWidget {
  const KitchenStarterStaplesSheet({
    super.key,
    required this.staples,
  });

  final List<IngredientModel> staples;

  static Future<void> show(BuildContext context) async {
    final cubit = context.read<KitchenCubit>();
    if (cubit.state.catalogIngredients.isEmpty) {
      await cubit.loadKitchenData();
    }
    if (!context.mounted) return;

    final staples = HouseholdPreferencesHelper.pickStarterStaples(
      cubit.state.catalogIngredients,
    );
    if (staples.isEmpty) return;

    final addedCount = await showModalBottomSheet<int>(
      context: context,
      isScrollControlled: true,
      useRootNavigator: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (_) => BlocProvider.value(
        value: cubit,
        child: KitchenStarterStaplesSheet(staples: staples),
      ),
    );

    if (addedCount != null && addedCount > 0 && context.mounted) {
      AppSnackBar.showSuccess(
        context,
        message: LocaleKeys.kitchenQuickStaplesSuccess.tr(
          namedArgs: {'count': '$addedCount'},
        ),
      );
    }
  }

  @override
  State<KitchenStarterStaplesSheet> createState() =>
      _KitchenStarterStaplesSheetState();
}

class _KitchenStarterStaplesSheetState
    extends State<KitchenStarterStaplesSheet> {
  late Set<String> _selectedIds;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    _selectedIds = HouseholdPreferencesHelper.defaultPrecheckedStapleIds(
      widget.staples,
    );
  }

  bool get _allSelected =>
      widget.staples.isNotEmpty && _selectedIds.length == widget.staples.length;

  void _toggleAll() {
    setState(() {
      if (_allSelected) {
        _selectedIds = {};
      } else {
        _selectedIds = widget.staples.map((e) => e.id).toSet();
      }
    });
  }

  void _toggleItem(String id) {
    setState(() {
      if (!_selectedIds.remove(id)) {
        _selectedIds.add(id);
      }
    });
  }

  Future<void> _submit() async {
    if (_selectedIds.isEmpty || _isSaving) return;
    setState(() => _isSaving = true);

    final cubit = context.read<KitchenCubit>();
    final chosen =
        widget.staples.where((s) => _selectedIds.contains(s.id)).toList();
    final addedCount = await cubit.addStarterStaples(chosen);

    if (!mounted) return;
    Navigator.of(context).pop(addedCount);
  }

  @override
  Widget build(BuildContext context) {
    final _ = context.locale;
    final bottomPadding = MediaQuery.paddingOf(context).bottom;

    return Container(
      decoration: BoxDecoration(
        color: context.scaffoldBg,
        borderRadius: BorderRadius.vertical(top: Radius.circular(28.r)),
      ),
      padding: EdgeInsetsDirectional.fromSTEB(
        20.w,
        12.h,
        20.w,
        bottomPadding + 20.h,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(
            child: Container(
              width: 44.w,
              height: 4.h,
              decoration: BoxDecoration(
                color: AppColors.outlineVariant,
                borderRadius: BorderRadius.circular(100.r),
              ),
            ),
          ),
          const AppSizedBox(height: 16),

          Row(
            children: [
              Expanded(
                child: Text(
                  LocaleKeys.kitchenQuickStaplesTitle.tr(),
                  style: AppTextStyles.semiBold18.copyWith(
                    color: context.textPrimary,
                  ),
                ),
              ),
              TextButton(
                onPressed: _toggleAll,
                style: TextButton.styleFrom(
                  padding: EdgeInsetsDirectional.symmetric(
                    horizontal: 10.w,
                    vertical: 4.h,
                  ),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                child: Text(
                  _allSelected
                      ? LocaleKeys.kitchenQuickStaplesClearAll.tr()
                      : LocaleKeys.kitchenQuickStaplesSelectAll.tr(),
                  style: AppTextStyles.semiBold12.copyWith(
                    color: context.accentPrimary,
                  ),
                ),
              ),
            ],
          ),
          const AppSizedBox(height: 4),
          Text(
            LocaleKeys.kitchenQuickStaplesSubtitle.tr(),
            style: AppTextStyles.regular12.copyWith(
              color: context.textSecondary,
              height: 1.45,
            ),
          ),
          const AppSizedBox(height: 16),

          Wrap(
            spacing: 8.w,
            runSpacing: 10.h,
            children: widget.staples.map((ing) {
              final isSelected = _selectedIds.contains(ing.id);
              final defaults = recommendedPantryDefaults(
                defaultUnit: ing.defaultUnit,
                category: ing.category,
                nameAr: ing.nameAr,
              );
              final qtyLabel = formatQuantityWithUnit(
                defaults.quantity,
                defaults.unit,
                category: ing.category,
              );

              return InkWell(
                onTap: () => _toggleItem(ing.id),
                borderRadius: BorderRadius.circular(100.r),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  padding: EdgeInsetsDirectional.symmetric(
                    horizontal: 13.w,
                    vertical: 9.h,
                  ),
                  decoration: BoxDecoration(
                    color: isSelected
                        ? AppColors.primary.withValues(alpha: 0.14)
                        : context.cardBg,
                    borderRadius: BorderRadius.circular(100.r),
                    border: Border.all(
                      color:
                          isSelected ? AppColors.primary : context.cardBorder,
                      width: isSelected ? 1.3 : 1,
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        isSelected
                            ? Icons.check_circle_rounded
                            : Icons.add_circle_outline_rounded,
                        size: 16.sp,
                        color: isSelected
                            ? AppColors.primary
                            : context.textSecondary,
                      ),
                      const AppSizedBox(width: 6),
                      Text(
                        '${ing.nameAr} • $qtyLabel',
                        style: AppTextStyles.semiBold12.copyWith(
                          color: isSelected
                              ? context.textPrimary
                              : context.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
              );
            }).toList(),
          ),
          const AppSizedBox(height: 22),

          AppButton(
            text: LocaleKeys.kitchenQuickStaplesAddBtn.tr(
              namedArgs: {'count': '${_selectedIds.length}'},
            ),
            height: 50,
            isLoading: _isSaving,
            onPressed: _selectedIds.isEmpty ? null : _submit,
          ),
        ],
      ),
    );
  }
}
