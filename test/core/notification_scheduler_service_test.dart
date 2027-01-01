import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tadbirrah/core/cache/cache_helper.dart';
import 'package:tadbirrah/core/services/local_notification_service.dart';
import 'package:tadbirrah/core/services/notification_scheduler_service.dart';
import 'package:tadbirrah/core/shared/household/data/models/household_model.dart';
import 'package:tadbirrah/core/shared/household/data/models/ingredient_model.dart';
import 'package:tadbirrah/features/home/data/models/recipe_ingredient_model.dart';
import 'package:tadbirrah/features/home/data/models/recipe_model.dart';
import 'package:tadbirrah/features/home/data/services/recipe_recommendation_engine.dart';
import 'package:tadbirrah/features/kitchen/data/models/pantry_item_model.dart';

class _ScheduledCall {
  final int id;
  final String title;
  final String body;
  final DateTime scheduledDate;
  final String? payload;
  final bool isExpiryChannel;

  const _ScheduledCall({
    required this.id,
    required this.title,
    required this.body,
    required this.scheduledDate,
    this.payload,
    required this.isExpiryChannel,
  });
}

class _FakeLocalNotificationService extends LocalNotificationService {
  final List<_ScheduledCall> scheduled = [];
  int cancelAllCount = 0;

  @override
  Future<void> cancelAll() async {
    cancelAllCount++;
    scheduled.clear();
  }

  @override
  Future<void> scheduleAt({
    required int id,
    required String title,
    required String body,
    required DateTime scheduledDate,
    String? payload,
    bool isExpiryChannel = false,
  }) async {
    scheduled.add(
      _ScheduledCall(
        id: id,
        title: title,
        body: body,
        scheduledDate: scheduledDate,
        payload: payload,
        isExpiryChannel: isExpiryChannel,
      ),
    );
  }
}

void main() {
  IngredientModel ing(String id, String name, {double price = 30}) {
    return IngredientModel(
      id: id,
      nameAr: name,
      category: 'خضار',
      defaultUnit: 'كيلو',
      avgPricePerUnit: price,
    );
  }

  RecipeIngredientModel reqIng(String recipeId, IngredientModel ingredient) {
    return RecipeIngredientModel(
      id: '${recipeId}_${ingredient.id}',
      recipeId: recipeId,
      ingredientId: ingredient.id,
      quantity: 0.5,
      unit: ingredient.defaultUnit,
      ingredient: ingredient,
    );
  }

  RecipeModel makeRecipe({
    required String id,
    required String name,
    required List<String> mealTypes,
    required IngredientModel ingredient,
    String category = 'شعبي',
  }) {
    return RecipeModel(
      id: id,
      nameAr: name,
      category: category,
      mealTypes: mealTypes,
      ingredients: [reqIng(id, ingredient)],
    );
  }

  final eggs = ing('eggs', 'بيض');
  final chicken = ing('chicken', 'فراخ');
  final tomato = ing('tomato', 'طماطم');
  final beans = ing('beans', 'فول مدشوش');

  final shakshuka = makeRecipe(
    id: 'r_breakfast',
    name: 'شكشوكة مصرية بالطماطم والفلفل',
    mealTypes: const ['breakfast', 'dinner'],
    ingredient: eggs,
  );
  final roastChicken = makeRecipe(
    id: 'r_lunch',
    name: 'صينية بطاطس بالفراخ والرز بالشعرية',
    mealTypes: const ['lunch'],
    ingredient: chicken,
    category: 'فراخ',
  );
  final shawarma = makeRecipe(
    id: 'r_lunch_dinner',
    name: 'شاورما فراخ بيتي في العيش الشامي',
    mealTypes: const ['lunch', 'dinner'],
    ingredient: chicken,
    category: 'فراخ',
  );
  final eggah = makeRecipe(
    id: 'r_all_three',
    name: 'عجة مصرية بالفرن',
    mealTypes: const ['breakfast', 'lunch', 'dinner'],
    ingredient: eggs,
    category: 'اقتصادي',
  );
  final bissara = makeRecipe(
    id: 'r_bissara',
    name: 'بصارة مصرية بالتقلية',
    mealTypes: const ['side', 'breakfast', 'dinner'],
    ingredient: beans,
  );
  final baladiSalad = makeRecipe(
    id: 'r_salad',
    name: 'سلطة خضراء بلدي مصرية',
    mealTypes: const ['side'],
    ingredient: tomato,
    category: 'سريع',
  );

  const household = HouseholdModel(
    id: 'h1',
    familySize: 4,
    dailyBudget: 150,
    notificationsEnabled: true,
    reminderTime: '11:00:00',
  );

  group('MealType.resolveForRecipe', () {
    test('respects explicit preferredMealType when supported by the recipe', () {
      expect(
        MealType.resolveForRecipe(
          eggah,
          preferredMealType: MealType.breakfast,
          now: DateTime(2026, 5, 11, 14, 0),
        ),
        MealType.breakfast,
      );
      expect(
        MealType.resolveForRecipe(
          shawarma,
          preferredMealType: MealType.dinner,
          now: DateTime(2026, 5, 11, 13, 0),
        ),
        MealType.dinner,
      );
      expect(
        MealType.resolveForRecipe(
          bissara,
          preferredMealType: MealType.side,
          now: DateTime(2026, 5, 11, 9, 0),
        ),
        MealType.side,
      );
    });

    test('uses sole supported meal type even outside its usual time window', () {
      // Cooking a lunch-only dish at 9:30 AM is still lunch!
      expect(
        MealType.resolveForRecipe(
          roastChicken,
          now: DateTime(2026, 5, 11, 9, 30),
        ),
        MealType.lunch,
      );
      // Logging a pure side dish at 2:00 PM is still side!
      expect(
        MealType.resolveForRecipe(
          baladiSalad,
          now: DateTime(2026, 5, 11, 14, 0),
        ),
        MealType.side,
      );
    });

    test('infers breakfast/dinner/side accurately by time of day without mislabeling as lunch',
        () {
      // Breakfast/dinner dish at 9 AM -> breakfast
      expect(
        MealType.resolveForRecipe(
          shakshuka,
          now: DateTime(2026, 5, 11, 9, 0),
        ),
        MealType.breakfast,
      );
      // Breakfast/dinner dish at 1 PM (late breakfast) -> breakfast, NEVER lunch
      expect(
        MealType.resolveForRecipe(
          shakshuka,
          now: DateTime(2026, 5, 11, 13, 0),
        ),
        MealType.breakfast,
      );
      // Breakfast/dinner dish at 4 PM -> dinner, NEVER lunch
      expect(
        MealType.resolveForRecipe(
          shakshuka,
          now: DateTime(2026, 5, 11, 16, 0),
        ),
        MealType.dinner,
      );
      // Breakfast/dinner dish at 8 PM -> dinner
      expect(
        MealType.resolveForRecipe(
          shakshuka,
          now: DateTime(2026, 5, 11, 20, 0),
        ),
        MealType.dinner,
      );
      // Bissara (side/breakfast/dinner): 9 AM -> breakfast, 2 PM -> side, 8 PM -> dinner
      expect(
        MealType.resolveForRecipe(
          bissara,
          now: DateTime(2026, 5, 11, 9, 0),
        ),
        MealType.breakfast,
      );
      expect(
        MealType.resolveForRecipe(
          bissara,
          now: DateTime(2026, 5, 11, 14, 0),
        ),
        MealType.side,
      );
      expect(
        MealType.resolveForRecipe(
          bissara,
          now: DateTime(2026, 5, 11, 20, 0),
        ),
        MealType.dinner,
      );
      // Lunch/dinner dish cooked early at 9:30 AM -> lunch; at 9 PM -> dinner
      expect(
        MealType.resolveForRecipe(
          shawarma,
          now: DateTime(2026, 5, 11, 9, 30),
        ),
        MealType.lunch,
      );
      expect(
        MealType.resolveForRecipe(
          shawarma,
          now: DateTime(2026, 5, 11, 21, 0),
        ),
        MealType.dinner,
      );
    });
  });

  group('NotificationSchedulerService meal-type awareness', () {
    late _FakeLocalNotificationService fakeLocal;
    late DateTime currentTime;
    late NotificationSchedulerService scheduler;

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      await CacheHelper.init();
      fakeLocal = _FakeLocalNotificationService();
      // 9:00 AM — BEFORE the 11:00 AM daily lunch reminder!
      currentTime = DateTime(2026, 5, 11, 9, 0);
      scheduler = NotificationSchedulerService(
        localNotificationService: fakeLocal,
        recipeRecommendationEngine: const RecipeRecommendationEngine(),
        clock: () => currentTime,
      );
    });

    test(
        'logging breakfast at 9 AM keeps todayTopPick AND keeps today\'s 11 AM lunch reminder scheduled',
        () async {
      final allRecipes = [shakshuka, roastChicken, shawarma, baladiSalad];

      await scheduler.syncAll(
        household: household,
        allRecipes: allRecipes,
        pantryItems: const [],
        recentMealLogRecipeIds: const {},
      );

      // Before logging anything: today's 11:00 AM lunch reminder is scheduled
      var dailyCalls =
          fakeLocal.scheduled.where((c) => !c.isExpiryChannel).toList();
      expect(dailyCalls, isNotEmpty);
      expect(dailyCalls.first.scheduledDate, DateTime(2026, 5, 11, 11, 0));

      // User eats breakfast at 9:00 AM!
      await scheduler.markRecipeCooked(
        shakshuka,
        mealType: MealType.breakfast,
      );
      await scheduler.syncAll(
        household: household,
        allRecipes: allRecipes,
        pantryItems: const [],
        recentMealLogRecipeIds: {shakshuka.id},
      );

      final snap = scheduler.snapshotNotifier.value;
      expect(snap.cookedTodayMeals.length, 1);
      expect(snap.cookedTodayMeals.first.mealType, MealType.breakfast);
      expect(snap.cookedTodayMeals.first.recipeName, shakshuka.nameAr);
      expect(snap.hasCookedLunchToday, isFalse);
      // Today's lunch suggestion MUST remain visible!
      expect(snap.todayTopPick, isNotNull);
      expect(snap.todayTopPick!.recipe.isMainLunch, isTrue);

      // Today's 11:00 AM daily lunch reminder MUST STILL BE SCHEDULED for TODAY!
      dailyCalls =
          fakeLocal.scheduled.where((c) => !c.isExpiryChannel).toList();
      expect(dailyCalls, isNotEmpty);
      expect(
        dailyCalls.first.scheduledDate,
        DateTime(2026, 5, 11, 11, 0),
        reason: 'Eating breakfast must NOT skip today\'s lunch reminder!',
      );
    });

    test(
        'logging a side dish keeps today\'s lunch reminder & top pick, while logging lunch suppresses today\'s lunch reminder',
        () async {
      final allRecipes = [shakshuka, roastChicken, shawarma, baladiSalad];

      await scheduler.syncAll(
        household: household,
        allRecipes: allRecipes,
        pantryItems: const [],
        recentMealLogRecipeIds: const {},
      );

      // 1. User logs breakfast + side dish
      await scheduler.markRecipeCooked(shakshuka, mealType: MealType.breakfast);
      await scheduler.markRecipeCooked(baladiSalad, mealType: MealType.side);
      await scheduler.syncAll(
        household: household,
        allRecipes: allRecipes,
        pantryItems: const [],
        recentMealLogRecipeIds: {shakshuka.id, baladiSalad.id},
      );

      expect(scheduler.snapshotNotifier.value.cookedTodayMeals.length, 2);
      expect(scheduler.snapshotNotifier.value.hasCookedLunchToday, isFalse);
      expect(scheduler.snapshotNotifier.value.todayTopPick, isNotNull);
      var dailyCalls =
          fakeLocal.scheduled.where((c) => !c.isExpiryChannel).toList();
      expect(dailyCalls.first.scheduledDate, DateTime(2026, 5, 11, 11, 0));

      // 2. Now user cooks lunch!
      await scheduler.markRecipeCooked(roastChicken, mealType: MealType.lunch);
      await scheduler.syncAll(
        household: household,
        allRecipes: allRecipes,
        pantryItems: const [],
        recentMealLogRecipeIds: {shakshuka.id, baladiSalad.id, roastChicken.id},
      );

      final afterLunch = scheduler.snapshotNotifier.value;
      expect(afterLunch.cookedTodayMeals.length, 3);
      expect(
        afterLunch.cookedTodayMeals.map((e) => e.mealType).toList(),
        [MealType.breakfast, MealType.side, MealType.lunch],
      );
      expect(afterLunch.hasCookedLunchToday, isTrue);
      expect(afterLunch.todayTopPick, isNull);

      // Lunch reminder now starts TOMORROW (May 12 at 11:00)
      dailyCalls =
          fakeLocal.scheduled.where((c) => !c.isExpiryChannel).toList();
      expect(dailyCalls, isNotEmpty);
      expect(dailyCalls.first.scheduledDate, DateTime(2026, 5, 12, 11, 0));

      // 3. Deleting today's lunch log restores today's lunch pick & today's reminder
      await scheduler.unmarkRecipeCooked(roastChicken.id);
      final afterDelete = scheduler.snapshotNotifier.value;
      expect(afterDelete.hasCookedLunchToday, isFalse);
      expect(afterDelete.cookedTodayMeals.length, 2);
      expect(afterDelete.todayTopPick, isNotNull);
      dailyCalls =
          fakeLocal.scheduled.where((c) => !c.isExpiryChannel).toList();
      expect(dailyCalls.first.scheduledDate, DateTime(2026, 5, 11, 11, 0));
    });

    test('snoozes expiring ingredient used in breakfast while keeping lunch reminder active',
        () async {
      final expiringEggs = PantryItemModel(
        id: 'p_eggs',
        householdId: 'h1',
        ingredientId: eggs.id,
        quantity: 6,
        unit: 'قطعة',
        expiryDate: DateTime(2026, 5, 11),
        ingredient: eggs,
      );
      final allRecipes = [shakshuka, roastChicken];

      await scheduler.syncAll(
        household: household,
        allRecipes: allRecipes,
        pantryItems: [expiringEggs],
        recentMealLogRecipeIds: const {},
      );
      expect(scheduler.snapshotNotifier.value.expiryAlerts.length, 1);

      await scheduler.markRecipeCooked(shakshuka, mealType: MealType.breakfast);
      await scheduler.syncAll(
        household: household,
        allRecipes: allRecipes,
        pantryItems: [expiringEggs],
        recentMealLogRecipeIds: {shakshuka.id},
      );

      final snap = scheduler.snapshotNotifier.value;
      expect(snap.expiryAlerts, isEmpty);
      expect(snap.leftoverExpiringTodayItems.length, 1);
      expect(snap.hasCookedLunchToday, isFalse);
      expect(snap.todayTopPick?.recipe.id, roastChicken.id);
    });

    test(
        'future-day daily lunch notifications NEVER rescue an ingredient that expires before that target day',
        () async {
      final chickenThighs = ing('chicken_thighs', 'أوراك فراخ', price: 120);
      final pasta = ing('pasta', 'مكرونة', price: 25);

      final chickenTray = makeRecipe(
        id: 'r_chicken_tray',
        name: 'صينية بطاطس بالفراخ والرز بالشعرية',
        mealTypes: const ['lunch'],
        ingredient: chickenThighs,
        category: 'فراخ',
      );
      final redPasta = makeRecipe(
        id: 'r_pasta',
        name: 'مكرونة بالصلصة',
        mealTypes: const ['lunch'],
        ingredient: pasta,
        category: 'اقتصادي',
      );

      // Chicken thighs expire TODAY (May 11) — still rescueable today, EXPIRED on May 12+
      final expiringTodayChicken = PantryItemModel(
        id: 'p_chicken_today',
        householdId: 'h1',
        ingredientId: chickenThighs.id,
        quantity: 1,
        unit: 'كيلو',
        expiryDate: DateTime(2026, 5, 11),
        ingredient: chickenThighs,
      );

      await scheduler.syncAll(
        household: household,
        allRecipes: [chickenTray, redPasta],
        pantryItems: [expiringTodayChicken],
        recentMealLogRecipeIds: const {},
      );

      final dailyCalls =
          fakeLocal.scheduled.where((c) => !c.isExpiryChannel).toList();
      expect(dailyCalls.length, greaterThanOrEqualTo(2));

      // Day 0 (May 11): chicken expires today -> rescuing it is valid!
      final todayCall = dailyCalls.firstWhere(
        (c) => c.scheduledDate == DateTime(2026, 5, 11, 11, 0),
      );
      expect(todayCall.body, contains('أوراك فراخ'));

      // Day 1+ (May 12 onwards): chicken is EXPIRED -> MUST NEVER say "rescue" or mention chicken rescue!
      final futureCalls = dailyCalls
          .where((c) => c.scheduledDate.isAfter(DateTime(2026, 5, 11, 23, 59)))
          .toList();
      expect(futureCalls, isNotEmpty);
      for (final call in futureCalls) {
        expect(
          call.body.contains('أوراك فراخ'),
          isFalse,
          reason:
              'Notification on ${call.scheduledDate} must not rescue expired chicken thighs: ${call.body}',
        );
        expect(
          call.body.contains('هتنقذ بيها'),
          isFalse,
          reason:
              'Notification on ${call.scheduledDate} must not show rescue copy for expired item: ${call.body}',
        );
      }
    });

    test(
        'already-expired ingredient never gets a rescue recipe or rescue notification',
        () async {
      final expiredChicken = PantryItemModel(
        id: 'p_chicken_expired',
        householdId: 'h1',
        ingredientId: chicken.id,
        quantity: 1,
        unit: 'كيلو',
        expiryDate: DateTime(2026, 5, 10), // Yesterday!
        ingredient: chicken,
      );

      await scheduler.syncAll(
        household: household,
        allRecipes: [roastChicken, eggah],
        pantryItems: [expiredChicken],
        recentMealLogRecipeIds: const {},
      );

      final snap = scheduler.snapshotNotifier.value;
      // Expired alert exists in Notification Center (to remind user to check kitchen)
      // but has NO rescue recipe!
      expect(snap.expiryAlerts.length, 1);
      expect(snap.expiryAlerts.first.item.isExpiredAt(currentTime), isTrue);
      expect(snap.expiryAlerts.first.rescueRecipe, isNull);

      // No scheduled OS notifications (daily or expiry) mention rescuing expired chicken
      for (final call in fakeLocal.scheduled) {
        expect(call.body.contains('هتنقذ بيها'), isFalse);
        expect(call.isExpiryChannel, isFalse);
      }
    });
  });
}
