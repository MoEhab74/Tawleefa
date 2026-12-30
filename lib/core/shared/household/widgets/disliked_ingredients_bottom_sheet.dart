import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:tadbirrah/core/functions/normalize_arabic.dart';
import 'package:tadbirrah/core/localization/locale_keys.dart';
import 'package:tadbirrah/core/shared/household/data/models/ingredient_model.dart';
import 'package:tadbirrah/core/shared/household/utils/household_preferences_helper.dart';
import 'package:tadbirrah/core/theme/styles/app_colors.dart';
import 'package:tadbirrah/core/theme/styles/app_text_styles.dart';
import 'package:tadbirrah/core/theme/styles/theme_extensions.dart';
import 'package:tadbirrah/core/widgets/app_buttom.dart';
import 'package:tadbirrah/core/widgets/app_sized_box.dart';
import 'package:tadbirrah/core/widgets/app_text_field_widget.dart';

/// Unified, fully localized bottom sheet for picking disliked ingredients
/// (shared by both Household Setup and Family Profile screens).
///
/// Includes curated quick-exclusion groups (Seafood, Haresh, Spicy) and
/// Arabic-normalized search across both ingredient names and categories.
class DislikedIngredientsBottomSheet extends StatefulWidget {
  const DislikedIngredientsBottomSheet({
    super.key,
    required this.allIngredients,
    required this.initialSelectedIds,
    required this.confirmButtonText,
    this.onConfirm,
    this.onSelectionChanged,
  });

  final List<IngredientModel> allIngredients;
  final Set<String> initialSelectedIds;
  final String confirmButtonText;

  /// Called once with the final list when the user taps the bottom CTA.
  final ValueChanged<List<String>>? onConfirm;

  /// Optional live callback invoked on every toggle (useful for setup Cubit).
  final ValueChanged<Set<String>>? onSelectionChanged;

  static Future<void> show(
    BuildContext context, {
    required List<IngredientModel> allIngredients,
    required Set<String> initialSelectedIds,
    required String confirmButtonText,
    ValueChanged<List<String>>? onConfirm,
    ValueChanged<Set<String>>? onSelectionChanged,
    bool useRootNavigator = true,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useRootNavigator: useRootNavigator,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (_) => DislikedIngredientsBottomSheet(
        allIngredients: allIngredients,
        initialSelectedIds: initialSelectedIds,
        confirmButtonText: confirmButtonText,
        onConfirm: onConfirm,
        onSelectionChanged: onSelectionChanged,
      ),
    );
  }

  @override
  State<DislikedIngredientsBottomSheet> createState() =>
      _DislikedIngredientsBottomSheetState();
}

class _DislikedIngredientsBottomSheetState
    extends State<DislikedIngredientsBottomSheet> {
  final TextEditingController _searchController = TextEditingController();
  final ValueNotifier<String> _queryNotifier = ValueNotifier<String>('');
  late final ValueNotifier<Set<String>> _selectedIdsNotifier;
  late final List<DislikedIngredientGroup> _quickGroups;

  @override
  void initState() {
    super.initState();
    _selectedIdsNotifier = ValueNotifier<Set<String>>(
      Set<String>.from(widget.initialSelectedIds),
    );
    _quickGroups =
        HouseholdPreferencesHelper.dislikedGroupsFor(widget.allIngredients);
  }

  @override
  void dispose() {
    _searchController.dispose();
    _queryNotifier.dispose();
    _selectedIdsNotifier.dispose();
    super.dispose();
  }

  Map<String, List<IngredientModel>> _groupIngredients(String query) {
    final normalizedQuery = normalizeArabic(query);
    final filtered = normalizedQuery.isEmpty
        ? widget.allIngredients
        : widget.allIngredients.where((item) {
            final name = normalizeArabic(item.nameAr);
            final rawCat = normalizeArabic(item.category);
            final translatedCat =
                normalizeArabic(LocaleKeys.translateCategory(item.category));
            return name.contains(normalizedQuery) ||
                rawCat.contains(normalizedQuery) ||
                translatedCat.contains(normalizedQuery);
          }).toList();

    final grouped = <String, List<IngredientModel>>{};
    for (final item in filtered) {
      final key = item.category.trim().isEmpty ? 'أخرى' : item.category.trim();
      grouped.putIfAbsent(key, () => []).add(item);
    }
    return grouped;
  }

  void _updateSelection(Set<String> updated) {
    _selectedIdsNotifier.value = updated;
    widget.onSelectionChanged?.call(updated);
  }

  void _toggleIngredient(String id) {
    final updated = Set<String>.from(_selectedIdsNotifier.value);
    if (!updated.remove(id)) {
      updated.add(id);
    }
    _updateSelection(updated);
  }

  void _toggleGroup(DislikedIngredientGroup group) {
    final updated = Set<String>.from(_selectedIdsNotifier.value);
    if (group.isFullySelected(updated)) {
      updated.removeAll(group.ingredientIds);
    } else {
      updated.addAll(group.ingredientIds);
    }
    _updateSelection(updated);
  }

  @override
  Widget build(BuildContext context) {
    final _ = context.locale;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;
    final bottomPadding = MediaQuery.paddingOf(context).bottom;
    final errColor = isDark ? AppColors.errorContainer : AppColors.error;

    return Padding(
      padding: EdgeInsets.only(bottom: bottomInset),
      child: Container(
        height: 0.80.sh,
        decoration: BoxDecoration(
          color: isDark ? AppColors.backgroundDark : AppColors.surface,
          borderRadius: BorderRadius.vertical(top: Radius.circular(24.r)),
        ),
        child: Column(
          children: [
            const AppSizedBox(height: 12),
            // Drag Handle
            Container(
              width: 40.w,
              height: 4.h,
              decoration: BoxDecoration(
                color: AppColors.outlineVariant,
                borderRadius: BorderRadius.circular(100.r),
              ),
            ),
            const AppSizedBox(height: 16),

            // Header + Selected Count Badge
            Padding(
              padding: EdgeInsetsDirectional.symmetric(horizontal: 20.w),
              child: ValueListenableBuilder<Set<String>>(
                valueListenable: _selectedIdsNotifier,
                builder: (context, selectedIds, _) {
                  return Row(
                    children: [
                      Expanded(
                        child: Text(
                          LocaleKeys.familyDislikedTitle.tr(),
                          style: AppTextStyles.semiBold16.copyWith(
                            color: isDark
                                ? AppColors.textPrimaryDark
                                : AppColors.onSurface,
                          ),
                        ),
                      ),
                      if (selectedIds.isNotEmpty)
                        Container(
                          padding: EdgeInsetsDirectional.symmetric(
                            horizontal: 10.w,
                            vertical: 4.h,
                          ),
                          decoration: BoxDecoration(
                            color: isDark
                                ? AppColors.error.withValues(alpha: 0.28)
                                : AppColors.errorContainer
                                    .withValues(alpha: 0.7),
                            borderRadius: BorderRadius.circular(100.r),
                          ),
                          child: Text(
                            LocaleKeys.familySelectedCount.tr(
                              namedArgs: {'count': '${selectedIds.length}'},
                            ),
                            style: AppTextStyles.semiBold12.copyWith(
                              color: errColor,
                            ),
                          ),
                        ),
                    ],
                  );
                },
              ),
            ),
            const AppSizedBox(height: 14),

            // Search Input
            Padding(
              padding: EdgeInsetsDirectional.symmetric(horizontal: 20.w),
              child: ValueListenableBuilder<String>(
                valueListenable: _queryNotifier,
                builder: (context, query, _) {
                  return AppTextFormField(
                    controller: _searchController,
                    hintText: LocaleKeys.familySearchIngredientHint.tr(),
                    prefixIcon: Icon(
                      Icons.search_rounded,
                      size: 20.sp,
                      color: AppColors.onSurfaceVariant,
                    ),
                    suffixIcon: query.isNotEmpty
                        ? IconButton(
                            onPressed: () {
                              _searchController.clear();
                              _queryNotifier.value = '';
                            },
                            icon: Icon(
                              Icons.close_rounded,
                              size: 18.sp,
                              color: AppColors.onSurfaceVariant,
                            ),
                          )
                        : null,
                    onChanged: (value) => _queryNotifier.value = value,
                  );
                },
              ),
            ),
            const AppSizedBox(height: 12),

            // Smart Quick-Exclude Groups (Seafood, Haresh, Spicy)
            if (_quickGroups.isNotEmpty)
              ValueListenableBuilder<String>(
                valueListenable: _queryNotifier,
                builder: (context, query, _) {
                  if (query.trim().isNotEmpty) return const SizedBox.shrink();
                  return ValueListenableBuilder<Set<String>>(
                    valueListenable: _selectedIdsNotifier,
                    builder: (context, selectedIds, _) {
                      return Padding(
                        padding: EdgeInsetsDirectional.fromSTEB(
                          20.w,
                          0,
                          20.w,
                          12.h,
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text(
                              LocaleKeys.setupQuickExcludeGroupsTitle.tr(),
                              style: AppTextStyles.semiBold12.copyWith(
                                color: context.textSecondary,
                              ),
                            ),
                            const AppSizedBox(height: 8),
                            Wrap(
                              spacing: 8.w,
                              runSpacing: 8.h,
                              children: _quickGroups.map((group) {
                                final isFull =
                                    group.isFullySelected(selectedIds);
                                final count = group.ingredientIds.length;
                                return InkWell(
                                  onTap: () => _toggleGroup(group),
                                  borderRadius: BorderRadius.circular(100.r),
                                  child: AnimatedContainer(
                                    duration: const Duration(milliseconds: 180),
                                    padding: EdgeInsetsDirectional.symmetric(
                                      horizontal: 12.w,
                                      vertical: 7.h,
                                    ),
                                    decoration: BoxDecoration(
                                      color: isFull
                                          ? (isDark
                                              ? AppColors.error
                                                  .withValues(alpha: 0.30)
                                              : AppColors.errorContainer
                                                  .withValues(alpha: 0.75))
                                          : context.softSurface,
                                      borderRadius:
                                          BorderRadius.circular(100.r),
                                      border: Border.all(
                                        color: isFull
                                            ? errColor.withValues(alpha: 0.65)
                                            : context.cardBorder,
                                      ),
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Icon(
                                          isFull
                                              ? Icons.check_circle_rounded
                                              : Icons.block_rounded,
                                          size: 14.sp,
                                          color: isFull
                                              ? errColor
                                              : context.textSecondary,
                                        ),
                                        const AppSizedBox(width: 6),
                                        Text(
                                          '${group.labelKey.tr()} ($count)',
                                          style:
                                              AppTextStyles.semiBold12.copyWith(
                                            color: isFull
                                                ? errColor
                                                : context.textPrimary,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                );
                              }).toList(),
                            ),
                          ],
                        ),
                      );
                    },
                  );
                },
              ),

            // Grouped Ingredients List
            Expanded(
              child: ValueListenableBuilder<String>(
                valueListenable: _queryNotifier,
                builder: (context, query, _) {
                  final grouped = _groupIngredients(query);
                  if (grouped.isEmpty) {
                    return Center(
                      child: Padding(
                        padding:
                            EdgeInsetsDirectional.symmetric(horizontal: 24.w),
                        child: Text(
                          LocaleKeys.familyNoMatchingIngredients.tr(),
                          textAlign: TextAlign.center,
                          style: AppTextStyles.regular14.copyWith(
                            color: AppColors.onSurfaceVariant,
                          ),
                        ),
                      ),
                    );
                  }

                  final entries = grouped.entries.toList();
                  return ValueListenableBuilder<Set<String>>(
                    valueListenable: _selectedIdsNotifier,
                    builder: (context, selectedIds, _) {
                      return ListView.separated(
                        padding: EdgeInsetsDirectional.fromSTEB(
                          20.w,
                          4.h,
                          20.w,
                          16.h,
                        ),
                        itemCount: entries.length,
                        separatorBuilder: (_, __) =>
                            const AppSizedBox(height: 16),
                        itemBuilder: (context, index) {
                          final entry = entries[index];
                          final categoryLabel =
                              LocaleKeys.translateCategory(entry.key);
                          return Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Text(
                                categoryLabel,
                                style: AppTextStyles.semiBold14.copyWith(
                                  color: AppColors.secondary,
                                ),
                              ),
                              const AppSizedBox(height: 8),
                              Wrap(
                                spacing: 8.w,
                                runSpacing: 8.h,
                                children: entry.value.map((ingredient) {
                                  final isSelected =
                                      selectedIds.contains(ingredient.id);
                                  return InkWell(
                                    onTap: () =>
                                        _toggleIngredient(ingredient.id),
                                    borderRadius: BorderRadius.circular(100.r),
                                    child: AnimatedContainer(
                                      duration:
                                          const Duration(milliseconds: 160),
                                      padding: EdgeInsetsDirectional.symmetric(
                                        horizontal: 13.w,
                                        vertical: 8.h,
                                      ),
                                      decoration: BoxDecoration(
                                        color: isSelected
                                            ? (isDark
                                                ? AppColors.error
                                                    .withValues(alpha: 0.28)
                                                : AppColors.errorContainer
                                                    .withValues(alpha: 0.65))
                                            : context.cardBg,
                                        borderRadius:
                                            BorderRadius.circular(100.r),
                                        border: Border.all(
                                          color: isSelected
                                              ? errColor.withValues(alpha: 0.55)
                                              : context.cardBorder,
                                        ),
                                      ),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Icon(
                                            isSelected
                                                ? Icons.close_rounded
                                                : Icons.add_rounded,
                                            size: 14.sp,
                                            color: isSelected
                                                ? errColor
                                                : context.textSecondary,
                                          ),
                                          const AppSizedBox(width: 5),
                                          Text(
                                            ingredient.nameAr,
                                            style: AppTextStyles.semiBold12
                                                .copyWith(
                                              color: isSelected
                                                  ? errColor
                                                  : context.textSecondary,
                                              fontWeight: isSelected
                                                  ? FontWeight.w700
                                                  : FontWeight.w500,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  );
                                }).toList(),
                              ),
                            ],
                          );
                        },
                      );
                    },
                  );
                },
              ),
            ),

            // Bottom CTA Button
            Padding(
              padding: EdgeInsetsDirectional.fromSTEB(
                20.w,
                10.h,
                20.w,
                16.h + bottomPadding,
              ),
              child: AppButton(
                text: widget.confirmButtonText,
                height: 50,
                onPressed: () {
                  final updatedIds = _selectedIdsNotifier.value.toList();
                  Navigator.of(context).pop();
                  widget.onConfirm?.call(updatedIds);
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}
