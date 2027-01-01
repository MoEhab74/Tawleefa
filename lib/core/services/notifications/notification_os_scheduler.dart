import 'package:tadbirrah/core/services/local_notification_service.dart';
import 'package:tadbirrah/core/shared/household/data/models/household_model.dart';
import 'package:tadbirrah/features/home/data/models/recipe_model.dart';
import 'package:tadbirrah/features/home/data/models/recommended_recipe_model.dart';
import 'package:tadbirrah/features/home/data/services/recipe_recommendation_engine.dart';
import 'package:tadbirrah/features/kitchen/data/models/pantry_item_model.dart';

/// Handles OS-level scheduling for daily lunch reminders (7-day horizon with
/// per-day expiry simulation) and pantry expiry rescue alerts (iOS 64-cap safe).
class NotificationOsScheduler {
  const NotificationOsScheduler({
    required LocalNotificationService localNotifications,
    required RecipeRecommendationEngine engine,
  })  : _localNotifications = localNotifications,
        _engine = engine;

  final LocalNotificationService _localNotifications;
  final RecipeRecommendationEngine _engine;

  static const int dailyBaseId = 1000;
  static const int expiryBaseId = 2000;
  static const int daysToSchedule = 7;
  // iOS caps pending local notifications at 64 (7 daily + 54 expiry = 61)
  static const int maxExpiryNotifications = 54;

  /// Schedules up to 7 daily lunch reminders, simulating pantry & expiry state
  /// AS OF each target day so expired items are never promoted for rescue.
  Future<void> scheduleDailyLunchReminders({
    required DateTime now,
    required HouseholdModel household,
    required List<RecipeModel> allRecipes,
    required List<PantryItemModel> pantryItems,
    required Set<String> recentMealLogRecipeIds,
    required List<RecommendedRecipeModel> todayRecommended,
    required bool cookedLunchToday,
  }) async {
    if (allRecipes.isEmpty) return;

    final (hour, minute) = _parseReminderTime(household.reminderTime);
    final todayAtReminder =
        DateTime(now.year, now.month, now.day, hour, minute);
    final startOffset =
        (!cookedLunchToday && todayAtReminder.isAfter(now)) ? 0 : 1;

    final pickedRecipeIds = <String>{};

    for (var i = 0; i < daysToSchedule; i++) {
      final dayOffset = startOffset + i;
      final targetDate = DateTime(
        now.year,
        now.month,
        now.day + dayOffset,
        hour,
        minute,
      );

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
      await _localNotifications.scheduleAt(
        id: dailyBaseId + i,
        title: 'اقتراح غدا النهارده: ${recipe.nameAr} 🍲',
        body: _buildDailyBody(rec),
        scheduledDate: targetDate,
        payload: 'recipe:${recipe.id}',
      );
    }
  }

  /// Schedules 2-days-before, 1-day-before, and same-day rescue alerts for
  /// non-expired pantry items with expiry dates.
  Future<void> schedulePantryExpiryAlerts({
    required DateTime now,
    required HouseholdModel household,
    required List<RecipeModel> allRecipes,
    required List<PantryItemModel> pantryItems,
    required List<PantryItemModel> trackedItems,
    required Set<String> recentMealLogRecipeIds,
    required Set<String> snoozedTodayIds,
  }) async {
    var nextId = expiryBaseId;
    var scheduledCount = 0;

    Future<bool> trySchedule({
      required String title,
      required String body,
      required DateTime scheduledDate,
      required String payload,
    }) async {
      if (scheduledCount >= maxExpiryNotifications) return false;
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

    for (final item in trackedItems) {
      if (scheduledCount >= maxExpiryNotifications) break;

      final exp = item.expiryDate!;
      final daysLeft = item.daysUntilExpiry(now) ?? -1;
      final isSnoozedToday = snoozedTodayIds.contains(item.id);

      final twoDaysBefore = DateTime(exp.year, exp.month, exp.day - 2, 10, 0);
      final oneDayBeforeMorning =
          DateTime(exp.year, exp.month, exp.day - 1, 10, 0);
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
      if (!canScheduleTwoDaysBefore &&
          !canScheduleOneDayBefore &&
          !canScheduleSameDay) {
        continue;
      }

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

  (int, int) _parseReminderTime(String raw) {
    final parts = raw.split(':');
    final hour = parts.isNotEmpty ? (int.tryParse(parts[0]) ?? 11) : 11;
    final minute = parts.length > 1 ? (int.tryParse(parts[1]) ?? 0) : 0;
    return (hour.clamp(0, 23), minute.clamp(0, 59));
  }
}
