import 'package:tadbirrah/features/home/data/models/recipe_ingredient_model.dart';
import 'package:tadbirrah/features/kitchen/data/models/pantry_item_model.dart';

/// Represents a planned deduction for a single pantry item after cooking.
/// When [newQuantity] is `null`, the item was depleted and should be deleted.
class PantryDeductionPlanItem {
  final String pantryItemId;
  final double? newQuantity;

  const PantryDeductionPlanItem({
    required this.pantryItemId,
    required this.newQuantity,
  });

  bool get shouldDelete => newQuantity == null;
}

/// Converts [quantity] from [fromUnit] into [toUnit] for common Egyptian
/// metric kitchen units (`جم`/`جرام` <-> `كيلو`/`كجم`, `مل`/`مللي` <-> `لتر`).
/// Returns [quantity] unchanged if units already match or are incompatible.
double convertPantryQuantity(
  double quantity, {
  required String fromUnit,
  required String toUnit,
}) {
  final from = _canonicalUnit(fromUnit);
  final to = _canonicalUnit(toUnit);
  if (from == to) return quantity;

  if (from == 'g' && to == 'kg') return quantity / 1000.0;
  if (from == 'kg' && to == 'g') return quantity * 1000.0;
  if (from == 'ml' && to == 'l') return quantity / 1000.0;
  if (from == 'l' && to == 'ml') return quantity * 1000.0;

  return quantity;
}

/// Groups non-empty, non-expired pantry items by their catalog `ingredientId`.
Map<String, List<PantryItemModel>> groupPantryByIngredientId(
  List<PantryItemModel> pantryItems, {
  DateTime? referenceTime,
}) {
  final grouped = <String, List<PantryItemModel>>{};
  for (final item in pantryItems) {
    final id = item.ingredientId;
    if (id != null &&
        id.isNotEmpty &&
        item.quantity > 0 &&
        !item.isExpiredAt(referenceTime)) {
      grouped.putIfAbsent(id, () => []).add(item);
    }
  }
  return grouped;
}

/// Returns total available quantity of [ingredientId] converted into [targetUnit].
double availablePantryQuantity({
  required Map<String, List<PantryItemModel>> pantryByIngredient,
  required String ingredientId,
  required String targetUnit,
}) {
  final items = pantryByIngredient[ingredientId];
  if (items == null || items.isEmpty) return 0;

  double total = 0;
  for (final item in items) {
    total += convertPantryQuantity(
      item.quantity,
      fromUnit: item.unit,
      toUnit: targetUnit,
    );
  }
  return total;
}

double _depletionThresholdForUnit(String unit, double? override) {
  if (override != null) return override;
  final canonical = _canonicalUnit(unit);
  if (canonical == 'kg' || canonical == 'l') return 0.005; // 5g or 5ml
  if (canonical == 'g' || canonical == 'ml') return 1.0; // 1g or 1ml
  return 0.05; // discrete units (قطعة / علبة / باكو / حزمة)
}

double _roundRemainingForUnit(double value, String unit) {
  final canonical = _canonicalUnit(unit);
  if (canonical == 'kg' || canonical == 'l') {
    return double.parse(value.toStringAsFixed(3));
  }
  if (canonical == 'g' || canonical == 'ml') {
    return value.roundToDouble();
  }
  return double.parse(value.toStringAsFixed(2));
}

/// Computes which pantry items should be reduced or removed after cooking
/// [recipeIngredients] for [servings] (scaled from [baseServings]).
/// Handles metric unit conversion (`جم`<->`كيلو`, `مل`<->`لتر`) with
/// unit-aware depletion thresholds so small kilo/liter jars aren't wiped early.
List<PantryDeductionPlanItem> computePantryDeductions({
  required List<PantryItemModel> pantryItems,
  required List<RecipeIngredientModel> recipeIngredients,
  required int baseServings,
  required int servings,
  double? depletionThreshold,
  DateTime? referenceTime,
}) {
  final safeBase = baseServings > 0 ? baseServings : 4;
  final scaleFactor = servings / safeBase;
  if (scaleFactor <= 0 || pantryItems.isEmpty || recipeIngredients.isEmpty) {
    return const [];
  }

  final grouped = groupPantryByIngredientId(
    pantryItems,
    referenceTime: referenceTime,
  );
  final remainingById = <String, double>{
    for (final item in pantryItems) item.id: item.quantity,
  };
  final unitById = <String, String>{
    for (final item in pantryItems) item.id: item.unit,
  };
  final touchedIds = <String>[];

  for (final recipeIng in recipeIngredients) {
    final matchingItems = grouped[recipeIng.ingredientId];
    if (matchingItems == null || matchingItems.isEmpty) continue;

    double neededInRecipeUnit = recipeIng.quantity * scaleFactor;
    if (neededInRecipeUnit <= 0) continue;

    for (final pantryItem in matchingItems) {
      if (neededInRecipeUnit <= 0) break;
      final currentQty = remainingById[pantryItem.id] ?? 0;
      if (currentQty <= 0) continue;

      final threshold =
          _depletionThresholdForUnit(pantryItem.unit, depletionThreshold);
      final neededInPantryUnit = convertPantryQuantity(
        neededInRecipeUnit,
        fromUnit: recipeIng.unit,
        toUnit: pantryItem.unit,
      );

      if (!touchedIds.contains(pantryItem.id)) {
        touchedIds.add(pantryItem.id);
      }

      if (currentQty - neededInPantryUnit <= threshold) {
        final consumedInRecipeUnit = convertPantryQuantity(
          currentQty,
          fromUnit: pantryItem.unit,
          toUnit: recipeIng.unit,
        );
        neededInRecipeUnit -= consumedInRecipeUnit;
        remainingById[pantryItem.id] = 0;
      } else {
        final left = _roundRemainingForUnit(
          currentQty - neededInPantryUnit,
          pantryItem.unit,
        );
        remainingById[pantryItem.id] = left;
        neededInRecipeUnit = 0;
      }
    }
  }

  return touchedIds.map((id) {
    final left = remainingById[id] ?? 0;
    final threshold =
        _depletionThresholdForUnit(unitById[id] ?? '', depletionThreshold);
    return PantryDeductionPlanItem(
      pantryItemId: id,
      newQuantity: left <= threshold ? null : left,
    );
  }).toList();
}

String _canonicalUnit(String unit) {
  final normalized = unit.trim().toLowerCase();
  if (normalized == 'جم' || normalized == 'جرام' || normalized == 'g') {
    return 'g';
  }
  if (normalized == 'كيلو' || normalized == 'كجم' || normalized == 'kg') {
    return 'kg';
  }
  if (normalized == 'مل' || normalized == 'مللي' || normalized == 'ml') {
    return 'ml';
  }
  if (normalized == 'لتر' || normalized == 'l') {
    return 'l';
  }
  return normalized;
}

bool _isCleanQuarter(double value) {
  const quarters = [0.25, 0.5, 0.75];
  return quarters.any((q) => (value - q).abs() < 0.01);
}

/// Converts small metric quantities (`كيلو` -> `جم`, `لتر` -> `مل`) into
/// human-friendly Egyptian kitchen units. Spices (`توابل`) under 1 kg are
/// always shown in grams (`جم`).
({double quantity, String unit}) normalizeDisplayQuantity(
  double quantity,
  String unit, {
  String? category,
}) {
  final canonical = _canonicalUnit(unit);
  final isSpice = category == 'توابل';

  if (canonical == 'kg' && quantity > 0 && quantity < 1.0) {
    if (isSpice || quantity < 0.25 || !_isCleanQuarter(quantity)) {
      final grams = (quantity * 1000).round().clamp(1, 999999).toDouble();
      return (quantity: grams, unit: 'جم');
    }
  }

  if (canonical == 'l' && quantity > 0 && quantity < 1.0) {
    if (quantity < 0.25 || !_isCleanQuarter(quantity)) {
      final ml = (quantity * 1000).round().clamp(1, 999999).toDouble();
      return (quantity: ml, unit: 'مل');
    }
  }

  return (quantity: quantity, unit: unit);
}

/// Formats a quantity + unit cleanly for Egyptian recipes, shopping lists,
/// and pantry cards (e.g. `0.01 كيلو` -> `10 جم`, `0.04 لتر` -> `40 مل`,
/// `0.5 كيلو` -> `0.5 كيلو`). Never rounds a positive quantity down to `0`.
String formatQuantityWithUnit(
  double quantity,
  String unit, {
  String? category,
}) {
  final normalized = normalizeDisplayQuantity(
    quantity,
    unit,
    category: category,
  );
  final canonical = _canonicalUnit(normalized.unit);

  if (canonical == 'g' || canonical == 'ml') {
    final rounded = normalized.quantity > 0
        ? normalized.quantity.round().clamp(1, 9999999)
        : 0;
    return '$rounded ${normalized.unit}';
  }

  final roundedQuarter = (normalized.quantity * 4).round() / 4;
  String qtyStr;
  if (normalized.quantity > 0 && roundedQuarter == 0) {
    qtyStr = normalized.quantity
        .toStringAsFixed(2)
        .replaceFirst(RegExp(r'0+$'), '')
        .replaceFirst(RegExp(r'\.$'), '');
  } else if (roundedQuarter == roundedQuarter.roundToDouble()) {
    qtyStr = roundedQuarter.toInt().toString();
  } else {
    qtyStr = roundedQuarter.toString();
  }

  return '$qtyStr ${normalized.unit}';
}

const Set<String> _smallWeightKeywords = {
  'ثوم',
  'بسطرمة',
  'لانشون',
  'سلامي',
  'ببروني',
  'زيتون',
  'قشطة',
  'عسل',
  'طحينة',
  'جبنة',
  'زبدة',
  'سمسم',
  'مكسرات',
  'هالبينو',
  'مخلل',
  'طماطم شيري',
};

const Set<String> _smallLiquidKeywords = {
  'دبس رمان',
  'صويا صوص',
  'خل بلسميك',
};

const Set<String> _multiPieceKeywords = {
  'بيض',
  'عيش',
  'مرقة',
  'خرشوف',
};

bool _matchesAnyKeyword(String? nameAr, Set<String> keywords) {
  if (nameAr == null || nameAr.isEmpty) return false;
  for (final kw in keywords) {
    if (nameAr.contains(kw)) return true;
  }
  return false;
}

/// Picks a practical default pantry unit and starting quantity when adding
/// an ingredient to the user's kitchen (e.g. spices default to `100 جم`
/// instead of `1 كيلو`, whole veggies like broccoli/cabbage default to `1 قطعة`).
({String unit, double quantity}) recommendedPantryDefaults({
  required String defaultUnit,
  required String category,
  String? nameAr,
}) {
  final canonical = _canonicalUnit(defaultUnit);

  if (category == 'توابل' && canonical == 'kg') {
    return (unit: 'جم', quantity: nameAr == 'ملح' ? 500 : 100);
  }

  if (canonical == 'kg' && _matchesAnyKeyword(nameAr, _smallWeightKeywords)) {
    final isVerySmall = nameAr != null &&
        (nameAr.contains('بارميزان') || nameAr.contains('سمسم'));
    return (unit: 'جم', quantity: isVerySmall ? 100 : 250);
  }

  if (canonical == 'l' && _matchesAnyKeyword(nameAr, _smallLiquidKeywords)) {
    return (unit: 'مل', quantity: 250);
  }

  final resolvedUnit = defaultUnit.isNotEmpty ? defaultUnit : 'كيلو';
  if (resolvedUnit == 'قطعة') {
    if (_matchesAnyKeyword(nameAr, _multiPieceKeywords)) {
      return (unit: resolvedUnit, quantity: 6);
    }
    if (nameAr != null && nameAr.contains('حمام')) {
      return (unit: resolvedUnit, quantity: 2);
    }
    return (unit: resolvedUnit, quantity: 1);
  }
  if (canonical == 'g' || canonical == 'ml') {
    return (unit: resolvedUnit, quantity: 250);
  }
  return (unit: resolvedUnit, quantity: 1);
}

/// Practical +/- step size for pantry quantity adjustments.
double pantryStepForUnit(String unit, {String? category}) {
  final canonical = _canonicalUnit(unit);
  if (canonical == 'g') return category == 'توابل' ? 25 : 100;
  if (canonical == 'ml') return 50;
  if (unit == 'قطعة' || unit == 'علبة' || unit == 'حزمة' || unit == 'باكو') {
    return 1;
  }
  return 0.5;
}
