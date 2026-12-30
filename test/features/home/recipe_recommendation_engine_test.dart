import 'package:flutter_test/flutter_test.dart';
import 'package:tadbirrah/core/functions/pantry_unit_converter.dart';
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
    List<String> mealTypes = const ['lunch'],
    int prepMin = 10,
    int cookMin = 20,
    int baseServings = 4,
  }) {
    return RecipeModel(
      id: id,
      nameAr: name,
      category: category,
      mealTypes: mealTypes,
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

    test('expired pantry items are excluded from availability and deductions',
        () {
      final milk = ing('milk', 'حليب', price: 45);
      final recipe = makeRecipe(
        id: 'r_milk',
        name: 'أرز باللبن',
        category: 'اقتصادي',
        ingredients: [reqIng('r_milk', milk, qty: 1)],
      );
      final expiredMilk = pantry(
        milk,
        qty: 2,
        expiryDate: fixedNow.subtract(const Duration(days: 1)),
      );

      final result = engine.recommend(
        allRecipes: [recipe],
        household: baseHousehold,
        pantryItems: [expiredMilk],
        enableDiversity: false,
        now: fixedNow,
      );

      expect(result.length, 1);
      expect(result.first.availableCount, 0);
      expect(result.first.matchPercent, 0);
      expect(result.first.missingCostEgp, 45);
      expect(result.first.rescuedIngredientNames, isEmpty);

      final deductions = computePantryDeductions(
        pantryItems: [expiredMilk],
        recipeIngredients: recipe.ingredients,
        baseServings: recipe.baseServings,
        servings: 4,
        referenceTime: fixedNow,
      );
      expect(deductions, isEmpty);
    });

    test('formats small kilo/liter quantities as grams/ml and never as 0', () {
      expect(formatQuantityWithUnit(0.015, 'كيلو', category: 'توابل'), '15 جم');
      expect(formatQuantityWithUnit(0.010, 'كيلو', category: 'توابل'), '10 جم');
      expect(formatQuantityWithUnit(0.250, 'كيلو', category: 'توابل'), '250 جم');
      expect(formatQuantityWithUnit(0.050, 'كيلو', category: 'زيوت وصلصات'), '50 جم');
      expect(formatQuantityWithUnit(0.030, 'كيلو', category: 'خضار'), '30 جم');
      expect(formatQuantityWithUnit(0.040, 'لتر', category: 'زيوت وصلصات'), '40 مل');
      expect(formatQuantityWithUnit(0.500, 'كيلو', category: 'خضار'), '0.5 كيلو');
      expect(formatQuantityWithUnit(0.250, 'كيلو', category: 'خضار'), '0.25 كيلو');
      expect(formatQuantityWithUnit(0.100, 'علبة', category: 'زيوت وصلصات'), '0.1 علبة');

      final cuminDefaults = recommendedPantryDefaults(
        defaultUnit: 'كيلو',
        category: 'توابل',
        nameAr: 'كمون',
      );
      expect(cuminDefaults.unit, 'جم');
      expect(cuminDefaults.quantity, 100);

      final garlicDefaults = recommendedPantryDefaults(
        defaultUnit: 'كيلو',
        category: 'خضار',
        nameAr: 'ثوم',
      );
      expect(garlicDefaults.unit, 'جم');
      expect(garlicDefaults.quantity, 250);

      final parmesanDefaults = recommendedPantryDefaults(
        defaultUnit: 'كيلو',
        category: 'ألبان وبيض',
        nameAr: 'جبنة بارميزان',
      );
      expect(parmesanDefaults.unit, 'جم');
      expect(parmesanDefaults.quantity, 100);

      final broccoliDefaults = recommendedPantryDefaults(
        defaultUnit: 'قطعة',
        category: 'خضار',
        nameAr: 'بروكلي',
      );
      expect(broccoliDefaults.unit, 'قطعة');
      expect(broccoliDefaults.quantity, 1);

      final balsamicDefaults = recommendedPantryDefaults(
        defaultUnit: 'لتر',
        category: 'زيوت وصلصات',
        nameAr: 'خل بلسميك',
      );
      expect(balsamicDefaults.unit, 'مل');
      expect(balsamicDefaults.quantity, 250);
    });

    test('filters recommendations by mealType and picks default by time of day',
        () {
      expect(
        MealType.defaultForTime(DateTime(2026, 5, 11, 8, 30)),
        MealType.breakfast,
      );
      expect(
        MealType.defaultForTime(DateTime(2026, 5, 11, 13, 0)),
        MealType.lunch,
      );
      expect(
        MealType.defaultForTime(DateTime(2026, 5, 11, 20, 0)),
        MealType.dinner,
      );

      final eggs = ing('eggs', 'بيض', price: 30);
      final chicken = ing('chicken', 'فراخ', price: 110);
      final beet = ing('beet', 'بنجر', price: 25);

      final breakfastDish = makeRecipe(
        id: 'r_breakfast',
        name: 'شكشوكة',
        category: 'شعبي',
        mealTypes: const ['breakfast', 'dinner'],
        ingredients: [reqIng('r_breakfast', eggs)],
      );
      final lunchDish = makeRecipe(
        id: 'r_lunch',
        name: 'صينية فراخ',
        category: 'فراخ',
        mealTypes: const ['lunch'],
        ingredients: [reqIng('r_lunch', chicken)],
      );
      final sideDish = makeRecipe(
        id: 'r_side',
        name: 'سلطة بنجر',
        category: 'سريع',
        mealTypes: const ['side', 'dinner'],
        ingredients: [reqIng('r_side', beet)],
      );

      final all = [breakfastDish, lunchDish, sideDish];

      final lunchRes = engine.recommend(
        allRecipes: all,
        household: baseHousehold,
        pantryItems: const [],
        mealType: MealType.lunch,
        now: fixedNow,
      );
      expect(lunchRes.map((r) => r.recipe.id), ['r_lunch']);

      final breakfastRes = engine.recommend(
        allRecipes: all,
        household: baseHousehold,
        pantryItems: const [],
        mealType: MealType.breakfast,
        now: fixedNow,
      );
      expect(breakfastRes.map((r) => r.recipe.id), ['r_breakfast']);

      final sides = engine.recommendSidePairings(
        mainRecipe: lunchDish,
        allRecipes: all,
        household: baseHousehold,
        pantryItems: [pantry(beet)],
        now: fixedNow,
      );
      expect(sides.map((r) => r.recipe.id), ['r_side']);
      expect(sides.first.missingCostEgp, 0);

      // Breakfast/light-dinner-only and side dishes must NEVER get side pairings
      final breakfastSides = engine.recommendSidePairings(
        mainRecipe: breakfastDish,
        allRecipes: all,
        household: baseHousehold,
        pantryItems: [pantry(beet)],
        now: fixedNow,
      );
      expect(breakfastSides, isEmpty);

      final sideOfSide = engine.recommendSidePairings(
        mainRecipe: sideDish,
        allRecipes: all,
        household: baseHousehold,
        pantryItems: [pantry(beet)],
        now: fixedNow,
      );
      expect(sideOfSide, isEmpty);
    });

    test('side pairings avoid duplicate soups and adapt to seafood vs grills',
        () {
      const fish = IngredientModel(
        id: 'fish',
        nameAr: 'سمك بلطي',
        category: 'أسماك',
        defaultUnit: 'كيلو',
        avgPricePerUnit: 95,
      );
      const meat = IngredientModel(
        id: 'meat',
        nameAr: 'لحمة مفرومة',
        category: 'لحوم',
        defaultUnit: 'كيلو',
        avgPricePerUnit: 380,
      );
      final orzo = ing('orzo', 'لسان عصفور', price: 30);
      final lentil = ing('lentil', 'عدس أصفر', price: 40);
      final beet = ing('beet', 'بنجر', price: 25);
      final eggplant = ing('eggplant', 'باذنجان رومي', price: 20);

      final friedFish = makeRecipe(
        id: 'main_fish',
        name: 'سمك بلطي مقلي مقرمش',
        category: 'شعبي',
        ingredients: [reqIng('main_fish', fish)],
      );
      final roastChicken = makeRecipe(
        id: 'main_chicken',
        name: 'فراخ مشوية في الفرن',
        category: 'فراخ',
        ingredients: [reqIng('main_chicken', ing('chk', 'فراخ كاملة', price: 105))],
      );

      final orzoSoup = makeRecipe(
        id: 'side_orzo',
        name: 'شوربة لسان عصفور بالخضار',
        category: 'اقتصادي',
        mealTypes: const ['side', 'dinner'],
        ingredients: [reqIng('side_orzo', orzo)],
      );
      final lentilSoup = makeRecipe(
        id: 'side_lentil',
        name: 'شوربة عدس أصفر بالشعرية',
        category: 'اقتصادي',
        mealTypes: const ['side', 'lunch', 'dinner'],
        ingredients: [reqIng('side_lentil', lentil)],
      );
      final beetSalad = makeRecipe(
        id: 'side_beet',
        name: 'سلطة بنجر وجرجير وجبنة فيتا',
        category: 'سريع',
        mealTypes: const ['side', 'dinner'],
        ingredients: [reqIng('side_beet', beet)],
      );
      final babaGhanoush = makeRecipe(
        id: 'side_baba',
        name: 'بابا غنوج مشوي بالطحينة',
        category: 'شعبي',
        mealTypes: const ['side', 'breakfast', 'dinner'],
        ingredients: [reqIng('side_baba', eggplant)],
      );
      final meatGoulash = makeRecipe(
        id: 'side_goulash',
        name: 'صينية جلاش باللحمة المفرومة',
        category: 'طواجن',
        mealTypes: const ['side', 'lunch'],
        ingredients: [reqIng('side_goulash', meat)],
      );

      final pool = [
        friedFish,
        roastChicken,
        orzoSoup,
        lentilSoup,
        beetSalad,
        babaGhanoush,
        meatGoulash,
      ];

      // 1. Seafood must NEVER get meat goulash or lentil soup; prefers baba ghanoush & beet salad
      final fishSides = engine.recommendSidePairings(
        mainRecipe: friedFish,
        allRecipes: pool,
        household: baseHousehold,
        pantryItems: const [],
        now: fixedNow,
      );
      final fishSideIds = fishSides.map((s) => s.recipe.id).toList();
      expect(fishSideIds, isNot(contains('side_goulash')));
      expect(fishSideIds, isNot(contains('side_lentil')));
      expect(fishSideIds.take(2), containsAll(['side_baba', 'side_beet']));

      // 2. Roast chicken must NOT receive two soups side-by-side
      final chickenSides = engine.recommendSidePairings(
        mainRecipe: roastChicken,
        allRecipes: pool,
        household: baseHousehold,
        pantryItems: [pantry(orzo), pantry(lentil)],
        now: fixedNow,
      );
      final soupCount =
          chickenSides.where((s) => s.recipe.nameAr.contains('شوربة')).length;
      expect(soupCount, lessThanOrEqualTo(1));
    });

    test('curated Batch 04 side pairings match kabsa, shawarma, pasta & stews',
        () {
      final tomato = ing('tom', 'طماطم', price: 15);
      final yogurt = ing('yog', 'زبادي', price: 10);
      final garlic = ing('gar', 'ثوم', price: 60);
      final potato = ing('pot', 'بطاطس', price: 20);
      final eggplant = ing('egg', 'باذنجان عروس محشي', price: 20);
      final mushroom = ing('mush', 'مشروم طازج', price: 45);
      final bread = ing('brd', 'عيش فينو', price: 3);
      final cabbage = ing('cab', 'كرنب سلطة (أحمر أو أبيض)', price: 25);

      final kabsa = makeRecipe(
        id: 'm_kabsa',
        name: 'كبسة لحمة بالرز البسمتي والمكسرات',
        category: 'لحوم',
        ingredients: [reqIng('m_kabsa', tomato)],
      );
      final shawarma = makeRecipe(
        id: 'm_shawarma',
        name: 'شاورما فراخ بيتي في العيش الشامي',
        category: 'سريع',
        ingredients: [reqIng('m_shawarma', garlic)],
      );
      final pasta = makeRecipe(
        id: 'm_pasta',
        name: 'مكرونة بالوايت صوص والفراخ (نجرسكو سريعة)',
        category: 'سريع',
        ingredients: [reqIng('m_pasta', tomato)],
      );
      final potatoTray = makeRecipe(
        id: 'm_pot',
        name: 'صينية بطاطس بالثوم والكزبرة والكمون (بدون لحمة)',
        category: 'اقتصادي',
        ingredients: [reqIng('m_pot', potato)],
      );

      final dakos = makeRecipe(
        id: 's_dakos',
        name: 'سلطة دقوس حارة بالطماطم والتوم والكزبرة',
        category: 'سريع',
        mealTypes: const ['side'],
        ingredients: [reqIng('s_dakos', tomato)],
      );
      final yogurtSalad = makeRecipe(
        id: 's_yogurt',
        name: 'سلطة زبادي بالخيار والنعناع والثوم',
        category: 'سريع',
        mealTypes: const ['side', 'dinner'],
        ingredients: [reqIng('s_yogurt', yogurt)],
      );
      final toumia = makeRecipe(
        id: 's_toumia',
        name: 'ثومية سوري كريمي بالنشا والثوم',
        category: 'سريع',
        mealTypes: const ['side'],
        ingredients: [reqIng('s_toumia', garlic)],
      );
      final coleslaw = makeRecipe(
        id: 's_coleslaw',
        name: 'سلطة كول سلو كريمي بالكرنب والجزر',
        category: 'سريع',
        mealTypes: const ['side'],
        ingredients: [reqIng('s_coleslaw', cabbage)],
      );
      final wedges = makeRecipe(
        id: 's_wedges',
        name: 'بطاطس ويدجز مشوية في الفرن بالزعتر والبابريكا',
        category: 'سريع',
        mealTypes: const ['side', 'dinner'],
        ingredients: [reqIng('s_wedges', potato)],
      );
      final garlicBread = makeRecipe(
        id: 's_gbread',
        name: 'عيش بالتوم والزبدة والموزاريلا (جارليك بريد)',
        category: 'سريع',
        mealTypes: const ['side', 'dinner'],
        ingredients: [reqIng('s_gbread', bread)],
      );
      final mushroomSoup = makeRecipe(
        id: 's_mush',
        name: 'شوربة مشروم بالكريمة والتوم والزعتر',
        category: 'سريع',
        mealTypes: const ['side', 'dinner'],
        ingredients: [reqIng('s_mush', mushroom)],
      );
      final pickledEggplant = makeRecipe(
        id: 's_pickled',
        name: 'باذنجان عروس مخلل بالدقة والتوم والخل',
        category: 'شعبي',
        mealTypes: const ['side'],
        ingredients: [reqIng('s_pickled', eggplant)],
      );
      final baladiSalad = makeRecipe(
        id: 's_baladi',
        name: 'سلطة خضراء بلدي مصرية',
        category: 'سريع',
        mealTypes: const ['side'],
        ingredients: [reqIng('s_baladi', tomato)],
      );

      final pool = [
        kabsa,
        shawarma,
        pasta,
        potatoTray,
        dakos,
        yogurtSalad,
        toumia,
        coleslaw,
        wedges,
        garlicBread,
        mushroomSoup,
        pickledEggplant,
        baladiSalad,
      ];

      // 1. Kabsa gets Dakos + Yogurt Cucumber Salad (and never Garlic Bread or Mushroom Soup)
      final kabsaSides = engine
          .recommendSidePairings(
            mainRecipe: kabsa,
            allRecipes: pool,
            household: baseHousehold,
            pantryItems: const [],
            now: fixedNow,
          )
          .map((e) => e.recipe.id)
          .toList();
      expect(kabsaSides.take(2), containsAll(['s_dakos', 's_yogurt']));
      expect(kabsaSides, isNot(contains('s_gbread')));
      expect(kabsaSides, isNot(contains('s_mush')));

      // 2. Shawarma gets Toumia + Potato Wedges
      final shawarmaSides = engine
          .recommendSidePairings(
            mainRecipe: shawarma,
            allRecipes: pool,
            household: baseHousehold,
            pantryItems: const [],
            now: fixedNow,
          )
          .map((e) => e.recipe.id)
          .toList();
      expect(shawarmaSides, containsAll(['s_toumia', 's_wedges']));

      // 3. Pasta gets Garlic Bread + Mushroom Soup, never Pickled Eggplant or Dakos
      final pastaSides = engine
          .recommendSidePairings(
            mainRecipe: pasta,
            allRecipes: pool,
            household: baseHousehold,
            pantryItems: const [],
            now: fixedNow,
          )
          .map((e) => e.recipe.id)
          .toList();
      expect(pastaSides, containsAll(['s_gbread', 's_mush']));
      expect(pastaSides, isNot(contains('s_pickled')));
      expect(pastaSides, isNot(contains('s_dakos')));

      // 4. Potato tray gets Pickled Eggplant + Baladi Salad, never Potato Wedges or Toumia
      final stewSides = engine
          .recommendSidePairings(
            mainRecipe: potatoTray,
            allRecipes: pool,
            household: baseHousehold,
            pantryItems: const [],
            now: fixedNow,
          )
          .map((e) => e.recipe.id)
          .toList();
      expect(stewSides, containsAll(['s_pickled', 's_baladi']));
      expect(stewSides, isNot(contains('s_wedges')));
      expect(stewSides, isNot(contains('s_toumia')));
    });
  });
}
