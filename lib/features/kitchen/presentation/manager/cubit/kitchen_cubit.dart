import 'dart:async';

import 'package:bloc/bloc.dart';
import 'package:tadbirrah/core/functions/normalize_arabic.dart';
import 'package:tadbirrah/core/functions/pantry_unit_converter.dart';
import 'package:tadbirrah/core/shared/household/data/models/ingredient_model.dart';
import 'package:tadbirrah/core/shared/household/data/repos/household_repo.dart';
import 'package:tadbirrah/core/shared/household/utils/household_preferences_helper.dart';
import 'package:tadbirrah/features/kitchen/data/models/pantry_item_model.dart';
import 'package:tadbirrah/features/kitchen/data/repos/kitchen_repo.dart';

part 'kitchen_state.dart';

class KitchenCubit extends Cubit<KitchenState> {
  final KitchenRepo kitchenRepo;
  final HouseholdRepo householdRepo;
  Timer? _searchDebounce;
  late final StreamSubscription<void> _pantrySub;
  bool _isLocalMutation = false;

  KitchenCubit({
    required this.kitchenRepo,
    required this.householdRepo,
  }) : super(const KitchenState()) {
    _pantrySub = kitchenRepo.onPantryChanged.listen((_) {
      if (!_isLocalMutation && !isClosed) {
        _refreshPantrySilently();
      }
    });
  }

  Future<void> _refreshPantrySilently() async {
    // Read straight from Drift (0ms) — KitchenRepo already updated it before notifying.
    final pantryItems = await kitchenRepo.getCachedPantryItems();
    if (isClosed) return;
    final validCategory = state.selectedCategory == 'الكل' ||
        pantryItems.any((e) => e.category == state.selectedCategory);
    emit(state.copyWith(
      status: KitchenStatus.success,
      pantryItems: pantryItems,
      selectedCategory: validCategory ? state.selectedCategory : 'الكل',
    ));
  }

  Future<void> loadKitchenData() async {
    emit(state.copyWith(status: KitchenStatus.loading));

    final pantryFuture = kitchenRepo.getPantryItems();
    final catalogFuture = householdRepo.getAllIngredients();

    final pantryResult = await pantryFuture;
    final catalogResult = await catalogFuture;
    if (isClosed) return;
    final catalog = catalogResult.getOrElse(() => state.catalogIngredients);

    pantryResult.fold(
      (error) => emit(
        state.copyWith(
          status: KitchenStatus.failure,
          catalogIngredients: catalog,
          errorMessage: error.errorMessage,
        ),
      ),
      (pantryItems) {
        emit(
          state.copyWith(
            status: KitchenStatus.success,
            pantryItems: pantryItems,
            catalogIngredients: catalog,
          ),
        );
      },
    );
  }

  void updateSearch(String query) {
    _searchDebounce?.cancel();
    _searchDebounce = Timer(const Duration(milliseconds: 300), () {
      if (!isClosed) {
        emit(state.copyWith(searchQuery: query));
      }
    });
  }

  @override
  Future<void> close() {
    _searchDebounce?.cancel();
    _pantrySub.cancel();
    return super.close();
  }

  void selectCategory(String category) {
    emit(state.copyWith(selectedCategory: category));
  }

  /// Smart Add / Merge: updates existing row if ingredient is already in pantry
  Future<bool> addOrMergeIngredient({
    required IngredientModel ingredient,
    required double quantity,
    required String unit,
    required String storageLocation,
    DateTime? expiryDate,
  }) async {
    emit(state.copyWith(isSubmitting: true));

    final existing = state.findExistingByIngredientId(ingredient.id);

    _isLocalMutation = true;
    try {
      if (existing != null) {
        final merged = _mergeQuantities(
          oldQty: existing.quantity,
          oldUnit: existing.unit,
          addQty: quantity,
          addUnit: unit,
        );

        final result = await kitchenRepo.updatePantryItem(
          id: existing.id,
          quantity: merged.quantity,
          unit: merged.unit,
          storageLocation: storageLocation,
          expiryDate: expiryDate,
        );
        if (isClosed) return false;

        return result.fold<bool>(
          (error) {
            emit(state.copyWith(
              isSubmitting: false,
              errorMessage: error.errorMessage,
            ));
            return false;
          },
          (updatedItem) {
            final updatedList = state.pantryItems
                .map((item) => item.id == updatedItem.id ? updatedItem : item)
                .toList();
            emit(state.copyWith(
              isSubmitting: false,
              pantryItems: updatedList,
            ));
            return true;
          },
        );
      } else {
        final result = await kitchenRepo.addPantryItem(
          ingredientId: ingredient.id,
          quantity: quantity,
          unit: unit,
          storageLocation: storageLocation,
          expiryDate: expiryDate,
        );
        if (isClosed) return false;

        return result.fold<bool>(
          (error) {
            emit(state.copyWith(
              isSubmitting: false,
              errorMessage: error.errorMessage,
            ));
            return false;
          },
          (newItem) {
            emit(state.copyWith(
              isSubmitting: false,
              pantryItems: [newItem, ...state.pantryItems],
            ));
            return true;
          },
        );
      }
    } finally {
      _isLocalMutation = false;
    }
  }

  Future<void> incrementQuantity(PantryItemModel item) async {
    final step = pantryStepForUnit(item.unit, category: item.category);
    await _changeQuantity(item, item.quantity + step);
  }

  Future<void> decrementQuantity(PantryItemModel item) async {
    final step = pantryStepForUnit(item.unit, category: item.category);
    final newQty = item.quantity - step;
    if (newQty <= 0) {
      await deleteItem(item.id);
    } else {
      await _changeQuantity(item, newQty);
    }
  }

  Future<void> _changeQuantity(PantryItemModel item, double newQty) async {
    _isLocalMutation = true;
    try {
      final result = await kitchenRepo.updatePantryItem(
        id: item.id,
        quantity: newQty,
      );
      if (isClosed) return;

      result.fold(
        (error) => emit(state.copyWith(errorMessage: error.errorMessage)),
        (updatedItem) {
          final updatedList = state.pantryItems
              .map((e) => e.id == updatedItem.id ? updatedItem : e)
              .toList();
          emit(state.copyWith(pantryItems: updatedList));
        },
      );
    } finally {
      _isLocalMutation = false;
    }
  }

  Future<void> deleteItem(String id) async {
    _isLocalMutation = true;
    try {
      final result = await kitchenRepo.deletePantryItem(id);
      if (isClosed) return;

      result.fold(
        (error) => emit(state.copyWith(errorMessage: error.errorMessage)),
        (_) {
          final updatedList =
              state.pantryItems.where((item) => item.id != id).toList();
          final validCategory = state.selectedCategory == 'الكل' ||
              updatedList.any((e) => e.category == state.selectedCategory);
          emit(state.copyWith(
            pantryItems: updatedList,
            selectedCategory: validCategory ? state.selectedCategory : 'الكل',
          ));
        },
      );
    } finally {
      _isLocalMutation = false;
    }
  }

  /// Adds a curated batch of starter pantry staples in a single Drift + remote
  /// batch using smart Egyptian default units and storage locations.
  Future<int> addStarterStaples(List<IngredientModel> ingredients) async {
    if (ingredients.isEmpty) return 0;
    emit(state.copyWith(isSubmitting: true));

    final inputs = ingredients.map((ing) {
      final defaults = recommendedPantryDefaults(
        defaultUnit: ing.defaultUnit,
        category: ing.category,
        nameAr: ing.nameAr,
      );
      return PantryBatchItemInput(
        ingredientId: ing.id,
        quantity: defaults.quantity,
        unit: defaults.unit,
        storageLocation:
            HouseholdPreferencesHelper.defaultStorageLocationForCategory(
          ing.category,
        ),
      );
    }).toList();

    _isLocalMutation = true;
    try {
      final result = await kitchenRepo.addPantryItemsBatch(inputs);
      if (isClosed) return 0;

      return await result.fold<Future<int>>(
        (error) async {
          emit(state.copyWith(
            isSubmitting: false,
            errorMessage: error.errorMessage,
          ));
          return 0;
        },
        (addedIds) async {
          final updatedPantry = await kitchenRepo.getCachedPantryItems();
          if (isClosed) return addedIds.length;
          emit(state.copyWith(
            status: KitchenStatus.success,
            isSubmitting: false,
            pantryItems: updatedPantry,
          ));
          return addedIds.length;
        },
      );
    } finally {
      _isLocalMutation = false;
    }
  }

  /// Restores a recently deleted pantry item (used for Undo SnackBar)
  Future<void> restoreDeletedItem(PantryItemModel item) async {
    final ingredientId = item.ingredientId;
    if (ingredientId == null) return;

    _isLocalMutation = true;
    try {
      final result = await kitchenRepo.addPantryItem(
        ingredientId: ingredientId,
        quantity: item.quantity,
        unit: item.unit,
        storageLocation: item.storageLocation,
        expiryDate: item.expiryDate,
      );
      if (isClosed) return;

      result.fold(
        (error) => emit(state.copyWith(errorMessage: error.errorMessage)),
        (restoredItem) {
          emit(
            state.copyWith(pantryItems: [restoredItem, ...state.pantryItems]),
          );
        },
      );
    } finally {
      _isLocalMutation = false;
    }
  }

  ({double quantity, String unit}) _mergeQuantities({
    required double oldQty,
    required String oldUnit,
    required double addQty,
    required String addUnit,
  }) {
    if ((oldUnit == 'جم' || oldUnit == 'جرام') &&
        (addUnit == 'كيلو' || addUnit == 'كجم')) {
      return (
        quantity:
            convertPantryQuantity(oldQty, fromUnit: oldUnit, toUnit: addUnit) +
                addQty,
        unit: addUnit,
      );
    }
    if ((oldUnit == 'مل' || oldUnit == 'مللي') && addUnit == 'لتر') {
      return (
        quantity:
            convertPantryQuantity(oldQty, fromUnit: oldUnit, toUnit: addUnit) +
                addQty,
        unit: addUnit,
      );
    }
    final convertedAdd = convertPantryQuantity(
      addQty,
      fromUnit: addUnit,
      toUnit: oldUnit,
    );
    return (quantity: oldQty + convertedAdd, unit: oldUnit);
  }
}
