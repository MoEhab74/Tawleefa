import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:tadbirrah/core/cache/cache_helper.dart';
import 'package:tadbirrah/core/services/local_notification_service.dart';
import 'package:tadbirrah/core/shared/household/data/models/household_model.dart';
import 'package:tadbirrah/features/home/data/models/recipe_model.dart';
import 'package:tadbirrah/features/home/data/models/recommended_recipe_model.dart';
import 'package:tadbirrah/features/home/data/services/recipe_recommendation_engine.dart';
import 'package:tadbirrah/features/kitchen/data/models/pantry_item_model.dart';

class ExpiryRescueAlert {
  const ExpiryRescueAlert({
    required this.item,
    this.rescueRecipe,
  });

  final PantryItemModel item;
  final RecommendedRecipeModel? rescueRecipe;
}

class CookedMealEntry {
  const CookedMealEntry({
    required this.recipeId,
    required this.recipeName,
    required this.mealType,
  });

  final String recipeId;
  final String recipeName;
  final MealType mealType;

  Map<String, dynamic> toJson() => {
        'recipeId': recipeId,
        'recipeName': recipeName,
        'mealType': mealType.dbValue,
      };

  factory CookedMealEntry.fromJson(Map<String, dynamic> json) {
    final rawType = json['mealType'] as String? ?? 'lunch';
    final resolvedType = MealType.fromDbValue(rawType) ?? MealType.lunch;
    return CookedMealEntry(
      recipeId: json['recipeId'] as String? ?? '',
      recipeName: json['recipeName'] as String? ?? '',
      mealType: resolvedType,
    );
  }
}

class NotificationCenterSnapshot {
  const NotificationCenterSnapshot({
    required this.notificationsEnabled,
    required this.reminderTime,
    required this.expiryAlerts,
    this.todayTopPick,
    this.cookedTodayMeals = const [],
    this.leftoverExpiringTodayItems = const [],
  });

  const NotificationCenterSnapshot.empty()
      : notificationsEnabled = true,
        reminderTime = '11:00:00',
        expiryAlerts = const [],
        todayTopPick = null,
        cookedTodayMeals = const [],
        leftoverExpiringTodayItems = const [];

  final bool notificationsEnabled;
  final String reminderTime;
  final List<ExpiryRescueAlert> expiryAlerts;
  final RecommendedRecipeModel? todayTopPick;
  final List<CookedMealEntry> cookedTodayMeals;
  final List<PantryItemModel> leftoverExpiringTodayItems;

  /// True ONLY when a lunch meal has been cooked/logged today.
  /// Breakfast, dinner, or side dishes never suppress today's lunch reminder
  /// or today's top lunch pick.
  bool get hasCookedLunchToday =>
      cookedTodayMeals.any((entry) => entry.mealType == MealType.lunch);

  String? get cookedLunchRecipeName => cookedTodayMeals
      .where((entry) => entry.mealType == MealType.lunch)
      .map((entry) => entry.recipeName)
      .firstOrNull;

  NotificationCenterSnapshot copyWith({
    bool? notificationsEnabled,
    String? reminderTime,
    List<ExpiryRescueAlert>? expiryAlerts,
    RecommendedRecipeModel? todayTopPick,
    bool clearTodayTopPick = false,
    List<CookedMealEntry>? cookedTodayMeals,
    List<PantryItemModel>? leftoverExpiringTodayItems,
  }) {
    return NotificationCenterSnapshot(
      notificationsEnabled: notificationsEnabled ?? this.notificationsEnabled,
      reminderTime: reminderTime ?? this.reminderTime,
      expiryAlerts: expiryAlerts ?? this.expiryAlerts,
      todayTopPick:
          clearTodayTopPick ? null : (todayTopPick ?? this.todayTopPick),
      cookedTodayMeals: cookedTodayMeals ?? this.cookedTodayMeals,
      leftoverExpiringTodayItems:
          leftoverExpiringTodayItems ?? this.leftoverExpiringTodayItems,
    );
  }
}

class NotificationSchedulerService {
  NotificationSchedulerService({
    required LocalNotificationService localNotificationService,
    required RecipeRecommendationEngine recipeRecommendationEngine,
    DateTime Function()? clock,
  })  : _localNotifications = localNotificationService,
        _engine = recipeRecommendationEngine,
        _clock = clock ?? DateTime.now;

  final LocalNotificationService _localNotifications;
  final RecipeRecommendationEngine _engine;
  final DateTime Function() _clock;

  DateTime _now() => _clock();

  /// Live snapshot powering NotificationsView across all tabs.
  final ValueNotifier<NotificationCenterSnapshot> snapshotNotifier =
      ValueNotifier<NotificationCenterSnapshot>(
    const NotificationCenterSnapshot.empty(),
  );

  /// Live count of active pantry alerts for the bell badge.
  final ValueNotifier<int> alertsCountNotifier = ValueNotifier<int>(0);

  static const int _dailyBaseId = 1000;
  static const int _expiryBaseId = 2000;
  static const int _daysToSchedule = 7;
  // iOS caps pending local notifications at 64 (7 daily + 54 expiry = 61)
  static const int _maxExpiryNotifications = 54;

  static const String _dismissedKeysPref = 'notif_dismissed_expiry_keys_v2';
  static const String _snoozedTodayDatePref = 'notif_snoozed_today_date_v1';
  static const String _snoozedTodayIdsPref = 'notif_snoozed_today_ids_v1';
  static const String _legacyCookedTodayDatePref = 'notif_cooked_today_date_v1';
  static const String _legacyCookedTodayNamePref = 'notif_cooked_today_name_v1';
  static const String _cookedTodayDatePref = 'notif_cooked_today_date_v2';
  static const String _cookedTodayMealsPref = 'notif_cooked_today_meals_v2';

  /// When true, the user explicitly edited their reminder time today, so we
  /// still fire today's reminder if the new time is still ahead of now.
  bool _allowTodayAfterCustomTime = false;
  String? _lastScheduledSignature;

  // Last known sync inputs so manual dismiss/cooking can immediately reschedule.
  HouseholdModel? _lastHousehold;
  List<RecipeModel> _lastAllRecipes = const [];
  List<PantryItemModel> _lastPantryItems = const [];
  Set<String> _lastRecentMealIds = const {};

  String _todayIso() {
    final now = _now();
    return '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
  }

  String _alertKey(PantryItemModel item) {
    final exp = item.expiryDate;
    final expStr = exp != null
        ? '${exp.year}-${exp.month.toString().padLeft(2, '0')}-${exp.day.toString().padLeft(2, '0')}'
        : 'none';
    return '${item.id}_$expStr';
  }

  Set<String> _getDismissedKeys() {
    return (CacheHelper.getStringList(key: _dismissedKeysPref) ?? const [])
        .toSet();
  }

  Future<void> _saveDismissedKeys(Set<String> keys) async {
    await CacheHelper.saveData(
      key: _dismissedKeysPref,
      value: keys.toList(),
    );
  }

  Set<String> _getSnoozedTodayItemIds() {
    final savedDate = CacheHelper.getString(key: _snoozedTodayDatePref);
    if (savedDate == _todayIso()) {
      return (CacheHelper.getStringList(key: _snoozedTodayIdsPref) ?? const [])
          .toSet();
    }
    return {};
  }

  Future<void> _saveSnoozedTodayItemIds(Set<String> itemIds) async {
    await CacheHelper.saveData(key: _snoozedTodayDatePref, value: _todayIso());
    await CacheHelper.saveData(
      key: _snoozedTodayIdsPref,
      value: itemIds.toList(),
    );
  }

  List<CookedMealEntry> _getCookedTodayMeals() {
    final savedDate = CacheHelper.getString(key: _cookedTodayDatePref);
    if (savedDate != _todayIso()) return const [];
    final raw = CacheHelper.getString(key: _cookedTodayMealsPref);
    if (raw == null || raw.isEmpty) return const [];
    try {
      final decoded = jsonDecode(raw) as List<dynamic>;
      return decoded
          .whereType<Map<String, dynamic>>()
          .map(CookedMealEntry.fromJson)
          .where((e) => e.recipeName.isNotEmpty)
          .toList();
    } catch (_) {
      return const [];
    }
  }

  Future<void> _saveCookedTodayMeals(List<CookedMealEntry> meals) async {
    await CacheHelper.removeData(key: _legacyCookedTodayDatePref);
    await CacheHelper.removeData(key: _legacyCookedTodayNamePref);
    if (meals.isEmpty) {
      await CacheHelper.removeData(key: _cookedTodayDatePref);
      await CacheHelper.removeData(key: _cookedTodayMealsPref);
      return;
    }
    await CacheHelper.saveData(key: _cookedTodayDatePref, value: _todayIso());
    await CacheHelper.saveData(
      key: _cookedTodayMealsPref,
      value: jsonEncode(meals.map((e) => e.toJson()).toList()),
    );
  }

  /// Called when the user finishes cooking or logs a meal today:
  /// - Snoozes expiry alerts for ingredients used in [recipe] for TODAY only
  ///   (so if leftovers still remain tomorrow, tomorrow suggests a fresh rescue meal!)
  /// - Records the exact [MealType] (breakfast / lunch / dinner / side) so ONLY
  ///   logging a **lunch** meal suppresses today's lunch reminder and lunch top pick.
  Future<void> markRecipeCooked(
    RecipeModel recipe, {
    MealType? mealType,
  }) async {
    final resolvedMealType = MealType.resolveForRecipe(
      recipe,
      preferredMealType: mealType,
      now: _now(),
    );

    final usedIngredientIds =
        recipe.ingredients.map((i) => i.ingredientId).toSet();

    final snoozedToday = _getSnoozedTodayItemIds();
    for (final alert in snapshotNotifier.value.expiryAlerts) {
      final ingId = alert.item.ingredientId;
      if (ingId != null && usedIngredientIds.contains(ingId)) {
        snoozedToday.add(alert.item.id);
      }
    }
    await _saveSnoozedTodayItemIds(snoozedToday);

    final existingMeals = List<CookedMealEntry>.of(_getCookedTodayMeals());
    final newEntry = CookedMealEntry(
      recipeId: recipe.id,
      recipeName: recipe.nameAr,
      mealType: resolvedMealType,
    );
    final existingIdx = existingMeals.indexWhere((e) => e.recipeId == recipe.id);
    if (existingIdx >= 0) {
      existingMeals[existingIdx] = newEntry;
    } else {
      existingMeals.add(newEntry);
    }
    await _saveCookedTodayMeals(existingMeals);

    if (resolvedMealType == MealType.lunch) {
      _allowTodayAfterCustomTime = false;
    }

    final hasCookedLunch =
        existingMeals.any((e) => e.mealType == MealType.lunch);

    final remainingAlerts = snapshotNotifier.value.expiryAlerts
        .where((a) => !snoozedToday.contains(a.item.id))
        .toList();
    final leftoverItems = _lastPantryItems
        .where((item) =>
            snoozedToday.contains(item.id) &&
            item.expiryDate != null &&
            item.quantity > 0 &&
            item.isExpiringSoon(thresholdDays: 3))
        .toList();

    snapshotNotifier.value = snapshotNotifier.value.copyWith(
      expiryAlerts: remainingAlerts,
      clearTodayTopPick: hasCookedLunch,
      cookedTodayMeals: existingMeals,
      leftoverExpiringTodayItems: leftoverItems,
    );
    alertsCountNotifier.value = remainingAlerts.length;
  }

  /// Removes a meal cooked today (e.g. when deleted from Meal History) and
  /// re-syncs today's top pick and daily lunch reminder immediately.
  Future<void> unmarkRecipeCooked(String recipeId) async {
    final existingMeals = _getCookedTodayMeals();
    final updated =
        existingMeals.where((entry) => entry.recipeId != recipeId).toList();
    if (updated.length == existingMeals.length) return;

    await _saveCookedTodayMeals(updated);
    snapshotNotifier.value = snapshotNotifier.value.copyWith(
      cookedTodayMeals: updated,
    );
    _lastScheduledSignature = null;
    await _resyncIfReady();
  }

  /// Called when the user explicitly changes their reminder time so today's
  /// reminder still triggers if the newly chosen time is in the future today.
  void allowReminderToday() {
    _allowTodayAfterCustomTime = true;
    _lastScheduledSignature = null;
  }

  /// Dismisses a single expiry alert from NotificationsView & cancels its OS alerts.
  Future<void> dismissExpiryAlert(PantryItemModel item) async {
    final dismissed = _getDismissedKeys()..add(_alertKey(item));
    await _saveDismissedKeys(dismissed);

    final remaining = snapshotNotifier.value.expiryAlerts
        .where((a) => _alertKey(a.item) != _alertKey(item))
        .toList();

    snapshotNotifier.value = snapshotNotifier.value.copyWith(
      expiryAlerts: remaining,
    );
    alertsCountNotifier.value = remaining.length;

    await _resyncIfReady();
  }

  /// Dismisses all currently visible expiry alerts.
  Future<void> dismissAllExpiryAlerts() async {
    final dismissed = _getDismissedKeys();
    for (final alert in snapshotNotifier.value.expiryAlerts) {
      dismissed.add(_alertKey(alert.item));
    }
    await _saveDismissedKeys(dismissed);

    snapshotNotifier.value = snapshotNotifier.value.copyWith(
      expiryAlerts: const [],
    );
    alertsCountNotifier.value = 0;

    await _resyncIfReady();
  }

  Future<void> _resyncIfReady() async {
    final household = _lastHousehold;
    if (household == null || _lastAllRecipes.isEmpty) return;
    await syncAll(
      household: household,
      allRecipes: _lastAllRecipes,
      pantryItems: _lastPantryItems,
      recentMealLogRecipeIds: _lastRecentMealIds,
    );
  }

  /// بتعيد حساب وجدولة كل الإشعارات الديناميكية بناءً على آخر حالة للبيت والمطبخ
  Future<void> syncAll({
    required HouseholdModel household,
    required List<RecipeModel> allRecipes,
    required List<PantryItemModel> pantryItems,
    required Set<String> recentMealLogRecipeIds,
  }) async {
    _lastHousehold = household;
    _lastAllRecipes = allRecipes;
    _lastPantryItems = pantryItems;
    _lastRecentMealIds = recentMealLogRecipeIds;

    final now = _now();
    final dismissedKeys = _getDismissedKeys();
    final snoozedTodayIds = _getSnoozedTodayItemIds();
    final cookedTodayMeals = _getCookedTodayMeals();
    final hasCookedLunch =
        cookedTodayMeals.any((entry) => entry.mealType == MealType.lunch);

    // 1. نحسب أفضل وصفات الغداء وتنبيهات الصلاحية الحية لمركز الإشعارات (حتى لو الإشعارات مقفولة)
    final recommended = _engine.recommend(
      allRecipes: allRecipes,
      household: household,
      pantryItems: pantryItems,
      recentMealLogRecipeIds: recentMealLogRecipeIds,
      mealType: MealType.lunch,
      now: now,
    );

    final nonRecentRecommended = recommended
        .where((r) => !recentMealLogRecipeIds.contains(r.recipe.id))
        .toList();
    final freshPool =
        nonRecentRecommended.isNotEmpty ? nonRecentRecommended : recommended;

    final urgentItems = pantryItems
        .where((item) =>
            item.expiryDate != null &&
            item.quantity > 0 &&
            (item.isExpiredAt(now) ||
                ((item.daysUntilExpiry(now) ?? 99) <= 3 &&
                    (item.daysUntilExpiry(now) ?? -1) >= 0)) &&
            !dismissedKeys.contains(_alertKey(item)) &&
            !snoozedTodayIds.contains(item.id))
        .toList()
      ..sort((a, b) => a.expiryDate!.compareTo(b.expiryDate!));

    final nonRecentRecipes = allRecipes
        .where((r) => !recentMealLogRecipeIds.contains(r.id))
        .toList();
    final rescueRecipePool =
        nonRecentRecipes.isNotEmpty ? nonRecentRecipes : allRecipes;

    final expiryAlerts = urgentItems.map((item) {
      final rescue = (!item.isExpiredAt(now) && item.ingredientId != null)
          ? _engine.findBestRescueRecipeForIngredient(
              ingredientId: item.ingredientId!,
              allRecipes: rescueRecipePool,
              household: household,
              pantryItems: pantryItems,
              recentMealLogRecipeIds: recentMealLogRecipeIds,
              now: now,
            )
          : null;
      return ExpiryRescueAlert(item: item, rescueRecipe: rescue);
    }).toList();

    final leftoverExpiringTodayItems = pantryItems
        .where((item) =>
            snoozedTodayIds.contains(item.id) &&
            item.expiryDate != null &&
            item.quantity > 0 &&
            ((item.daysUntilExpiry(now) ?? 99) <= 3 &&
                (item.daysUntilExpiry(now) ?? -1) >= 0) &&
            !dismissedKeys.contains(_alertKey(item)))
        .toList()
      ..sort((a, b) => a.expiryDate!.compareTo(b.expiryDate!));

    snapshotNotifier.value = NotificationCenterSnapshot(
      notificationsEnabled: household.notificationsEnabled,
      reminderTime: household.reminderTime,
      expiryAlerts: expiryAlerts,
      todayTopPick: hasCookedLunch
          ? null
          : (freshPool.isNotEmpty ? freshPool.first : null),
      cookedTodayMeals: cookedTodayMeals,
      leftoverExpiringTodayItems: leftoverExpiringTodayItems,
    );
    alertsCountNotifier.value = expiryAlerts.length;

    // 2. لو المستخدم قافل الإشعارات، نلغي كل المجدول ونقف
    if (!household.notificationsEnabled) {
      if (_lastScheduledSignature != 'disabled') {
        _lastScheduledSignature = 'disabled';
        await _localNotifications.cancelAll();
      }
      return;
    }

    final trackedItems = pantryItems
        .where((item) =>
            item.expiryDate != null &&
            item.quantity > 0 &&
            (item.daysUntilExpiry(now) ?? -1) >= 0 &&
            !dismissedKeys.contains(_alertKey(item)))
        .toList()
      ..sort((a, b) => a.expiryDate!.compareTo(b.expiryDate!));

    // 3. نحسب بصمة سريعة للجدول — لو ماتغيرش من آخر مرة نتخطى cancelAll + نداءات النظام!
    final cookedLunchTodayFlag = hasCookedLunch && !_allowTodayAfterCustomTime;
    final topPicksSig = freshPool
        .take(_daysToSchedule)
        .map((r) => '${r.recipe.id}:${r.missingCostEgp}')
        .join(',');
    final expirySig = trackedItems
        .take(25)
        .map((i) => '${_alertKey(i)}:${snoozedTodayIds.contains(i.id)}')
        .join(',');
    final scheduleSignature =
        '${_todayIso()}|${household.reminderTime}|$cookedLunchTodayFlag|$topPicksSig|$expirySig';

    if (scheduleSignature == _lastScheduledSignature) {
      return;
    }
    _lastScheduledSignature = scheduleSignature;

    // 4. نمسح الجدول القديم عشان ميبقاش فيه إشعارات لمكونات اتمسحت أو وقت قديم
    await _localNotifications.cancelAll();

    // 5. نجدول تذكير الغدا للـ 7 أيام الجاية مع محاكاة حالة المطبخ والصلاحية لكل يوم
    // (فقط لو طبخ الغداء النهارده وما غيّرش الوقت نبدأ من بكرة)
    await _scheduleDailyLunchReminders(
      household: household,
      allRecipes: allRecipes,
      pantryItems: pantryItems,
      recentMealLogRecipeIds: recentMealLogRecipeIds,
      todayRecommended: freshPool,
      cookedLunchToday: cookedLunchTodayFlag,
    );

    // 6. نجدول تنبيهات إنقاذ المكونات اللي ليها تاريخ صلاحية ولسه متعالجتش
    await _schedulePantryExpiryAlerts(
      household: household,
      allRecipes: rescueRecipePool,
      pantryItems: pantryItems,
      trackedItems: trackedItems,
      recentMealLogRecipeIds: recentMealLogRecipeIds,
      snoozedTodayIds: snoozedTodayIds,
    );
  }

  /// إلغاء كل الإشعارات وتصفير مركز الإشعارات (مثلاً عند تسجيل الخروج)
  Future<void> clearAll() async {
    _lastHousehold = null;
    _lastAllRecipes = const [];
    _lastPantryItems = const [];
    _lastRecentMealIds = const {};
    _lastScheduledSignature = null;
    alertsCountNotifier.value = 0;
    snapshotNotifier.value = const NotificationCenterSnapshot.empty();
    await CacheHelper.removeData(key: _dismissedKeysPref);
    await CacheHelper.removeData(key: _snoozedTodayDatePref);
    await CacheHelper.removeData(key: _snoozedTodayIdsPref);
    await CacheHelper.removeData(key: _legacyCookedTodayDatePref);
    await CacheHelper.removeData(key: _legacyCookedTodayNamePref);
    await CacheHelper.removeData(key: _cookedTodayDatePref);
    await CacheHelper.removeData(key: _cookedTodayMealsPref);
    await _localNotifications.cancelAll();
  }

  // جدولة إشعارات الغدا اليومية بناءً على حالة المطبخ والصلاحية في كل يوم مستقبلي على حدة
  Future<void> _scheduleDailyLunchReminders({
    required HouseholdModel household,
    required List<RecipeModel> allRecipes,
    required List<PantryItemModel> pantryItems,
    required Set<String> recentMealLogRecipeIds,
    required List<RecommendedRecipeModel> todayRecommended,
    required bool cookedLunchToday,
  }) async {
    if (allRecipes.isEmpty) return;

    final (hour, minute) = _parseReminderTime(household.reminderTime);
    final now = _now();

    // لو طبخ غداء النهارده أو معاد النهارده عدى بالفعل، نبدأ الجدولة من بكرة
    final todayAtReminder =
        DateTime(now.year, now.month, now.day, hour, minute);
    final startOffset =
        (!cookedLunchToday && todayAtReminder.isAfter(now)) ? 0 : 1;

    final pickedRecipeIds = <String>{};

    for (var i = 0; i < _daysToSchedule; i++) {
      final dayOffset = startOffset + i;
      final targetDate = DateTime(
        now.year,
        now.month,
        now.day + dayOffset,
        hour,
        minute,
      );

      // Re-evaluate pantry availability & expiry AS OF targetDate so an item
      // that expires before targetDate is NEVER promoted as "rescue before it
      // spoils" in a future day's scheduled lunch notification.
      final List<RecommendedRecipeModel> dayPool;
      if (dayOffset == 0 && pickedRecipeIds.isEmpty) {
        dayPool = todayRecommended;
      } else {
        final dayRecs = _engine.recommend(
          allRecipes: allRecipes,
          household: household,
          pantryItems: pantryItems,
          recentMealLogRecipeIds: recentMealLogRecipeIds,
          recentlyShownRecipeIds: pickedRecipeIds,
          mealType: MealType.lunch,
          shuffleSeed: i,
          now: targetDate,
        );
        final nonRecent = dayRecs
            .where((r) => !recentMealLogRecipeIds.contains(r.recipe.id))
            .toList();
        dayPool = nonRecent.isNotEmpty ? nonRecent : dayRecs;
      }

      if (dayPool.isEmpty) continue;

      final rec = dayPool.firstWhere(
        (r) => !pickedRecipeIds.contains(r.recipe.id),
        orElse: () => dayPool.first,
      );
      pickedRecipeIds.add(rec.recipe.id);

      final recipe = rec.recipe;
      final title = 'اقتراح غدا النهارده: ${recipe.nameAr} 🍲';
      final body = _buildDailyBody(rec);

      await _localNotifications.scheduleAt(
        id: _dailyBaseId + i,
        title: title,
        body: body,
        scheduledDate: targetDate,
        payload: 'recipe:${recipe.id}',
      );
    }
  }

  String _buildDailyBody(RecommendedRecipeModel rec) {
    if (rec.rescuedIngredientNames.isNotEmpty) {
      final rescued = rec.rescuedIngredientNames.take(2).join(' و');
      return 'هتنقذ بيها $rescued قبل ما يبوظوا — وتجهز في ${rec.recipe.totalTimeMin} دقيقة!';
    }
    if (rec.missingCostEgp <= 0) {
      return 'كل مكوناتها في مطبخك وجاهزة للطبخ في ${rec.recipe.totalTimeMin} دقيقة!';
    }
    return '${rec.matchPercent}% من مكوناتها عندك، وناقصك حوالي ${rec.missingCostEgp} ج.م بس.';
  }

  // جدولة إشعارات إنقاذ المكونات اللي ليها تاريخ صلاحية
  Future<void> _schedulePantryExpiryAlerts({
    required HouseholdModel household,
    required List<RecipeModel> allRecipes,
    required List<PantryItemModel> pantryItems,
    required List<PantryItemModel> trackedItems,
    required Set<String> recentMealLogRecipeIds,
    required Set<String> snoozedTodayIds,
  }) async {
    final now = _now();
    var nextId = _expiryBaseId;
    var scheduledCount = 0;

    Future<bool> trySchedule({
      required String title,
      required String body,
      required DateTime scheduledDate,
      required String payload,
    }) async {
      if (scheduledCount >= _maxExpiryNotifications) return false;
      if (!scheduledDate.isAfter(now)) return false;

      await _localNotifications.scheduleAt(
        id: nextId++,
        title: title,
        body: body,
        scheduledDate: scheduledDate,
        payload: payload,
        isExpiryChannel: true,
      );
      scheduledCount++;
      return true;
    }

    // بحد أقصى _maxExpiryNotifications (54 إشعار + 7 يومي = 61 <= 64 حد iOS)
    for (final item in trackedItems) {
      if (scheduledCount >= _maxExpiryNotifications) break;

      final exp = item.expiryDate!;
      final daysLeft = item.daysUntilExpiry(now) ?? -1;
      final isSnoozedToday = snoozedTodayIds.contains(item.id);

      final twoDaysBefore = DateTime(exp.year, exp.month, exp.day - 2, 10, 0);
      final oneDayBeforeMorning =
          DateTime(exp.year, exp.month, exp.day - 1, 10, 0);
      // لو المكون صلاحيته بكرة وأُضيف النهارده بعد 10 ص، نبعت تنبيه 6 م النهارده للتحضير
      final oneDayBeforeTarget = (!oneDayBeforeMorning.isAfter(now) &&
              daysLeft == 1 &&
              !isSnoozedToday)
          ? DateTime(now.year, now.month, now.day, 18, 0)
          : oneDayBeforeMorning;
      final sameDayMorning = DateTime(exp.year, exp.month, exp.day, 9, 30);

      final canScheduleTwoDaysBefore =
          !(isSnoozedToday && daysLeft == 2) && twoDaysBefore.isAfter(now);
      final canScheduleOneDayBefore =
          !(isSnoozedToday && daysLeft == 1) && oneDayBeforeTarget.isAfter(now);
      final canScheduleSameDay =
          !(isSnoozedToday && daysLeft == 0) && sameDayMorning.isAfter(now);
      final hasAnyFutureAlert = canScheduleTwoDaysBefore ||
          canScheduleOneDayBefore ||
          canScheduleSameDay;
      if (!hasAnyFutureAlert) continue;

      final rescue = item.ingredientId != null
          ? _engine.findBestRescueRecipeForIngredient(
              ingredientId: item.ingredientId!,
              allRecipes: allRecipes,
              household: household,
              pantryItems: pantryItems,
              recentMealLogRecipeIds: recentMealLogRecipeIds,
              now: now,
            )
          : null;

      final payload = rescue != null ? 'recipe:${rescue.recipe.id}' : 'kitchen';

      // تنبيه 1: قبل الانتهاء بيومين الساعة 10:00 صباحاً
      if (canScheduleTwoDaysBefore) {
        await trySchedule(
          title: 'الحق ${item.displayName} قبل ما يبوظ 🌿',
          body: rescue != null
              ? 'فاضله يومين — تقدر تعمل بيه «${rescue.recipe.nameAr}» وتنقذه!'
              : 'فاضله يومين في ${item.storageLocation} — افتح مطبخك قبل ما ينتهي.',
          scheduledDate: twoDaysBefore,
          payload: payload,
        );
      }

      // تنبيه 2: قبل الانتهاء بيوم (10:00 صباحاً، أو 6:00 مساءً لو أُضيف النهارده بعد 10 ص)
      if (canScheduleOneDayBefore) {
        await trySchedule(
          title: '${item.displayName} صلاحيته بتنتهي بكرة ⏳',
          body: rescue != null
              ? 'فاضله يوم واحد بس — تقدر تستغله في «${rescue.recipe.nameAr}» قبل ما يبوظ!'
              : 'فاضله يوم واحد في ${item.storageLocation} — افتح مطبخك قبل ما ينتهي.',
          scheduledDate: oneDayBeforeTarget,
          payload: payload,
        );
      }

      // تنبيه 3: يوم الانتهاء الصبح الساعة 9:30 صباحاً
      if (canScheduleSameDay) {
        await trySchedule(
          title: 'آخر يوم لـ ${item.displayName} ⏰',
          body: rescue != null
              ? 'صلاحيته بتنتهي النهارده — أنقذه بوصفة «${rescue.recipe.nameAr}»!'
              : 'صلاحيته بتنتهي النهارده في ${item.storageLocation} — راجع مطبخك.',
          scheduledDate: sameDayMorning,
          payload: payload,
        );
      }
    }
  }

  /// بتحوّل '11:00:00' أو '14:30' لـ (hour, minute)
  (int, int) _parseReminderTime(String raw) {
    final parts = raw.split(':');
    final hour = parts.isNotEmpty ? (int.tryParse(parts[0]) ?? 11) : 11;
    final minute = parts.length > 1 ? (int.tryParse(parts[1]) ?? 0) : 0;
    return (hour.clamp(0, 23), minute.clamp(0, 59));
  }
}
