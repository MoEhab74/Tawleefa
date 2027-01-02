import 'package:dartz/dartz.dart';
import 'package:tadbirrah/core/errors/errors/error_model.dart';
import 'package:tadbirrah/features/home/data/models/recipe_model.dart';
import 'package:tadbirrah/features/kitchen/data/models/pantry_item_model.dart';

class PantryBatchItemInput {
  const PantryBatchItemInput({
    required this.ingredientId,
    required this.quantity,
    required this.unit,
    required this.storageLocation,
    this.expiryDate,
  });

  final String ingredientId;
  final double quantity;
  final String unit;
  final String storageLocation;
  final DateTime? expiryDate;
}

abstract class KitchenRepo {
  Stream<void> get onPantryChanged;

  Future<Either<ErrorModel, List<PantryItemModel>>> getPantryItems();

  /// Fast local-only read of the cached pantry items from Drift (0ms).
  Future<List<PantryItemModel>> getCachedPantryItems();

  /// Synchronous in-memory pantry snapshot (0ms) for zero-flicker hydration.
  List<PantryItemModel>? get cachedPantryItemsSync;

  Future<Either<ErrorModel, PantryItemModel>> addPantryItem({
    required String ingredientId,
    required double quantity,
    required String unit,
    required String storageLocation,
    DateTime? expiryDate,
  });

  /// Smart-merges and upserts multiple pantry items in a single Drift + Supabase batch.
  /// Returns the set of ingredient IDs that were successfully saved.
  Future<Either<ErrorModel, Set<String>>> addPantryItemsBatch(
    List<PantryBatchItemInput> items,
  );

  Future<Either<ErrorModel, PantryItemModel>> updatePantryItem({
    required String id,
    required double quantity,
    String? unit,
    String? storageLocation,
    DateTime? expiryDate,
  });

  Future<Either<ErrorModel, void>> deletePantryItem(String id);

  /// Deducts scaled ingredients of [recipe] from the user's pantry.
  /// Returns the number of pantry items updated or removed.
  Future<Either<ErrorModel, int>> deductRecipeIngredients({
    required RecipeModel recipe,
    required int servings,
  });

  /// Clears user-specific in-memory pantry cache on logout / account switch.
  void clearMemoryCache();
}
