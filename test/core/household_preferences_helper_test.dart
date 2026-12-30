import 'package:flutter_test/flutter_test.dart';
import 'package:tadbirrah/core/shared/household/data/models/ingredient_model.dart';
import 'package:tadbirrah/core/shared/household/utils/household_preferences_helper.dart';

void main() {
  IngredientModel ing(String id, String name, String category) {
    return IngredientModel(
      id: id,
      nameAr: name,
      category: category,
      defaultUnit: 'كيلو',
      avgPricePerUnit: 50,
    );
  }

  final sampleCatalog = [
    ing('salt', 'ملح', 'توابل'),
    ing('pepper', 'فلفل أسود', 'توابل'),
    ing('cumin', 'كمون', 'توابل'),
    ing('oil', 'زيت نباتي', 'زيوت وصلصات'),
    ing('vinegar', 'خل أبيض', 'زيوت وصلصات'),
    ing('onion', 'بصل أحمر', 'خضار'),
    ing('rice', 'أرز مصري', 'أساسيات وبقوليات'),
    ing('flour', 'دقيق أبيض', 'أساسيات وبقوليات'),
    ing('bamia', 'بامية', 'خضار'),
    ing('qolqas', 'قلقاس', 'خضار'),
    ing('eggplant', 'باذنجان رومي', 'خضار'),
    ing('spinach', 'سبانخ', 'خضار'),
    ing('tilapia', 'سمك بلطي', 'أسماك'),
    ing('shrimp', 'جمبري وسط', 'أسماك'),
    ing('liver', 'كبدة بلدي شرائح', 'لحوم'),
    ing('brain', 'مخ بلدي', 'لحوم'),
    ing('gizzards', 'قوانص فراخ', 'دواجن'),
    ing('chili', 'فلفل حامي', 'خضار'),
    ing('shatta', 'شطة', 'توابل'),
  ];

  group('HouseholdPreferencesHelper', () {
    test('adapts budget presets to family size and preserves custom value', () {
      expect(
        HouseholdPreferencesHelper.budgetPresetsForFamilySize(2),
        [75, 100, 150, 200, 250],
      );
      expect(
        HouseholdPreferencesHelper.budgetPresetsForFamilySize(4),
        [100, 150, 200, 250, 300, 400],
      );
      expect(
        HouseholdPreferencesHelper.budgetPresetsForFamilySize(7),
        [150, 200, 250, 300, 400, 500],
      );
      expect(
        HouseholdPreferencesHelper.budgetPresetsForFamilySize(
          7,
          currentBudget: 100,
        ),
        [100, 150, 200, 250, 300, 400, 500],
      );
    });

    test('curated disliked preview excludes staples like salt & flour', () {
      final preview = HouseholdPreferencesHelper.pickCuratedDislikedPreview(
        sampleCatalog,
        limit: 8,
      );
      final ids = preview.map((e) => e.id).toSet();
      expect(ids, containsAll(['bamia', 'qolqas', 'tilapia', 'shrimp', 'liver']));
      expect(ids, isNot(contains('salt')));
      expect(ids, isNot(contains('flour')));
      expect(ids, isNot(contains('oil')));
    });

    test('builds Seafood, Haresh, and Spicy quick-exclude groups accurately',
        () {
      final groups = HouseholdPreferencesHelper.dislikedGroupsFor(sampleCatalog);
      final byId = {for (final g in groups) g.id: g};

      expect(byId['seafood']?.ingredientIds, containsAll(['tilapia', 'shrimp']));
      expect(
        byId['haresh']?.ingredientIds,
        containsAll(['liver', 'brain', 'gizzards']),
      );
      expect(byId['spicy']?.ingredientIds, containsAll(['chili', 'shatta']));
    });

    test('picks starter staples and prechecks only universal essentials', () {
      final staples =
          HouseholdPreferencesHelper.pickStarterStaples(sampleCatalog);
      final prechecked =
          HouseholdPreferencesHelper.defaultPrecheckedStapleIds(staples);

      expect(staples.map((e) => e.id), containsAll(['salt', 'oil', 'rice']));
      expect(prechecked, containsAll(['salt', 'pepper', 'cumin', 'oil']));
      expect(prechecked, isNot(contains('rice')));
    });
  });
}
