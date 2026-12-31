import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:tadbirrah/core/functions/pantry_unit_converter.dart';
import 'package:tadbirrah/core/shared/household/data/models/household_model.dart';
import 'package:tadbirrah/core/shared/household/data/models/ingredient_model.dart';
import 'package:tadbirrah/core/shared/household/utils/household_preferences_helper.dart';
import 'package:tadbirrah/features/home/data/models/recipe_ingredient_model.dart';
import 'package:tadbirrah/features/home/data/models/recipe_model.dart';
import 'package:tadbirrah/features/home/data/models/recommended_recipe_model.dart';
import 'package:tadbirrah/features/home/data/services/recipe_recommendation_engine.dart';
import 'package:tadbirrah/features/kitchen/data/models/pantry_item_model.dart';

/// Loads the real 182-ingredient, 204-recipe Egyptian catalog directly from
/// Supabase SQL seed files so integration tests exercise production data.
({List<IngredientModel> ingredients, List<RecipeModel> recipes})
    loadRealCatalogFromSeeds() {
  final seedFiles = [
    'supabase/seed.sql',
    'supabase/seeds/batch_02_catalog_expansion.sql',
    'supabase/seeds/batch_03_meal_types.sql',
    'supabase/seeds/batch_04_side_dishes.sql',
    'supabase/seeds/batch_05_meal_types_refinement.sql',
    'supabase/seeds/batch_06_egyptian_favorites.sql',
  ];

  final ingByName = <String, IngredientModel>{};
  final rawRecipes = <String, Map<String, dynamic>>{};
  final linksByRecipe = <String, List<RecipeIngredientModel>>{};
  final mealTypesByRecipe = <String, List<String>>{};

  final ingRegex = RegExp(
    r"^\s+\('([^']+)',\s*'([^']+)',\s*'([^']+)',\s*([0-9.]+)\)",
    multiLine: true,
  );
  final recRegex = RegExp(
    r"^\s+\('([^']+)',\s*'([^']+)',\s*'([^']+)',\s*(\d+),\s*(\d+),\s*'(easy|medium|hard)',\s*(\d+),\s*'(\[.*?\])'::jsonb\)",
    multiLine: true,
  );
  final linkRegex = RegExp(
    r"^\s+\('([^']+)',\s*'([^']+)',\s*([0-9.]+),\s*'([^']+)',\s*(true|false),\s*(NULL|'[^']*')\)",
    multiLine: true,
  );
  final mtRegex = RegExp(
    r"^\s+\('([^']+)',\s*ARRAY\[([^\]]+)\]\)",
    multiLine: true,
  );
  final tagRegex = RegExp(r"'([^']+)'");

  int ingIdx = 0;
  int recIdx = 0;
  int linkIdx = 0;

  for (final path in seedFiles) {
    final file = File(path);
    expect(file.existsSync(), isTrue, reason: 'Missing seed file: $path');
    final content = file.readAsStringSync(encoding: utf8);

    for (final m in ingRegex.allMatches(content)) {
      final name = m.group(1)!;
      ingByName[name] = IngredientModel(
        id: 'ing_${++ingIdx}',
        nameAr: name,
        category: m.group(2)!,
        defaultUnit: m.group(3)!,
        avgPricePerUnit: double.parse(m.group(4)!),
      );
    }

    for (final m in recRegex.allMatches(content)) {
      final name = m.group(1)!;
      rawRecipes[name] = {
        'id': 'rec_${++recIdx}',
        'name': name,
        'desc': m.group(2)!,
        'category': m.group(3)!,
        'prep': int.parse(m.group(4)!),
        'cook': int.parse(m.group(5)!),
        'difficulty': m.group(6)!,
        'servings': int.parse(m.group(7)!),
      };
      mealTypesByRecipe.putIfAbsent(name, () => const ['lunch']);
    }

    for (final m in linkRegex.allMatches(content)) {
      final rName = m.group(1)!;
      final iName = m.group(2)!;
      final ing = ingByName[iName]!;
      final recId = rawRecipes[rName]!['id'] as String;
      linksByRecipe.putIfAbsent(rName, () => []).add(
            RecipeIngredientModel(
              id: 'lnk_${++linkIdx}',
              recipeId: recId,
              ingredientId: ing.id,
              quantity: double.parse(m.group(3)!),
              unit: m.group(4)!,
              isOptional: m.group(5) == 'true',
              ingredient: ing,
            ),
          );
    }

    for (final m in mtRegex.allMatches(content)) {
      final rName = m.group(1)!;
      final tagsRaw = m.group(2)!;
      mealTypesByRecipe[rName] =
          tagRegex.allMatches(tagsRaw).map((t) => t.group(1)!).toList();
    }
  }

  final recipes = rawRecipes.values.map((r) {
    final name = r['name'] as String;
    return RecipeModel(
      id: r['id'] as String,
      nameAr: name,
      descriptionAr: r['desc'] as String,
      category: r['category'] as String,
      mealTypes: mealTypesByRecipe[name] ?? const ['lunch'],
      prepTimeMin: r['prep'] as int,
      cookTimeMin: r['cook'] as int,
      difficulty: r['difficulty'] as String,
      baseServings: r['servings'] as int,
      ingredients: linksByRecipe[name] ?? const [],
    );
  }).toList();

  return (ingredients: ingByName.values.toList(), recipes: recipes);
}

void assertRecommendationInvariants(
  List<RecommendedRecipeModel> results, {
  Set<String> dislikedIds = const {},
  MealType? mealType,
}) {
  final seenIds = <String>{};
  for (final item in results) {
    expect(seenIds.add(item.recipe.id), isTrue, reason: 'Duplicate recipe ID');
    expect(item.score.isFinite, isTrue, reason: 'Score must be finite');
    expect(item.score.isNaN, isFalse, reason: 'Score must not be NaN');
    if (item.scoreBreakdown != null) {
      expect(
        (item.score - item.scoreBreakdown!.total).abs(),
        lessThan(1e-9),
        reason: 'Score must equal ScoreBreakdown.total',
      );
    }
    expect(item.matchPercent, inInclusiveRange(0, 100));
    expect(item.availableCount, greaterThanOrEqualTo(0));
    expect(item.availableCount, lessThanOrEqualTo(item.totalRequiredCount));
    expect(item.missingCostEgp, greaterThanOrEqualTo(0));
    expect(item.reasons.length, lessThanOrEqualTo(2));

    if (item.budgetStatus == BudgetStatus.withinBudget) {
      expect(item.overBudgetAmountEgp, 0);
    } else {
      expect(item.overBudgetAmountEgp, greaterThan(0));
    }

    if (mealType != null) {
      expect(
        item.recipe.supportsMealType(mealType.dbValue),
        isTrue,
        reason: '${item.recipe.nameAr} leaked into ${mealType.name}',
      );
    }

    for (final ing in item.recipe.ingredients) {
      if (!ing.isOptional) {
        expect(
          dislikedIds.contains(ing.ingredientId),
          isFalse,
          reason:
              'Disliked required ingredient leaked into ${item.recipe.nameAr}',
        );
      }
    }
  }
}

void main() {
  const engine = RecipeRecommendationEngine();
  final fixedMonday = DateTime(2026, 5, 11, 13, 0); // Monday
  final fixedFriday = DateTime(2026, 5, 15, 13, 0); // Friday

  IngredientModel ing(
    String id,
    String name, {
    double price = 50,
    String unit = 'كيلو',
    String category = 'خضار',
  }) {
    return IngredientModel(
      id: id,
      nameAr: name,
      category: category,
      defaultUnit: unit,
      avgPricePerUnit: price,
    );
  }

  RecipeIngredientModel rIng(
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

  RecipeModel recipe({
    required String id,
    required String name,
    String category = 'اقتصادي',
    List<String> mealTypes = const ['lunch'],
    int prep = 10,
    int cook = 20,
    int baseServings = 4,
    required List<RecipeIngredientModel> ingredients,
  }) {
    return RecipeModel(
      id: id,
      nameAr: name,
      category: category,
      mealTypes: mealTypes,
      prepTimeMin: prep,
      cookTimeMin: cook,
      baseServings: baseServings,
      ingredients: ingredients,
    );
  }

  PantryItemModel pantry(
    IngredientModel ingredient, {
    String? id,
    double qty = 1,
    String? unit,
    DateTime? expiryDate,
  }) {
    return PantryItemModel(
      id: id ?? 'p_${ingredient.id}',
      householdId: 'h1',
      ingredientId: ingredient.id,
      quantity: qty,
      unit: unit ?? ingredient.defaultUnit,
      expiryDate: expiryDate,
      ingredient: ingredient,
    );
  }

  const defaultHousehold = HouseholdModel(
    id: 'h1',
    familySize: 4,
    dailyBudget: 150,
  );

  group('Regression & Edge-Case Verification', () {
    test(
        'explicitly skipped powerhouse (100% pantry + expiring + favorite) ALWAYS drops below fresh recipe',
        () {
      final chicken = ing('chk', 'فراخ', price: 100, category: 'دواجن');
      final pasta = ing('pst', 'مكرونة', price: 100, category: 'أساسيات وبقوليات');

      final powerhouse = recipe(
        id: 'powerhouse',
        name: 'فراخ مشوية',
        category: 'فراخ',
        ingredients: [rIng('powerhouse', chicken)],
      );
      final plainFresh = recipe(
        id: 'fresh',
        name: 'مكرونة عادية',
        category: 'اقتصادي',
        ingredients: [rIng('fresh', pasta)],
      );

      // Without skip: powerhouse dominates (>100 pts vs ~5 pts)
      final beforeSkip = engine.recommend(
        allRecipes: [plainFresh, powerhouse],
        household: defaultHousehold.copyWith(preferredCategories: ['فراخ']),
        pantryItems: [pantry(chicken, expiryDate: fixedMonday)],
        favoriteRecipeIds: {'powerhouse'},
        now: fixedMonday,
      );
      expect(beforeSkip.first.recipe.id, 'powerhouse');

      // After tapping X (skip): plainFresh MUST be #1 and powerhouse MUST be last!
      final afterSkip = engine.recommend(
        allRecipes: [plainFresh, powerhouse],
        household: defaultHousehold.copyWith(preferredCategories: ['فراخ']),
        pantryItems: [pantry(chicken, expiryDate: fixedMonday)],
        favoriteRecipeIds: {'powerhouse'},
        skippedRecipeIds: {'powerhouse'},
        now: fixedMonday,
      );
      expect(afterSkip.first.recipe.id, 'fresh');
      expect(afterSkip.last.recipe.id, 'powerhouse');

      // After tapping Shuffle (recentlyShown): plainFresh MUST appear first!
      final afterShuffle = engine.recommend(
        allRecipes: [plainFresh, powerhouse],
        household: defaultHousehold.copyWith(preferredCategories: ['فراخ']),
        pantryItems: [pantry(chicken, expiryDate: fixedMonday)],
        favoriteRecipeIds: {'powerhouse'},
        recentlyShownRecipeIds: {'powerhouse'},
        shuffleSeed: 1,
        now: fixedMonday,
      );
      expect(afterShuffle.first.recipe.id, 'fresh');
      expect(afterShuffle.last.recipe.id, 'powerhouse');
    });

    test('unit-aware pantry deductions preserve small kilo/liter spice jars',
        () {
      final cumin = ing('cum', 'كمون', price: 360, unit: 'كيلو', category: 'توابل');
      final garlic = ing('gar', 'ثوم', price: 60, unit: 'كيلو', category: 'خضار');
      final oil = ing('oil', 'زيت نباتي', price: 80, unit: 'لتر', category: 'زيوت وصلصات');
      final eggs = ing('egg', 'بيض', price: 6, unit: 'قطعة', category: 'ألبان وبيض');

      final recipeIngs = [
        rIng('r1', cumin, qty: 0.008), // 8g
        rIng('r1', garlic, qty: 0.015), // 15g
        rIng('r1', oil, qty: 0.050), // 50ml
        rIng('r1', eggs, qty: 4), // 4 pieces
      ];

      final deductions = computePantryDeductions(
        pantryItems: [
          pantry(cumin, id: 'p_cum', qty: 0.050, unit: 'كيلو'), // 50g in kg
          pantry(garlic, id: 'p_gar', qty: 250, unit: 'جم'), // 250g in g
          pantry(oil, id: 'p_oil', qty: 500, unit: 'مل'), // 500ml in ml
          pantry(eggs, id: 'p_egg', qty: 4, unit: 'قطعة'), // exactly depleted
        ],
        recipeIngredients: recipeIngs,
        baseServings: 4,
        servings: 4,
        referenceTime: fixedMonday,
      );

      final byId = {for (final d in deductions) d.pantryItemId: d};
      // 50g - 8g = 42g (0.042 kg) -> MUST NOT be deleted!
      expect(byId['p_cum']?.shouldDelete, isFalse);
      expect(byId['p_cum']?.newQuantity, closeTo(0.042, 0.0001));
      // 250g - 15g = 235g
      expect(byId['p_gar']?.newQuantity, 235);
      // 500ml - 50ml = 450ml
      expect(byId['p_oil']?.newQuantity, 450);
      // 4 - 4 = 0 -> deleted!
      expect(byId['p_egg']?.shouldDelete, isTrue);
    });

    test('multi-jar pantry conversion & FIFO deduction works accurately', () {
      final tomato = ing('tom', 'طماطم', price: 15, unit: 'كيلو');
      final r = recipe(
        id: 'r_tom',
        name: 'صلصة',
        ingredients: [rIng('r_tom', tomato, qty: 0.5)],
      );

      // Two pantry entries in grams: 200g + 400g = 0.6kg (>= 0.5kg needed!)
      final p1 = pantry(tomato, id: 'p1', qty: 200, unit: 'جم');
      final p2 = pantry(tomato, id: 'p2', qty: 400, unit: 'جم');

      final eval = engine.evaluateRecipes(
        recipes: [r],
        household: defaultHousehold,
        pantryItems: [p1, p2],
        now: fixedMonday,
      );
      expect(eval.first.matchPercent, 100);
      expect(eval.first.missingCostEgp, 0);

      final deductions = computePantryDeductions(
        pantryItems: [p1, p2],
        recipeIngredients: r.ingredients,
        baseServings: 4,
        servings: 4,
        referenceTime: fixedMonday,
      );
      final byId = {for (final d in deductions) d.pantryItemId: d};
      expect(byId['p1']?.shouldDelete, isTrue); // 200g fully consumed
      expect(byId['p2']?.newQuantity, 100); // 400g - 300g = 100g left
    });

    test('findBestRescueRecipeForIngredient prioritizes main dishes over sides',
        () {
      final tomato = ing('tom', 'طماطم', price: 15);
      final beet = ing('beet', 'بنجر', price: 25);
      final pasta = ing('pst', 'مكرونة', price: 32);

      final dakosSide = recipe(
        id: 'side_dakos',
        name: 'سلطة دقوس',
        category: 'سريع',
        mealTypes: const ['side'],
        ingredients: [rIng('side_dakos', tomato, qty: 0.4)],
      );
      final mainPasta = recipe(
        id: 'main_pasta',
        name: 'مكرونة بالصلصة',
        category: 'اقتصادي',
        mealTypes: const ['lunch', 'dinner'],
        ingredients: [
          rIng('main_pasta', tomato, qty: 0.5),
          rIng('main_pasta', pasta, qty: 0.5),
        ],
      );
      final beetSaladOnly = recipe(
        id: 'side_beet',
        name: 'سلطة بنجر',
        category: 'سريع',
        mealTypes: const ['side', 'dinner'],
        ingredients: [rIng('side_beet', beet, qty: 0.5)],
      );

      final all = [dakosSide, mainPasta, beetSaladOnly];

      // Tomato exists in both main & side -> MUST rescue with the main dish!
      final tomatoRescue = engine.findBestRescueRecipeForIngredient(
        ingredientId: 'tom',
        allRecipes: all,
        household: defaultHousehold,
        pantryItems: [pantry(tomato, expiryDate: fixedMonday)],
        now: fixedMonday,
      );
      expect(tomatoRescue?.recipe.id, 'main_pasta');

      // Beetroot exists ONLY in side dish -> cleanly falls back to side dish!
      final beetRescue = engine.findBestRescueRecipeForIngredient(
        ingredientId: 'beet',
        allRecipes: all,
        household: defaultHousehold,
        pantryItems: [pantry(beet, expiryDate: fixedMonday)],
        now: fixedMonday,
      );
      expect(beetRescue?.recipe.id, 'side_beet');
    });

    test('DST spring-forward & UTC cookedAt dates compute exact calendar days',
        () {
      final milk = ing('milk', 'لبن', price: 42, unit: 'لتر');
      // Egypt DST spring-forward boundary (last Friday of April)
      final beforeDst = DateTime(2026, 4, 24, 23, 0);
      final afterDst = DateTime(2026, 4, 25);
      final item = pantry(milk, expiryDate: afterDst);
      expect(item.daysUntilExpiry(beforeDst), 1);
      expect(item.isExpiredAt(beforeDst), isFalse);
      expect(item.isExpiredAt(DateTime(2026, 4, 26)), isTrue);

      // UTC cookedAt vs local now: cooked 1 day ago must incur heavy recency penalty
      final r1 = recipe(id: 'r1', name: 'أكلة 1', ingredients: [rIng('r1', milk)]);
      final r2 = recipe(id: 'r2', name: 'أكلة 2', ingredients: [rIng('r2', milk)]);
      final res = engine.recommend(
        allRecipes: [r1, r2],
        household: defaultHousehold,
        pantryItems: const [],
        mealHistory: [
          MealLogSummary(
            recipeId: 'r1',
            cookedAt: DateTime.utc(2026, 5, 10, 12, 0),
          ),
        ],
        enableDiversity: false,
        now: fixedMonday,
      );
      expect(res.first.recipe.id, 'r2');
      expect(res.last.scoreBreakdown!.recencyAndSkipPenalty, -55.0);
    });

    test('budget boundaries (0, exact, +20% soft, +21% over, and all-over fallback)',
        () {
      final a = ing('a', 'أ', price: 150);
      final b = ing('b', 'ب', price: 180);
      final c = ing('c', 'ج', price: 181);
      final d = ing('d', 'د', price: 300);

      final rExact = recipe(id: 'exact', name: 'بالظبط', ingredients: [rIng('exact', a)]);
      final rSoft = recipe(id: 'soft', name: 'مرن', ingredients: [rIng('soft', b)]);
      final rOver = recipe(id: 'over', name: 'غالي', ingredients: [rIng('over', c)]);
      final rVeryOver = recipe(id: 'very', name: 'غالي جداً', ingredients: [rIng('very', d)]);

      final res = engine.recommend(
        allRecipes: [rVeryOver, rOver, rSoft, rExact],
        household: defaultHousehold, // budget = 150
        pantryItems: const [],
        enableDiversity: false,
        now: fixedMonday,
      );
      expect(res.map((e) => e.recipe.id), ['exact', 'soft']);
      expect(res[0].budgetStatus, BudgetStatus.withinBudget);
      expect(res[1].budgetStatus, BudgetStatus.slightlyOverBudget);
      expect(res[1].overBudgetAmountEgp, 30);
      expect(
        res[1].reasons.first.type,
        RecommendationReasonType.slightlyOverBudget,
      );

      // Fallback when EVERY recipe exceeds soft budget -> cheapest first, never empty!
      final fallback = engine.recommend(
        allRecipes: [rVeryOver, rOver],
        household: defaultHousehold,
        pantryItems: const [],
        now: fixedMonday,
      );
      expect(fallback.map((e) => e.recipe.id), ['over', 'very']);

      // Zero budget edge case -> no NaN, no crash, 0 EGP ready recipe wins!
      final zeroBudget = engine.recommend(
        allRecipes: [rExact, rSoft],
        household: defaultHousehold.copyWith(dailyBudget: 0),
        pantryItems: [pantry(a)],
        now: fixedMonday,
      );
      assertRecommendationInvariants(zeroBudget);
      expect(zeroBudget.first.recipe.id, 'exact');
      expect(zeroBudget.first.missingCostEgp, 0);
    });

    test('Friday rhythm boosts casseroles/meats and family scaling scales cost',
        () {
      final meat = ing('m', 'لحمة', price: 100);
      final veg = ing('v', 'خضار', price: 100);

      final tagine = recipe(
        id: 'tagine',
        name: 'طاجن لحمة',
        category: 'طواجن',
        prep: 20,
        cook: 40,
        ingredients: [rIng('tagine', meat, qty: 0.5)],
      );
      final quickVeg = recipe(
        id: 'quick',
        name: 'خضار سريع',
        category: 'اقتصادي',
        prep: 10,
        cook: 15,
        ingredients: [rIng('quick', veg, qty: 0.5)],
      );

      final fri = engine.recommend(
        allRecipes: [quickVeg, tagine],
        household: defaultHousehold,
        pantryItems: const [],
        enableDiversity: false,
        now: fixedFriday,
      );
      expect(fri.first.recipe.id, 'tagine');

      final mon = engine.recommend(
        allRecipes: [tagine, quickVeg],
        household: defaultHousehold,
        pantryItems: const [],
        enableDiversity: false,
        now: fixedMonday,
      );
      expect(mon.first.recipe.id, 'quick');

      // Family size 8 (2x baseServings=4) doubles cost: 0.5 * 2 * 100 = 100 EGP
      final bigFamily = engine.evaluateRecipes(
        recipes: [tagine],
        household: defaultHousehold.copyWith(familySize: 8),
        pantryItems: const [],
        now: fixedMonday,
      );
      expect(bigFamily.first.missingCostEgp, 100);
    });
  });

  group('Full 204-Recipe Real Production Catalog Integration & Stress Tests', () {
    late List<IngredientModel> realIngredients;
    late List<RecipeModel> realRecipes;

    setUpAll(() {
      final loaded = loadRealCatalogFromSeeds();
      realIngredients = loaded.ingredients;
      realRecipes = loaded.recipes;
    });

    test('loads exact 182 ingredients and 204 recipes from SQL seeds with strict lunch/side separation', () {
      expect(realIngredients.length, 182);
      expect(realRecipes.length, 204);
      final sideCount = realRecipes.where((r) => r.isSideDish).length;
      expect(sideCount, 33);
      final lunchCount = realRecipes.where((r) => r.isMainLunch).length;
      expect(lunchCount, greaterThan(135));

      // No recipe may carry both 'lunch' and 'side' simultaneously
      final ambiguous =
          realRecipes.where((r) => r.isMainLunch && r.isSideDish).toList();
      expect(
        ambiguous.map((r) => r.nameAr).toList(),
        isEmpty,
        reason: 'Recipes must not be tagged with both lunch and side',
      );

      // Side dishes & dips like Bissara must NEVER appear in Lunch
      const mustBeSidesNotLunch = [
        'بصارة مصرية بالتقلية',
        'شوربة عدس أصفر بالشعرية',
        'فتة باذنجان بالزبادي والطحينة والعيش المحمص',
        'برغل مفلفل بالطماطم والبصل مع زبادي بالخيار',
        'قرنبيط مقلي مقرمش مع سلطة وعيش بلدي',
        'مسقعة بلدي بالصلصة والخل والتوم',
      ];
      for (final name in mustBeSidesNotLunch) {
        final rec = realRecipes.firstWhere((r) => r.nameAr == name);
        expect(rec.isSideDish, isTrue, reason: '$name should be a side dish');
        expect(rec.isMainLunch, isFalse,
            reason: '$name must NOT appear in main lunch');
      }

      // Hearty baked trays & wings+fries must be main lunches with 3 side pairings
      const mustBeMainLunchNotSide = [
        'صينية جلاش باللحمة المفرومة',
        'صينية جلاش بالفراخ والجبنة',
        'صينية رقاق باللحمة المفرومة والشوربة',
        'صينية كبيبة بالبرغل واللحمة المفرومة في الفرن',
        'أجنحة فراخ مشوية بصوص الباربكيو والعسل',
      ];
      for (final name in mustBeMainLunchNotSide) {
        final rec = realRecipes.firstWhere((r) => r.nameAr == name);
        expect(rec.isMainLunch, isTrue, reason: '$name should be main lunch');
        expect(rec.isSideDish, isFalse,
            reason: '$name must NOT be tagged as side');
        final sides = engine.recommendSidePairings(
          mainRecipe: rec,
          allRecipes: realRecipes,
          household: defaultHousehold,
          pantryItems: const [],
          maxResults: 3,
          now: fixedMonday,
        );
        expect(sides.length, 3,
            reason: 'Main lunch "$name" should get 3 side pairings');
        if (name.contains('أجنحة')) {
          expect(
            sides.any((s) => s.recipe.nameAr.contains('بطاطس')),
            isFalse,
            reason: 'BBQ wings with fries must not be paired with potato wedges',
          );
        }
        if (name.contains('كبيبة')) {
          expect(
            sides.any((s) => s.recipe.nameAr.contains('برغل مفلفل')),
            isFalse,
            reason: 'Bulgur kibbeh must not be paired with bulgur pilaf',
          );
        }
      }

      // Batch 06 culinary pairing & meal-type sanity checks
      final chickenWarak = realRecipes.firstWhere(
        (r) => r.nameAr == 'طاجن ورق عنب بالفراخ في قعر الحلة في الفرن',
      );
      expect(chickenWarak.isMainLunch, isTrue);
      expect(chickenWarak.supportsMealType('dinner'), isFalse);

      final chickenShawarmaFatta = realRecipes.firstWhere(
        (r) =>
            r.nameAr ==
            'فتة شاورما فراخ سوري بالرز البسمتي والعيش المقرمش والثومية',
      );
      expect(chickenShawarmaFatta.isMainLunch, isTrue);
      expect(chickenShawarmaFatta.supportsMealType('dinner'), isTrue);

      final ranchPizza = realRecipes.firstWhere(
        (r) => r.nameAr == 'بيتزا فراخ بالرانش والباربكيو بعجينة بيتي هشة',
      );
      final pizzaSides = engine.recommendSidePairings(
        mainRecipe: ranchPizza,
        allRecipes: realRecipes,
        household: defaultHousehold,
        pantryItems: const [],
        maxResults: 3,
        now: fixedMonday,
      );
      expect(pizzaSides.length, 3);
      expect(
        pizzaSides.any((s) => s.recipe.nameAr.contains('باذنجان عروس مخلل')),
        isFalse,
        reason: 'Homemade pizza must not pair with pickled eggplant',
      );

      final maqluba = realRecipes.firstWhere(
        (r) => r.nameAr == 'مقلوبة فراخ بالباذنجان والبطاطس والرز البسمتي',
      );
      final maqlubaSides = engine.recommendSidePairings(
        mainRecipe: maqluba,
        allRecipes: realRecipes,
        household: defaultHousehold,
        pantryItems: const [],
        maxResults: 3,
        now: fixedMonday,
      );
      expect(maqlubaSides.length, 3);
      expect(
        maqlubaSides.any((s) => s.recipe.nameAr.contains('بابا غنوج')),
        isFalse,
        reason: 'Eggplant maqluba must not pair with baba ghanoush',
      );
    });

    test(
        'passes all mathematical invariants across all 4 meal types x all 4 moods x multiple households',
        () {
      final staples =
          HouseholdPreferencesHelper.pickStarterStaples(realIngredients);
      final starterPantry = staples.map((s) {
        final d = recommendedPantryDefaults(
          defaultUnit: s.defaultUnit,
          category: s.category,
          nameAr: s.nameAr,
        );
        return pantry(s, qty: d.quantity, unit: d.unit);
      }).toList();

      final groups =
          HouseholdPreferencesHelper.dislikedGroupsFor(realIngredients);
      final byId = {for (final ing in realIngredients) ing.id: ing};
      final seafoodIds = groups
          .firstWhere((g) => g.id == 'seafood')
          .ingredientIds
          .toSet();
      final hareshNames = groups
          .firstWhere((g) => g.id == 'haresh')
          .ingredientIds
          .map((id) => byId[id]!.nameAr)
          .toSet();
      final spicyNames = groups
          .firstWhere((g) => g.id == 'spicy')
          .ingredientIds
          .map((id) => byId[id]!.nameAr)
          .toSet();

      expect(
        hareshNames,
        unorderedEquals({
          'كبدة بلدي شرائح',
          'سجق بلدي',
          'عكاوي بلدي',
          'مخ بلدي',
          'ممبار بلدي',
          'كوارع بلدي',
        }),
      );
      expect(hareshNames, isNot(contains('كبدة فراخ')));
      expect(hareshNames, isNot(contains('قوانص فراخ')));
      expect(
        spicyNames,
        unorderedEquals({'فلفل حامي', 'شطة', 'فلفل هالبينو'}),
      );
      expect(spicyNames, isNot(contains('قشطة بلدي')));
      expect(spicyNames, isNot(contains('زيت حار')));

      final households = [
        // Cold-start family of 4
        const HouseholdModel(
          id: 'h_cold',
          familySize: 4,
          dailyBudget: 150,
          preferredCategories: ['فراخ', 'اقتصادي'],
        ),
        // Seafood-excluding large family of 7
        HouseholdModel(
          id: 'h_no_fish',
          familySize: 7,
          dailyBudget: 350,
          preferredCategories: ['طواجن', 'لحوم'],
          dislikedIngredientIds: seafoodIds.toList(),
        ),
        // Tight-budget solo household
        const HouseholdModel(
          id: 'h_solo',
          familySize: 1,
          dailyBudget: 75,
          preferredCategories: ['سريع', 'شعبي'],
        ),
      ];

      for (final h in households) {
        for (final mealType in MealType.values) {
          for (final mood in RecommendationMood.values) {
            final res = engine.recommend(
              allRecipes: realRecipes,
              household: h,
              pantryItems: h.id == 'h_cold' ? const [] : starterPantry,
              mealType: mealType,
              mood: mood,
              now: fixedMonday,
            );
            expect(
              res,
              isNotEmpty,
              reason:
                  'Empty results for ${h.id} / ${mealType.name} / ${mood.name}',
            );
            assertRecommendationInvariants(
              res,
              dislikedIds: h.dislikedIngredientIds.toSet(),
              mealType: mealType,
            );
          }
        }
      }
    });

    test(
        'starter staples lift match percent & lower missing cost vs empty kitchen',
        () {
      final staples =
          HouseholdPreferencesHelper.pickStarterStaples(realIngredients);
      final starterPantry = staples.map((s) {
        final d = recommendedPantryDefaults(
          defaultUnit: s.defaultUnit,
          category: s.category,
          nameAr: s.nameAr,
        );
        return pantry(s, qty: d.quantity, unit: d.unit);
      }).toList();

      final coldRes = engine.recommend(
        allRecipes: realRecipes,
        household: defaultHousehold,
        pantryItems: const [],
        mealType: MealType.lunch,
        now: fixedMonday,
      );
      final warmRes = engine.recommend(
        allRecipes: realRecipes,
        household: defaultHousehold,
        pantryItems: starterPantry,
        mealType: MealType.lunch,
        now: fixedMonday,
      );

      expect(coldRes.first.matchPercent, 0);
      expect(warmRes.first.matchPercent, greaterThanOrEqualTo(50));
      expect(warmRes.first.missingCostEgp, lessThan(coldRes.first.missingCostEgp));
    });

    test(
        'side-dish pairings pass culinary & diversity checks across ALL 180 real recipes',
        () {
      int mainLunchChecked = 0;
      for (final r in realRecipes) {
        final sides = engine.recommendSidePairings(
          mainRecipe: r,
          allRecipes: realRecipes,
          household: defaultHousehold,
          pantryItems: const [],
          maxResults: 3,
          now: fixedMonday,
        );

        if (!r.isMainLunch || r.isSideDish) {
          expect(
            sides,
            isEmpty,
            reason: 'Non-main-lunch "${r.nameAr}" must NEVER get side pairings',
          );
          continue;
        }

        mainLunchChecked++;
        expect(
          sides.length,
          3,
          reason: 'Main lunch "${r.nameAr}" should receive 3 side pairings',
        );
        // No self-pairing & no duplicates
        expect(sides.any((s) => s.recipe.id == r.id), isFalse);
        expect(sides.map((s) => s.recipe.id).toSet().length, 3);
        // Never two soups together
        final soupCount =
            sides.where((s) => s.recipe.nameAr.contains('شوربة')).length;
        expect(
          soupCount,
          lessThanOrEqualTo(1),
          reason: 'Duplicate soups paired with "${r.nameAr}"',
        );
        // Seafood mains must NEVER receive meat/poultry sides
        final isSeafood = r.ingredients
            .any((i) => i.ingredient?.category == 'أسماك');
        if (isSeafood) {
          for (final side in sides) {
            final hasMeatOrPoultry = side.recipe.ingredients.any(
              (i) =>
                  i.ingredient?.category == 'لحوم' ||
                  i.ingredient?.category == 'دواجن',
            );
            expect(
              hasMeatOrPoultry,
              isFalse,
              reason:
                  'Seafood "${r.nameAr}" paired with meat/poultry side "${side.recipe.nameAr}"',
            );
          }
        }
      }
      expect(mainLunchChecked, greaterThan(115));
    });

    test(
        'performance benchmark: full 180-recipe hybrid rank with 60 logs & 30 pantry items completes under 50ms',
        () {
      final pantry30 = realIngredients.take(30).map((ing) {
        return pantry(
          ing,
          qty: 1,
          expiryDate: ing.id == 'ing_22'
              ? fixedMonday.add(const Duration(days: 1))
              : null,
        );
      }).toList();

      final history60 = List<MealLogSummary>.generate(
        60,
        (i) => MealLogSummary(
          recipeId: realRecipes[i % realRecipes.length].id,
          cookedAt: fixedMonday.subtract(Duration(days: i + 1)),
        ),
      );

      final favIds = realRecipes.take(15).map((r) => r.id).toSet();

      // Warm up JIT once
      engine.recommend(
        allRecipes: realRecipes,
        household: defaultHousehold,
        pantryItems: pantry30,
        mealHistory: history60,
        favoriteRecipeIds: favIds,
        mealType: MealType.lunch,
        now: fixedMonday,
      );

      final sw = Stopwatch()..start();
      const iterations = 10;
      for (int i = 0; i < iterations; i++) {
        final res = engine.recommend(
          allRecipes: realRecipes,
          household: defaultHousehold,
          pantryItems: pantry30,
          mealHistory: history60,
          favoriteRecipeIds: favIds,
          mealType: MealType.lunch,
          shuffleSeed: i,
          now: fixedMonday,
        );
        expect(res, isNotEmpty);
      }
      sw.stop();

      final avgMs = sw.elapsedMilliseconds / iterations;
      expect(
        avgMs,
        lessThan(50),
        reason: 'Average 180-recipe hybrid rank took ${avgMs}ms (limit 50ms)',
      );
    });
  });
}
