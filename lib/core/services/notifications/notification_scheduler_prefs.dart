import 'dart:convert';

import 'package:tadbirrah/core/cache/cache_helper.dart';
import 'package:tadbirrah/core/services/notifications/notification_center_models.dart';

/// Persists daily notification center state (dismissed expiry alerts,
/// snoozed-today item IDs, and meals cooked today) in [CacheHelper].
class NotificationSchedulerPrefs {
  const NotificationSchedulerPrefs();

  static const String _dismissedKeysPref = 'notif_dismissed_expiry_keys_v2';
  static const String _snoozedTodayDatePref = 'notif_snoozed_today_date_v1';
  static const String _snoozedTodayIdsPref = 'notif_snoozed_today_ids_v1';
  static const String _legacyCookedTodayDatePref = 'notif_cooked_today_date_v1';
  static const String _legacyCookedTodayNamePref = 'notif_cooked_today_name_v1';
  static const String _cookedTodayDatePref = 'notif_cooked_today_date_v2';
  static const String _cookedTodayMealsPref = 'notif_cooked_today_meals_v2';

  Set<String> getDismissedKeys() {
    return (CacheHelper.getStringList(key: _dismissedKeysPref) ?? const [])
        .toSet();
  }

  Future<void> saveDismissedKeys(Set<String> keys) async {
    await CacheHelper.saveData(
      key: _dismissedKeysPref,
      value: keys.toList(),
    );
  }

  Set<String> getSnoozedTodayItemIds(String todayIso) {
    final savedDate = CacheHelper.getString(key: _snoozedTodayDatePref);
    if (savedDate == todayIso) {
      return (CacheHelper.getStringList(key: _snoozedTodayIdsPref) ?? const [])
          .toSet();
    }
    return {};
  }

  Future<void> saveSnoozedTodayItemIds(
    String todayIso,
    Set<String> itemIds,
  ) async {
    await CacheHelper.saveData(key: _snoozedTodayDatePref, value: todayIso);
    await CacheHelper.saveData(
      key: _snoozedTodayIdsPref,
      value: itemIds.toList(),
    );
  }

  List<CookedMealEntry> getCookedTodayMeals(String todayIso) {
    final savedDate = CacheHelper.getString(key: _cookedTodayDatePref);
    if (savedDate != todayIso) return const [];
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

  Future<void> saveCookedTodayMeals(
    String todayIso,
    List<CookedMealEntry> meals,
  ) async {
    await CacheHelper.removeData(key: _legacyCookedTodayDatePref);
    await CacheHelper.removeData(key: _legacyCookedTodayNamePref);
    if (meals.isEmpty) {
      await CacheHelper.removeData(key: _cookedTodayDatePref);
      await CacheHelper.removeData(key: _cookedTodayMealsPref);
      return;
    }
    await CacheHelper.saveData(key: _cookedTodayDatePref, value: todayIso);
    await CacheHelper.saveData(
      key: _cookedTodayMealsPref,
      value: jsonEncode(meals.map((e) => e.toJson()).toList()),
    );
  }

  Future<void> clearAll() async {
    await CacheHelper.removeData(key: _dismissedKeysPref);
    await CacheHelper.removeData(key: _snoozedTodayDatePref);
    await CacheHelper.removeData(key: _snoozedTodayIdsPref);
    await CacheHelper.removeData(key: _legacyCookedTodayDatePref);
    await CacheHelper.removeData(key: _legacyCookedTodayNamePref);
    await CacheHelper.removeData(key: _cookedTodayDatePref);
    await CacheHelper.removeData(key: _cookedTodayMealsPref);
  }
}
