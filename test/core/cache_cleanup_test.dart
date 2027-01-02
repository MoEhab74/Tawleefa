import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tadbirrah/core/cache/cache_helper.dart';
import 'package:tadbirrah/core/database/app_database.dart';
import 'package:tadbirrah/core/services/notifications/notification_center_models.dart';
import 'package:tadbirrah/core/services/notifications/notification_scheduler_prefs.dart';
import 'package:tadbirrah/features/home/data/models/recipe_model.dart';
import 'package:tadbirrah/features/home/data/models/recommended_recipe_model.dart';
import 'package:tadbirrah/features/home/data/services/active_suggestions_store.dart';
import 'package:tadbirrah/features/home/data/services/recipe_recommendation_engine.dart';
import 'package:tadbirrah/features/shopping_list/data/models/shopping_item_model.dart';
import 'package:tadbirrah/features/shopping_list/data/repos/shopping_repo_impl.dart';

void main() {
  group('AppDatabase cache integrity & cleanup', () {
    late AppDatabase db;

    setUp(() {
      db = AppDatabase(NativeDatabase.memory());
    });

    tearDown(() async {
      await db.close();
    });

    test('replaceAllIngredients removes deleted remote ingredients atomically',
        () async {
      await db.replaceAllIngredients([
        CachedIngredientsCompanion.insert(
          id: 'ing-1',
          nameAr: 'طماطم',
          category: 'خضار',
          defaultUnit: 'كيلو',
          avgPricePerUnit: const Value(15),
        ),
        CachedIngredientsCompanion.insert(
          id: 'ing-deleted',
          nameAr: 'مكون محذوف',
          category: 'خضار',
          defaultUnit: 'كيلو',
          avgPricePerUnit: const Value(10),
        ),
      ]);

      expect((await db.getAllCachedIngredients()).length, 2);

      // Remote catalog now has only ing-1 (updated price) + ing-2.
      await db.replaceAllIngredients([
        CachedIngredientsCompanion.insert(
          id: 'ing-1',
          nameAr: 'طماطم',
          category: 'خضار',
          defaultUnit: 'كيلو',
          avgPricePerUnit: const Value(20),
        ),
        CachedIngredientsCompanion.insert(
          id: 'ing-2',
          nameAr: 'بصل',
          category: 'خضار',
          defaultUnit: 'كيلو',
          avgPricePerUnit: const Value(12),
        ),
      ]);

      final after = await db.getAllCachedIngredients();
      expect(after.map((e) => e.id).toSet(), {'ing-1', 'ing-2'});
      expect(
        after.firstWhere((e) => e.id == 'ing-1').avgPricePerUnit,
        20,
      );
    });

    test(
        'clearUserCache wipes user tables & syncQueue but keeps shared catalogs',
        () async {
      // Seed shared catalogs
      await db.replaceAllIngredients([
        CachedIngredientsCompanion.insert(
          id: 'ing-1',
          nameAr: 'طماطم',
          category: 'خضار',
          defaultUnit: 'كيلو',
        ),
      ]);
      await db.replaceAllCachedRecipes([
        CachedRecipesCompanion.insert(
          recipeId: 'rec-1',
          nameAr: 'كشري',
          recipeJson: '{"id":"rec-1","name_ar":"كشري"}',
        ),
      ]);

      // Seed user-specific tables
      await db.addOrUpdatePantryItem(
        CachedPantryItemsCompanion.insert(
          id: 'p-1',
          householdId: 'user-a',
          ingredientId: 'ing-1',
          quantity: 2,
          unit: 'كيلو',
          storageLocation: 'درج الثلاجة',
        ),
      );
      await db.upsertCachedFavorite(
        CachedFavoritesCompanion.insert(
          recipeId: 'rec-1',
          recipeJson: '{"id":"rec-1","name_ar":"كشري"}',
        ),
      );
      await db.upsertCachedHousehold(
        CachedHouseholdsCompanion.insert(
          id: 'user-a',
          householdJson: '{"id":"user-a","name":"بيت أحمد"}',
        ),
      );
      await db.enqueueSync(
        tableName: 'pantry_items',
        operation: 'upsert',
        recordId: 'p-1',
        payload: '{"id":"p-1"}',
      );

      // Logout cleanup
      await db.clearUserCache();

      // User tables must be empty
      expect(await db.getAllCachedPantryItems(), isEmpty);
      expect(await db.getAllCachedFavorites(), isEmpty);
      expect(await db.getCachedHousehold('user-a'), isNull);
      expect(await db.getPendingSyncItems(), isEmpty);
      expect(await db.hasPendingSyncForTable('pantry_items'), isFalse);

      // Shared catalogs must remain intact
      expect((await db.getAllCachedIngredients()).length, 1);
      expect((await db.getAllCachedRecipes()).length, 1);
    });
  });

  group('SharedPreferences & Session Store cleanup', () {
    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      await CacheHelper.init();
    });

    test('ShoppingRepoImpl.clearAll removes persisted items and resets count',
        () async {
      final repo = ShoppingRepoImpl();
      await repo.addOrMergeItems([
        const ShoppingItemModel(
          ingredientId: 'ing-1',
          nameAr: 'طماطم',
          category: 'خضار',
          quantity: 2,
          unit: 'كيلو',
          estimatedCostEgp: 30,
        ),
      ]);
      expect(repo.itemsCountNotifier.value, 1);

      await repo.clearAll();
      expect(repo.itemsCountNotifier.value, 0);
      final items = (await repo.getItems()).getOrElse(() => const []);
      expect(items, isEmpty);
    });

    test('NotificationSchedulerPrefs.clearAll wipes all notification keys',
        () async {
      const prefs = NotificationSchedulerPrefs();
      await prefs.saveDismissedKeys({'exp-1'});
      await prefs.saveSnoozedTodayItemIds('2027-01-02', {'p-1'});
      await prefs.saveCookedTodayMeals('2027-01-02', [
        const CookedMealEntry(
          recipeId: 'rec-1',
          recipeName: 'كشري',
          mealType: MealType.lunch,
        ),
      ]);

      expect(prefs.getDismissedKeys(), isNotEmpty);
      expect(prefs.getSnoozedTodayItemIds('2027-01-02'), isNotEmpty);
      expect(prefs.getCookedTodayMeals('2027-01-02'), isNotEmpty);

      await prefs.clearAll();

      expect(prefs.getDismissedKeys(), isEmpty);
      expect(prefs.getSnoozedTodayItemIds('2027-01-02'), isEmpty);
      expect(prefs.getCookedTodayMeals('2027-01-02'), isEmpty);
    });

    test('ActiveSuggestionsStore.clear resets snapshot and notifies listeners',
        () async {
      final store = ActiveSuggestionsStore();
      store.publish(
        visibleSuggestions: const [
          RecommendedRecipeModel(
            recipe: RecipeModel(id: 'r1', nameAr: 'كشري', category: 'شعبي'),
            availableCount: 3,
            totalRequiredCount: 3,
            matchPercent: 100,
            missingCostEgp: 0,
          ),
        ],
        totalEligibleCount: 1,
        mealType: MealType.lunch,
        mood: RecommendationMood.balanced,
      );
      expect(store.current.hasSuggestions, isTrue);

      store.clear();
      expect(store.current.hasSuggestions, isFalse);
      expect(store.current.visibleSuggestions, isEmpty);
    });
  });
}
