import 'package:tadbirrah/features/home/data/models/recommended_recipe_model.dart';
import 'package:tadbirrah/features/home/data/services/recommendation/recommendation_context.dart';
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
