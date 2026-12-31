import 'package:tadbirrah/core/functions/normalize_arabic.dart';
import 'package:tadbirrah/core/localization/locale_keys.dart';
import 'package:tadbirrah/core/shared/household/data/models/ingredient_model.dart';

/// Quick dietary-exclusion group mapped to existing `disliked_ingredient_ids`
/// (zero database schema changes required).
class DislikedIngredientGroup {
  final String id;
  final String labelKey;
  final List<String> ingredientIds;

  const DislikedIngredientGroup({
    required this.id,
    required this.labelKey,
    required this.ingredientIds,
  });

  bool isFullySelected(Set<String> selectedIds) =>
      ingredientIds.isNotEmpty &&
      ingredientIds.every((id) => selectedIds.contains(id));

  int selectedCount(Set<String> selectedIds) =>
      ingredientIds.where((id) => selectedIds.contains(id)).length;
}

/// Single source of truth for household budget presets, curated disliked
/// previews, dietary exclusion groups, and kitchen starter staples.
class HouseholdPreferencesHelper {
  HouseholdPreferencesHelper._();

  /// Complete budget ladder shared across Home, Setup, and Family screens.
  static const List<int> allBudgetPresets = [
    75,
    100,
    150,
    200,
    250,
    300,
    400,
    500,
  ];

  /// Returns practical daily lunch budget presets adapted to [familySize],
  /// always keeping [currentBudget] visible if it falls outside the default slice.
  static List<int> budgetPresetsForFamilySize(
    int familySize, {
    int? currentBudget,
  }) {
    final List<int> base;
    if (familySize <= 2) {
      base = const [75, 100, 150, 200, 250];
    } else if (familySize <= 5) {
      base = const [100, 150, 200, 250, 300, 400];
    } else {
      base = const [150, 200, 250, 300, 400, 500];
    }

    if (currentBudget != null &&
        currentBudget > 0 &&
        !base.contains(currentBudget)) {
      return [...base, currentBudget]..sort();
    }
    return base;
  }

  /// Polarizing Egyptian ingredients people genuinely exclude, shown as
  /// curated preview chips in Household Setup instead of random catalog items.
  static const List<String> _curatedDislikedNames = [
    'بامية',
    'قلقاس',
    'باذنجان رومي',
    'سبانخ',
    'كبدة بلدي شرائح',
    'سمك بلطي',
    'جمبري وسط',
    'مشروم طازج',
    'رنجة مدخنة',
    'فلفل حامي',
  ];

  static List<IngredientModel> pickCuratedDislikedPreview(
    List<IngredientModel> allIngredients, {
    int limit = 8,
  }) {
    if (allIngredients.isEmpty) return const [];
    final byName = {for (final ing in allIngredients) ing.nameAr.trim(): ing};
    final result = <IngredientModel>[];
    final seenIds = <String>{};

    for (final name in _curatedDislikedNames) {
      final match = byName[name];
      if (match != null && seenIds.add(match.id)) {
        result.add(match);
        if (result.length >= limit) return result;
      }
    }

    // Safe fallback if catalog names ever change
    for (final ing in allIngredients) {
      if (result.length >= limit) break;
      if (ing.category == 'توابل' ||
          ing.category == 'زيوت وصلصات' ||
          ing.category == 'أساسيات وبقوليات') {
        continue;
      }
      if (seenIds.add(ing.id)) {
        result.add(ing);
      }
    }
    return result;
  }

  static const List<String> _hareshKeywords = [
    'كبدة',
    'مخ بلدي',
    'عكاوي',
    'سجق',
    'ممبار',
    'كوارع',
    'كرشة',
    'فشة',
    'كلاوي',
    'طحال',
  ];

  static const List<String> _spicyKeywords = [
    'فلفل حامي',
    'فلفل حار',
    'شطة',
    'هالبينو',
  ];

  /// Matches [keyword] on Arabic word boundaries (allowing an optional leading
  /// "ال" definite article) after Arabic normalization, preventing substring
  /// collisions like "شطة" matching inside "قشطة بلدي".
  static bool _matchesKeyword(String rawName, String keyword) {
    final normalizedName = normalizeArabic(rawName);
    final normalizedKeyword = normalizeArabic(keyword);
    if (normalizedName.isEmpty || normalizedKeyword.isEmpty) return false;

    final escaped = RegExp.escape(normalizedKeyword);
    final pattern = RegExp(
      '(?:^|[\\s()\\-/,،])(?:ال)?$escaped(?=\$|[\\s()\\-/,،])',
    );
    return pattern.hasMatch(normalizedName);
  }

  /// Three real Egyptian dietary exclusion shortcuts (no dangerous "exclude all
  /// vegetables/staples" toggles that could empty the catalog).
  static List<DislikedIngredientGroup> dislikedGroupsFor(
    List<IngredientModel> allIngredients,
  ) {
    if (allIngredients.isEmpty) return const [];

    final seafoodIds = <String>[];
    final hareshIds = <String>[];
    final spicyIds = <String>[];

    for (final ing in allIngredients) {
      if (ing.category == 'أسماك') {
        seafoodIds.add(ing.id);
      }
      // Egyptian "أكل حرش" covers red-meat offal & street meats (category == 'لحوم'),
      // keeping poultry items like "كبدة فراخ" and "قوانص فراخ" strictly in poultry.
      if (ing.category == 'لحوم' &&
          !_matchesKeyword(ing.nameAr, 'فراخ') &&
          !_matchesKeyword(ing.nameAr, 'دجاج') &&
          _hareshKeywords.any((kw) => _matchesKeyword(ing.nameAr, kw))) {
        hareshIds.add(ing.id);
      }
      if (_spicyKeywords.any((kw) => _matchesKeyword(ing.nameAr, kw))) {
        spicyIds.add(ing.id);
      }
    }

    return [
      if (seafoodIds.isNotEmpty)
        DislikedIngredientGroup(
          id: 'seafood',
          labelKey: LocaleKeys.setupGroupSeafood,
          ingredientIds: seafoodIds,
        ),
      if (hareshIds.isNotEmpty)
        DislikedIngredientGroup(
          id: 'haresh',
          labelKey: LocaleKeys.setupGroupHaresh,
          ingredientIds: hareshIds,
        ),
      if (spicyIds.isNotEmpty)
        DislikedIngredientGroup(
          id: 'spicy',
          labelKey: LocaleKeys.setupGroupSpicy,
          ingredientIds: spicyIds,
        ),
    ];
  }

  /// Everyday Egyptian pantry staples (dry spices, oils, basics — never
  /// short-lived perishables that could create false-positive matches).
  static const List<String> _starterStapleNames = [
    'ملح',
    'فلفل أسود',
    'كمون',
    'كزبرة ناشفة',
    'زيت نباتي',
    'سمنة',
    'خل أبيض',
    'بصل أحمر',
    'ثوم',
    'أرز مصري',
    'مكرونة قلم',
    'صلصة طماطم',
  ];

  /// Subset pre-checked by default in the Kitchen Starter Staples sheet
  /// (things nearly every Egyptian kitchen keeps on hand continuously).
  static const Set<String> _defaultPrecheckedStapleNames = {
    'ملح',
    'فلفل أسود',
    'كمون',
    'زيت نباتي',
    'خل أبيض',
    'بصل أحمر',
  };

  static List<IngredientModel> pickStarterStaples(
    List<IngredientModel> allIngredients,
  ) {
    if (allIngredients.isEmpty) return const [];
    final byName = {for (final ing in allIngredients) ing.nameAr.trim(): ing};
    final staples = <IngredientModel>[];
    for (final name in _starterStapleNames) {
      final match = byName[name];
      if (match != null) staples.add(match);
    }
    return staples;
  }

  static Set<String> defaultPrecheckedStapleIds(
    List<IngredientModel> starterStaples,
  ) {
    return starterStaples
        .where((s) => _defaultPrecheckedStapleNames.contains(s.nameAr.trim()))
        .map((s) => s.id)
        .toSet();
  }

  /// Maps an ingredient catalog category to the default Egyptian storage spot.
  static String defaultStorageLocationForCategory(String category) {
    switch (category) {
      case 'دواجن':
      case 'لحوم':
      case 'أسماك':
        return 'الفريزر';
      case 'خضار':
      case 'ألبان وبيض':
        return 'درج الثلاجة';
      case 'أساسيات وبقوليات':
      case 'زيوت وصلصات':
      case 'توابل':
      case 'مخبوزات':
        return 'دولاب الخزين';
      default:
        return 'المطبخ';
    }
  }
}
