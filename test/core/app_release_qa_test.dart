import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:tadbirrah/core/functions/normalize_arabic.dart';
import 'package:tadbirrah/core/shared/household/utils/household_preferences_helper.dart';
import 'package:tadbirrah/features/home/data/models/recipe_model.dart';
import 'package:tadbirrah/features/home/data/models/recommended_recipe_model.dart';
import 'package:tadbirrah/features/home/data/services/active_suggestions_store.dart';
import 'package:tadbirrah/features/home/data/services/recipe_recommendation_engine.dart';
import 'package:tadbirrah/features/shopping_list/data/models/shopping_item_model.dart';

Map<String, String> _flattenJson(Map<String, dynamic> map, [String prefix = '']) {
  final out = <String, String>{};
  for (final entry in map.entries) {
    final key = prefix.isEmpty ? entry.key : '$prefix.${entry.key}';
    if (entry.value is Map<String, dynamic>) {
      out.addAll(_flattenJson(entry.value as Map<String, dynamic>, key));
    } else {
      out[key] = entry.value.toString();
    }
  }
  return out;
}

Set<String> _extractPlaceholders(String value) {
  return RegExp(r'\{([a-zA-Z0-9_]+)\}')
      .allMatches(value)
      .map((m) => m.group(1)!)
      .toSet();
}

void main() {
  group('Release QA: Localization Parity & Placeholders', () {
    test('ar.json, en.json, and LocaleKeys have 100% key and placeholder parity',
        () {
      final arRaw = File('assets/localization/ar.json')
          .readAsStringSync(encoding: utf8);
      final enRaw = File('assets/localization/en.json')
          .readAsStringSync(encoding: utf8);
      final localeKeysSource = File('lib/core/localization/locale_keys.dart')
          .readAsStringSync(encoding: utf8);

      final arMap = _flattenJson(jsonDecode(arRaw) as Map<String, dynamic>);
      final enMap = _flattenJson(jsonDecode(enRaw) as Map<String, dynamic>);
      final codeKeys = RegExp(r"static const \w+\s*=\s*'([^']+)'")
          .allMatches(localeKeysSource)
          .map((m) => m.group(1)!)
          .toList();

      expect(codeKeys.toSet().length, codeKeys.length,
          reason: 'Duplicate LocaleKeys constant value detected');
      expect(arMap.keys.toSet(), enMap.keys.toSet(),
          reason: 'ar.json and en.json key sets must match identically');

      for (final key in codeKeys) {
        expect(arMap.containsKey(key), isTrue,
            reason: 'Missing key "$key" in ar.json');
        expect(enMap.containsKey(key), isTrue,
            reason: 'Missing key "$key" in en.json');
        expect(arMap[key]!.trim(), isNotEmpty,
            reason: 'Empty value for "$key" in ar.json');
        expect(enMap[key]!.trim(), isNotEmpty,
            reason: 'Empty value for "$key" in en.json');

        final arVars = _extractPlaceholders(arMap[key]!);
        final enVars = _extractPlaceholders(enMap[key]!);
        expect(arVars, enVars,
            reason: 'Placeholder mismatch for "$key": AR=$arVars vs EN=$enVars');
      }
    });
  });

  group('Release QA: Core Feature Logic', () {
    test('ActiveSuggestionsStore syncs Home <-> Family Voting bidirectionally',
        () async {
      final store = ActiveSuggestionsStore();
      expect(store.current.hasSuggestions, isFalse);
      expect(store.requestShuffle(), isFalse);

      final sample = [
        const RecommendedRecipeModel(
          recipe: RecipeModel(id: 'r1', nameAr: 'كشري', category: 'شعبي'),
          availableCount: 3,
          totalRequiredCount: 4,
          matchPercent: 75,
          missingCostEgp: 20,
        ),
        const RecommendedRecipeModel(
          recipe: RecipeModel(id: 'r2', nameAr: 'فراخ مشوية', category: 'فراخ'),
          availableCount: 2,
          totalRequiredCount: 5,
          matchPercent: 40,
          missingCostEgp: 90,
        ),
      ];

      final events = <ActiveSuggestionsSnapshot>[];
      final sub = store.stream.listen(events.add);

      store.publish(
        visibleSuggestions: sample,
        totalEligibleCount: 12,
        mealType: MealType.dinner,
        mood: RecommendationMood.quick,
      );

      await Future<void>.delayed(Duration.zero);
      expect(store.current.hasSuggestions, isTrue);
      expect(store.current.visibleSuggestions.map((e) => e.recipe.id),
          ['r1', 'r2']);
      expect(store.current.mealType, MealType.dinner);
      expect(store.current.mood, RecommendationMood.quick);
      expect(events.length, 1);

      int shuffleCalls = 0;
      final shuffleSub = store.onShuffleRequested.listen((_) => shuffleCalls++);
      expect(store.requestShuffle(), isTrue);
      await Future<void>.delayed(Duration.zero);
      expect(shuffleCalls, 1);

      store.clear();
      await Future<void>.delayed(Duration.zero);
      expect(store.current.hasSuggestions, isFalse);

      await sub.cancel();
      await shuffleSub.cancel();
    });

    test('Arabic search normalization matches hamzas, taa marbuta, and ya', () {
      expect(normalizeArabic('أرز مصري'), normalizeArabic('ارز مصري'));
      expect(normalizeArabic('إسبرسو'), normalizeArabic('اسبرسو'));
      expect(normalizeArabic('بطاطس مهروسة'), normalizeArabic('بطاطس مهروسه'));
      expect(normalizeArabic('كبدة إسكندراني'), contains(normalizeArabic('اسكندراني')));
    });

    test('all 9 Egyptian ingredient categories map to sensible storage locations',
        () {
      expect(
        HouseholdPreferencesHelper.defaultStorageLocationForCategory('دواجن'),
        'الفريزر',
      );
      expect(
        HouseholdPreferencesHelper.defaultStorageLocationForCategory('لحوم'),
        'الفريزر',
      );
      expect(
        HouseholdPreferencesHelper.defaultStorageLocationForCategory('أسماك'),
        'الفريزر',
      );
      expect(
        HouseholdPreferencesHelper.defaultStorageLocationForCategory('خضار'),
        'درج الثلاجة',
      );
      expect(
        HouseholdPreferencesHelper.defaultStorageLocationForCategory('ألبان وبيض'),
        'درج الثلاجة',
      );
      expect(
        HouseholdPreferencesHelper.defaultStorageLocationForCategory('مخبوزات'),
        'دولاب الخزين',
      );
      expect(
        HouseholdPreferencesHelper.defaultStorageLocationForCategory('توابل'),
        'دولاب الخزين',
      );
      expect(
        HouseholdPreferencesHelper.defaultStorageLocationForCategory('زيوت وصلصات'),
        'دولاب الخزين',
      );
      expect(
        HouseholdPreferencesHelper.defaultStorageLocationForCategory(
            'أساسيات وبقوليات'),
        'دولاب الخزين',
      );
    });

    test('ShoppingItemModel formats tiny kilo quantities in grams cleanly', () {
      const spiceItem = ShoppingItemModel(
        ingredientId: 'ing_cumin',
        nameAr: 'كمون',
        category: 'توابل',
        quantity: 0.015,
        unit: 'كيلو',
        estimatedCostEgp: 5,
      );
      expect(spiceItem.formattedQuantity, '15 جم');
      expect(spiceItem.estimatedCostEgp, 5);
    });
  });
}
