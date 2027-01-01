import 'package:flutter/foundation.dart';
import 'package:tadbirrah/core/services/local_notification_service.dart';
import 'package:tadbirrah/core/services/notifications/notification_center_models.dart';
import 'package:tadbirrah/core/services/notifications/notification_os_scheduler.dart';
import 'package:tadbirrah/core/services/notifications/notification_scheduler_prefs.dart';
import 'package:tadbirrah/core/shared/household/data/models/household_model.dart';
import 'package:tadbirrah/features/home/data/models/recipe_model.dart';
import 'package:tadbirrah/features/home/data/services/recipe_recommendation_engine.dart';
import 'package:tadbirrah/features/kitchen/data/models/pantry_item_model.dart';

export 'package:tadbirrah/core/services/notifications/notification_center_models.dart';

class NotificationSchedulerService {
  NotificationSchedulerService({
    required LocalNotificationService localNotificationService,
    required RecipeRecommendationEngine recipeRecommendationEngine,
    DateTime Function()? clock,
    NotificationSchedulerPrefs prefs = const NotificationSchedulerPrefs(),
  })  : _localNotifications = localNotificationService,
        _engine = recipeRecommendationEngine,
        _clock = clock ?? DateTime.now,
        _prefs = prefs,
        _osScheduler = NotificationOsScheduler(
          localNotifications: localNotificationService,
          engine: recipeRecommendationEngine,
        );

  final LocalNotificationService _localNotifications;
  final RecipeRecommendationEngine _engine;
  final DateTime Function() _clock;
  final NotificationSchedulerPrefs _prefs;
  final NotificationOsScheduler _osScheduler;

  DateTime _now() => _clock();

  /// Live snapshot powering NotificationsView across all tabs.
  final ValueNotifier<NotificationCenterSnapshot> snapshotNotifier =
      ValueNotifier<NotificationCenterSnapshot>(
    const NotificationCenterSnapshot.empty(),
  );

  /// Live count of active pantry alerts for the bell badge.
  final ValueNotifier<int> alertsCountNotifier = ValueNotifier<int>(0);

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

  /// Called when the user finishes cooking or logs a meal today:
  /// - Snoozes expiry alerts for ingredients used in [recipe] for TODAY only.
  /// - Records the exact [MealType] so ONLY logging a lunch meal suppresses
  ///   today's lunch reminder and lunch top pick.
  Future<void> markRecipeCooked(
    RecipeModel recipe, {
    MealType? mealType,
  }) async {
    final todayIso = _todayIso();
    final resolvedMealType = MealType.resolveForRecipe(
      recipe,
      preferredMealType: mealType,
      now: _now(),
    );

    final usedIngredientIds =
        recipe.ingredients.map((i) => i.ingredientId).toSet();

    final snoozedToday = _prefs.getSnoozedTodayItemIds(todayIso);
    for (final alert in snapshotNotifier.value.expiryAlerts) {
      final ingId = alert.item.ingredientId;
      if (ingId != null && usedIngredientIds.contains(ingId)) {
        snoozedToday.add(alert.item.id);
      }
    }
    await _prefs.saveSnoozedTodayItemIds(todayIso, snoozedToday);

    final existingMeals =
        List<CookedMealEntry>.of(_prefs.getCookedTodayMeals(todayIso));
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
    await _prefs.saveCookedTodayMeals(todayIso, existingMeals);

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
    final todayIso = _todayIso();
    final existingMeals = _prefs.getCookedTodayMeals(todayIso);
    final updated =
        existingMeals.where((entry) => entry.recipeId != recipeId).toList();
    if (updated.length == existingMeals.length) return;

    await _prefs.saveCookedTodayMeals(todayIso, updated);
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
    final dismissed = _prefs.getDismissedKeys()..add(_alertKey(item));
    await _prefs.saveDismissedKeys(dismissed);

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
    final dismissed = _prefs.getDismissedKeys();
    for (final alert in snapshotNotifier.value.expiryAlerts) {
      dismissed.add(_alertKey(alert.item));
    }
    await _prefs.saveDismissedKeys(dismissed);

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

  /// Recomputes live Notification Center state and reschedules OS notifications.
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
    final todayIso = _todayIso();
    final dismissedKeys = _prefs.getDismissedKeys();
    final snoozedTodayIds = _prefs.getSnoozedTodayItemIds(todayIso);
    final cookedTodayMeals = _prefs.getCookedTodayMeals(todayIso);
    final hasCookedLunch =
        cookedTodayMeals.any((entry) => entry.mealType == MealType.lunch);

    // 1. Live Notification Center snapshot (updated even when OS alerts are off)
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

    // 2. If notifications are disabled, cancel OS schedules and stop.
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

    // 3. Signature check to skip redundant OS cancelAll + reschedule calls.
    final cookedLunchTodayFlag = hasCookedLunch && !_allowTodayAfterCustomTime;
    final topPicksSig = freshPool
        .take(NotificationOsScheduler.daysToSchedule)
        .map((r) => '${r.recipe.id}:${r.missingCostEgp}')
        .join(',');
    final expirySig = trackedItems
        .take(25)
        .map((i) => '${_alertKey(i)}:${snoozedTodayIds.contains(i.id)}')
        .join(',');
    final scheduleSignature =
        '$todayIso|${household.reminderTime}|$cookedLunchTodayFlag|$topPicksSig|$expirySig';

    if (scheduleSignature == _lastScheduledSignature) {
      return;
    }
    _lastScheduledSignature = scheduleSignature;

    // 4. Clear stale OS schedules & re-schedule daily + expiry alerts.
    await _localNotifications.cancelAll();

    await _osScheduler.scheduleDailyLunchReminders(
      now: now,
      household: household,
      allRecipes: allRecipes,
      pantryItems: pantryItems,
      recentMealLogRecipeIds: recentMealLogRecipeIds,
      todayRecommended: freshPool,
      cookedLunchToday: cookedLunchTodayFlag,
    );

    await _osScheduler.schedulePantryExpiryAlerts(
      now: now,
      household: household,
      allRecipes: rescueRecipePool,
      pantryItems: pantryItems,
      trackedItems: trackedItems,
      recentMealLogRecipeIds: recentMealLogRecipeIds,
      snoozedTodayIds: snoozedTodayIds,
    );
  }

  /// Cancels all scheduled alerts and resets Notification Center (on logout).
  Future<void> clearAll() async {
    _lastHousehold = null;
    _lastAllRecipes = const [];
    _lastPantryItems = const [];
    _lastRecentMealIds = const {};
    _lastScheduledSignature = null;
    alertsCountNotifier.value = 0;
    snapshotNotifier.value = const NotificationCenterSnapshot.empty();
    await _prefs.clearAll();
    await _localNotifications.cancelAll();
  }
}
