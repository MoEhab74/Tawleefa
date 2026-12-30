import 'package:tadbirrah/core/functions/pantry_unit_converter.dart';
import 'package:tadbirrah/core/shared/household/data/models/ingredient_model.dart';

class PantryItemModel {
  final String id;
  final String householdId;
  final String? ingredientId;
  final String? customName;
  final double quantity;
  final String unit;
  final String storageLocation;
  final DateTime? expiryDate;
  final IngredientModel? ingredient;

  const PantryItemModel({
    required this.id,
    required this.householdId,
    this.ingredientId,
    this.customName,
    required this.quantity,
    required this.unit,
    this.storageLocation = 'درج الثلاجة',
    this.expiryDate,
    this.ingredient,
  });

  String get displayName => ingredient?.nameAr ?? customName ?? '';
  String get category => ingredient?.category ?? 'أخرى';

  /// Whole-day difference from today (0 = today, 1 = tomorrow, <0 = expired).
  /// Uses UTC calendar dates so DST transitions never cause off-by-one errors.
  int? daysUntilExpiry([DateTime? reference]) {
    if (expiryDate == null) return null;
    final now = reference ?? DateTime.now();
    final localNow = now.isUtc ? now.toLocal() : now;
    final todayUtc = DateTime.utc(localNow.year, localNow.month, localNow.day);
    final expUtc =
        DateTime.utc(expiryDate!.year, expiryDate!.month, expiryDate!.day);
    return expUtc.difference(todayUtc).inDays;
  }

  bool isExpiredAt([DateTime? reference]) {
    final days = daysUntilExpiry(reference);
    return days != null && days < 0;
  }

  bool get isExpired => isExpiredAt();

  bool get isExpiringToday {
    final days = daysUntilExpiry();
    return days != null && days == 0;
  }

  /// True when the item expires today or within the next [thresholdDays] days
  /// (and is not already expired).
  bool isExpiringSoon({int thresholdDays = 3, DateTime? reference}) {
    final days = daysUntilExpiry(reference);
    return days != null && days >= 0 && days <= thresholdDays;
  }

  String get formattedQuantity =>
      formatQuantityWithUnit(quantity, unit, category: category);

  factory PantryItemModel.fromJson(Map<String, dynamic> json) {
    final ingredientJson = json['ingredients'] as Map<String, dynamic>?;
    return PantryItemModel(
      id: json['id'] as String? ?? '',
      householdId: json['household_id'] as String? ?? '',
      ingredientId: json['ingredient_id'] as String?,
      customName: json['custom_name'] as String?,
      quantity: (json['quantity'] as num?)?.toDouble() ?? 1,
      unit: json['unit'] as String? ?? '',
      storageLocation: json['storage_location'] as String? ?? 'درج الثلاجة',
      expiryDate: json['expiry_date'] != null
          ? DateTime.tryParse(json['expiry_date'] as String)
          : null,
      ingredient: ingredientJson != null
          ? IngredientModel.fromJson(ingredientJson)
          : null,
    );
  }

  PantryItemModel copyWith({
    double? quantity,
    String? unit,
    String? storageLocation,
    DateTime? expiryDate,
  }) {
    return PantryItemModel(
      id: id,
      householdId: householdId,
      ingredientId: ingredientId,
      customName: customName,
      quantity: quantity ?? this.quantity,
      unit: unit ?? this.unit,
      storageLocation: storageLocation ?? this.storageLocation,
      expiryDate: expiryDate ?? this.expiryDate,
      ingredient: ingredient,
    );
  }
}
