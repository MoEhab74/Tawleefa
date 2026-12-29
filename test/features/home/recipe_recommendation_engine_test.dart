import 'package:flutter_test/flutter_test.dart';
import 'package:tadbirrah/core/shared/household/data/models/household_model.dart';
import 'package:tadbirrah/core/shared/household/data/models/ingredient_model.dart';
import 'package:tadbirrah/features/home/data/models/recipe_ingredient_model.dart';
import 'package:tadbirrah/features/home/data/models/recipe_model.dart';
import 'package:tadbirrah/features/home/data/services/recipe_recommendation_engine.dart';
import 'package:tadbirrah/features/kitchen/data/models/pantry_item_model.dart';

void main() {
  const engine = RecipeRecommendationEngine();
  final fixedNow = DateTime(2026, 5, 11, 12, 0); // Monday

  IngredientModel ing(
    String id,
    String name, {
    double price = 50,
    String unit = 'كجم',
  }) {
    return IngredientModel(
      id: id,
      nameAr: name,
      category: 'أساسيات',
      defaultUnit: unit,
      avgPricePerUnit: price,
    );
  }

  RecipeIngredientModel reqIng(
    String recipeId,
    IngredientModel ingredient, {
    double qty = 1,
    bool isOptional = false,
  }) {
    return RecipeIngredientModel(
      id: '${recipeId}_${ingredient.id}',
      recipeId: recipeId,
      ingredientId: ingredient.id,
      quantity: qty,
      unit: ingredient.defaultUnit,
      isOptional: isOptional,
      ingredient: ingredient,
    );
  }

  RecipeModel makeRecipe({
    required String id,
    required String name,
    required String category,
    required List<RecipeIngredientModel> ingredients,
    int prepMin = 10,
    int cookMin = 20,
    int baseServings = 4,
  }) {
    return RecipeModel(
      id: id,
      nameAr: name,
      category: category,
      prepTimeMin: prepMin,
      cookTimeMin: cookMin,
      baseServings: baseServings,
      ingredients: ingredients,
    );
  }

  PantryItemModel pantry(
    IngredientModel ingredient, {
    double qty = 1,
    DateTime? expiryDate,
  }) {
    return PantryItemModel(
      id: 'p_${ingredient.id}',
      householdId: 'h1',
      ingredientId: ingredient.id,
      quantity: qty,
      unit: ingredient.defaultUnit,
      expiryDate: expiryDate,
      ingredient: ingredient,
    );
  }

  const baseHousehold = HouseholdModel(
    id: 'h1',
    familySize: 4,
    dailyBudget: 150,
  );

  group('Hybrid RecipeRecommendationEngine', () {
    test('hard-filters disliked required ingredients but allows optional ones',
        () {
      final okra = ing('okra', 'بامية', price: 40);
      final chicken = ing('chicken', 'فراخ', price: 100);

      final r1 = makeRecipe(
        id: 'r1',
        name: 'طاجن بامية',
        category: 'طواجن',
        ingredients: [reqIng('r1', okra)],
      );
      final r2 = makeRecipe(
        id: 'r2',
        name: 'فراخ مشوية',
        category: 'فراخ',
        ingredients: [
          reqIng('r2', chicken),
          reqIng('r2', okra, isOptional: true),
        ],
      );

      final result = engine.recommend(
        allRecipes: [r1, r2],
        household: baseHousehold.copyWith(dislikedIngredientIds: ['okra']),
        pantryItems: const [],
        now: fixedNow,
      );

      expect(result.map((e) => e.recipe.id), ['r2']);
    });

    test('soft budget (+20%) includes slightly over-budget recipe with badge',
        () {
      final cheapIng = ing('i1', 'عدس', price: 80);
      final slightOverIng = ing('i2', 'فراخ', price: 165); // +15 EGP (10% over)
      final wayOverIng = ing('i3', 'لحمة', price: 240); // +90 EGP (60% over)

      final rCheap = makeRecipe(
        id: 'r_cheap',
        name: 'شوربة عدس',
        category: 'اقتصادي',
        ingredients: [reqIng('r_cheap', cheapIng)],
      );
      final rSlight = makeRecipe(
        id: 'r_slight',
        name: 'صينية فراخ',
        category: 'فراخ',
        ingredients: [reqIng('r_slight', slightOverIng)],
      );
      final rWayOver = makeRecipe(
        id: 'r_over',
        name: 'طاجن لحمة',
        category: 'لحوم',
        ingredients: [reqIng('r_over', wayOverIng)],
      );

      final result = engine.recommend(
        allRecipes: [rCheap, rSlight, rWayOver],
        household: baseHousehold,
        pantryItems: const [],
        now: fixedNow,
      );

      expect(result.map((e) => e.recipe.id), containsAll(['r_cheap', 'r_slight']));
      expect(result.map((e) => e.recipe.id), isNot(contains('r_over')));

      final slightModel = result.firstWhere((e) => e.recipe.id == 'r_slight');
      expect(slightModel.budgetStatus, BudgetStatus.slightlyOverBudget);
      expect(slightModel.overBudgetAmountEgp, 15);
      expect(
        slightModel.reasons
            .any((r) => r.type == RecommendationReasonType.slightlyOverBudget),
        isTrue,
      );
    });

    test('fractional pantry coverage gives partial credit instead of 0%', () {
      final rice = ing('rice', 'أرز', price: 40);
      final recipe = makeRecipe(
        id: 'r1',
        name: 'أرز بالشعرية',
        category: 'اقتصادي',
        ingredients: [reqIng('r1', rice, qty: 2)],
      );

      final result = engine.recommend(
        allRecipes: [recipe],
        household: baseHousehold,
        pantryItems: [pantry(rice, qty: 1)], // 50% of needed quantity
        now: fixedNow,
      );

      expect(result.first.availableCount, 0);
      expect(result.first.matchPercent, 50);
      expect(result.first.missingCostEgp, 40);
    });

    test('recency time-decay penalizes yesterday much harder than 6 days ago',
        () {
      final a = ing('a', 'مكون أ', price: 60);
      final b = ing('b', 'مكون ب', price: 60);
      final c = ing('c', 'مكون ج', price: 60);

      final rYesterday = makeRecipe(
        id: 'r_yest',
        name: 'أكلة إمبارح',
        category: 'اقتصادي',
        ingredients: [reqIng('r_yest', a)],
      );
      final rSixDays = makeRecipe(
        id: 'r_6d',
        name: 'أكلة من 6 أيام',
        category: 'شعبي',
        ingredients: [reqIng('r_6d', b)],
      );
      final rFresh = makeRecipe(
        id: 'r_fresh',
        name: 'أكلة جديدة',
        category: 'سريع',
        ingredients: [reqIng('r_fresh', c)],
      );

      final result = engine.recommend(
        allRecipes: [rYesterday, rSixDays, rFresh],
        household: baseHousehold,
        pantryItems: const [],
        mealHistory: [
          MealLogSummary(
            recipeId: 'r_yest',
            cookedAt: fixedNow.subtract(const Duration(days: 1)),
          ),
          MealLogSummary(
            recipeId: 'r_6d',
            cookedAt: fixedNow.subtract(const Duration(days: 6)),
          ),
        ],
        enableDiversity: false,
        now: fixedNow,
      );

      expect(result.map((e) => e.recipe.id).toList(),
          ['r_fresh', 'r_6d', 'r_yest']);
    });

    test('content-based taste profile boosts favorites and loved categories',
        () {
      final a = ing('a', 'مكرونة', price: 50);
      final b = ing('b', 'فول', price: 50);

      final rFav = makeRecipe(
        id: 'r_fav',
        name: 'مكرونة بشاميل',
        category: 'طواجن',
        ingredients: [reqIng('r_fav', a)],
      );
      final rOther = makeRecipe(
        id: 'r_other',
        name: 'فول بالزيت',
        category: 'شعبي',
        ingredients: [reqIng('r_other', b)],
      );

      final result = engine.recommend(
        allRecipes: [rOther, rFav],
        household: baseHousehold,
        pantryItems: const [],
        favoriteRecipeIds: {'r_fav'},
        enableDiversity: false,
        now: fixedNow,
      );

      expect(result.first.recipe.id, 'r_fav');
      expect(
        result.first.reasons
            .any((r) => r.type == RecommendationReasonType.familyFavorite),
        isTrue,
      );
    });

    test('mood switching prioritizes quick meals in quick mood', () {
      final a = ing('a', 'بيض', price: 50);
      final b = ing('b', 'بطاطس', price: 50);

      final rFast = makeRecipe(
        id: 'r_fast',
        name: 'شكشوكة',
        category: 'سريع',
        prepMin: 5,
        cookMin: 15,
        ingredients: [reqIng('r_fast', a)],
      );
      final rSlow = makeRecipe(
        id: 'r_slow',
        name: 'محشي ورق عنب',
        category: 'طواجن',
        prepMin: 40,
        cookMin: 50,
        ingredients: [reqIng('r_slow', b)],
      );

      final result = engine.recommend(
        allRecipes: [rSlow, rFast],
        household: baseHousehold,
        pantryItems: const [],
        mood: RecommendationMood.quick,
        enableDiversity: false,
        now: fixedNow,
      );

      expect(result.first.recipe.id, 'r_fast');
    });

    test('diversity reranker avoids clustering 3 identical categories in top 3',
        () {
      final i1 = ing('i1', 'مكون 1', price: 50);
      final i2 = ing('i2', 'مكون 2', price: 50);
      final i3 = ing('i3', 'مكون 3', price: 50);
      final i4 = ing('i4', 'مكون 4', price: 55);
      final i5 = ing('i5', 'مكون 5', price: 55);

      final recipes = [
        makeRecipe(id: 'c1', name: 'فراخ 1', category: 'فراخ', ingredients: [reqIng('c1', i1)]),
        makeRecipe(id: 'c2', name: 'فراخ 2', category: 'فراخ', ingredients: [reqIng('c2', i2)]),
        makeRecipe(id: 'c3', name: 'فراخ 3', category: 'فراخ', ingredients: [reqIng('c3', i3)]),
        makeRecipe(id: 'e1', name: 'اقتصادي 1', category: 'اقتصادي', ingredients: [reqIng('e1', i4)]),
        makeRecipe(id: 's1', name: 'سريع 1', category: 'سريع', ingredients: [reqIng('s1', i5)]),
      ];

      final result = engine.recommend(
        allRecipes: recipes,
        household: baseHousehold.copyWith(preferredCategories: ['فراخ']),
        pantryItems: const [],
        enableDiversity: true,
        now: fixedNow,
      );

      final top3Categories = result.take(3).map((e) => e.recipe.category).toSet();
      expect(top3Categories.length, greaterThanOrEqualTo(2));
    });

    test('expiring-today item gets higher urgency rescue priority than 3 days',
        () {
      final todayIng = ing('today', 'طماطم', price: 40);
      final laterIng = ing('later', 'خيار', price: 40);

      final rToday = makeRecipe(
        id: 'r_today',
        name: 'صلصة طماطم',
        category: 'اقتصادي',
        ingredients: [reqIng('r_today', todayIng)],
      );
      final rLater = makeRecipe(
        id: 'r_later',
        name: 'سلطة خيار',
        category: 'سريع',
        ingredients: [reqIng('r_later', laterIng)],
      );

      final result = engine.recommend(
        allRecipes: [rLater, rToday],
        household: baseHousehold,
        pantryItems: [
          pantry(todayIng, expiryDate: fixedNow),
          pantry(laterIng, expiryDate: fixedNow.add(const Duration(days: 3))),
        ],
        enableDiversity: false,
        now: fixedNow,
      );

      expect(result.first.recipe.id, 'r_today');
    });

    test('skipped and recently shown recipes drop below fresh alternatives',
        () {
      final i1 = ing('i1', 'مكون 1', price: 50);
      final i2 = ing('i2', 'مكون 2', price: 50);
      final i3 = ing('i3', 'مكون 3', price: 50);

      final r1 = makeRecipe(id: 'r1', name: 'وصفة 1', category: 'اقتصادي', ingredients: [reqIng('r1', i1)]);
      final r2 = makeRecipe(id: 'r2', name: 'وصفة 2', category: 'فراخ', ingredients: [reqIng('r2', i2)]);
      final r3 = makeRecipe(id: 'r3', name: 'وصفة 3', category: 'سريع', ingredients: [reqIng('r3', i3)]);

      final result = engine.recommend(
        allRecipes: [r1, r2, r3],
        household: baseHousehold,
        pantryItems: const [],
        skippedRecipeIds: {'r1'},
        recentlyShownRecipeIds: {'r2'},
        shuffleSeed: 1,
        enableDiversity: false,
        now: fixedNow,
      );

      expect(result.first.recipe.id, 'r3');
      expect(result.last.recipe.id, 'r1');
    });
  });
}
