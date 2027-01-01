import 'package:drift/drift.dart' show Value;
import 'package:tadbirrah/core/database/app_database.dart';
import 'package:tadbirrah/core/shared/household/data/models/ingredient_model.dart';
import 'package:tadbirrah/features/kitchen/data/models/pantry_item_model.dart';

/// Maps [PantryItemModel] to/from local Drift rows and Supabase PostgREST payloads.
abstract final class PantryItemMapper {
  static CachedPantryItemsCompanion toCompanion(PantryItemModel item) {
    return CachedPantryItemsCompanion.insert(
      id: item.id,
      householdId: item.householdId,
      ingredientId: item.ingredientId ?? '',
      customName: Value(item.customName),
      quantity: item.quantity,
      unit: item.unit,
      storageLocation: item.storageLocation,
      expiryDate: Value(item.expiryDate),
      ingredientNameAr: Value(item.ingredient?.nameAr),
      ingredientCategory: Value(item.ingredient?.category),
      ingredientAvgPricePerUnit: Value(item.ingredient?.avgPricePerUnit ?? 0),
    );
  }

  static PantryItemModel toModel(CachedPantryItem row) {
    return PantryItemModel(
      id: row.id,
      householdId: row.householdId,
      ingredientId: row.ingredientId.isEmpty ? null : row.ingredientId,
      customName: row.customName,
      quantity: row.quantity,
      unit: row.unit,
      storageLocation: row.storageLocation,
      expiryDate: row.expiryDate,
      ingredient: row.ingredientId.isNotEmpty
          ? IngredientModel(
              id: row.ingredientId,
              nameAr: row.ingredientNameAr ?? '',
              category: row.ingredientCategory ?? 'أخرى',
              defaultUnit: row.unit,
              avgPricePerUnit: row.ingredientAvgPricePerUnit,
            )
          : null,
    );
  }

  static Map<String, dynamic> toRemotePayload(
    PantryItemModel item, {
    String? updatedAtIso,
  }) {
    return <String, dynamic>{
      'id': item.id,
      'household_id': item.householdId,
      'ingredient_id': item.ingredientId,
      'custom_name': item.customName,
      'quantity': item.quantity,
      'unit': item.unit,
      'storage_location': item.storageLocation,
      'updated_at': updatedAtIso ?? DateTime.now().toUtc().toIso8601String(),
      'expiry_date': item.expiryDate?.toIso8601String().split('T').first,
    };
  }
}
