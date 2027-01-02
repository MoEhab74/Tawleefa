import 'dart:async';

import 'package:dartz/dartz.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:tadbirrah/core/database/app_database.dart';
import 'package:tadbirrah/core/errors/errors/error_model.dart';
import 'package:tadbirrah/core/functions/pantry_unit_converter.dart';
import 'package:tadbirrah/core/services/connectivity_service.dart';
import 'package:tadbirrah/core/services/sync_service.dart';
import 'package:tadbirrah/core/shared/household/data/models/ingredient_model.dart';
import 'package:tadbirrah/features/home/data/models/recipe_model.dart';
import 'package:tadbirrah/features/kitchen/data/helpers/pantry_item_mapper.dart';
import 'package:tadbirrah/features/kitchen/data/helpers/pantry_remote_sync_helper.dart';
import 'package:tadbirrah/features/kitchen/data/models/pantry_item_model.dart';
import 'package:tadbirrah/features/kitchen/data/repos/kitchen_repo.dart';
import 'package:uuid/uuid.dart';

class KitchenRepoImpl implements KitchenRepo {
  final SupabaseClient supabaseClient;
  final AppDatabase appDatabase;
  final ConnectivityService connectivityService;
  final SyncService syncService;
  final PantryRemoteSyncHelper _remoteSync;
  final _pantryChangesController = StreamController<void>.broadcast();
  final _uuid = const Uuid();

  static const _memoryCacheTtl = Duration(seconds: 5);
  String? _cachedPantryUserId;
  List<PantryItemModel>? _cachedPantry;
  DateTime? _cachedPantryAt;
  Future<Either<ErrorModel, List<PantryItemModel>>>? _inFlightGetPantry;

  KitchenRepoImpl({
    required this.supabaseClient,
    required this.appDatabase,
    required this.connectivityService,
    required this.syncService,
  }) : _remoteSync = PantryRemoteSyncHelper(
          supabaseClient: supabaseClient,
          appDatabase: appDatabase,
          connectivityService: connectivityService,
        );

  @override
  void clearMemoryCache() {
    _cachedPantryUserId = null;
    _cachedPantry = null;
    _cachedPantryAt = null;
    _inFlightGetPantry = null;
  }

  void _invalidatePantryMemoryCache() {
    _cachedPantry = null;
    _cachedPantryAt = null;
  }

  void _setMemoryCache(String userId, List<PantryItemModel> items) {
    _cachedPantryUserId = userId;
    _cachedPantry = items;
    _cachedPantryAt = DateTime.now();
  }

  @override
  Stream<void> get onPantryChanged => _pantryChangesController.stream;

  String? get _userId => supabaseClient.auth.currentUser?.id;

  @override
  List<PantryItemModel>? get cachedPantryItemsSync {
    final userId = _userId;
    if (userId == null || _cachedPantryUserId != userId) return null;
    return _cachedPantry;
  }

  @override
  Future<List<PantryItemModel>> getCachedPantryItems() async {
    final userId = _userId;
    if (userId != null &&
        _cachedPantryUserId == userId &&
        _cachedPantry != null) {
      return List<PantryItemModel>.of(_cachedPantry!);
    }

    final cached = await appDatabase.getAllCachedPantryItems();
    final models = cached.map(PantryItemMapper.toModel).toList();
    if (userId != null) {
      _setMemoryCache(userId, models);
    }
    return models;
  }

  @override
  Future<Either<ErrorModel, List<PantryItemModel>>> getPantryItems() async {
    final userId = _userId;
    if (userId == null) {
      return const Left(ErrorModel(errorMessage: 'يرجى تسجيل الدخول أولاً.'));
    }

    if (_cachedPantryUserId == userId &&
        _cachedPantry != null &&
        _cachedPantryAt != null &&
        DateTime.now().difference(_cachedPantryAt!) < _memoryCacheTtl) {
      return Right(_cachedPantry!);
    }

    if (_inFlightGetPantry != null && _cachedPantryUserId == userId) {
      return _inFlightGetPantry!;
    }

    if (_cachedPantryUserId != userId) {
      _cachedPantry = null;
      _cachedPantryAt = null;
    }
    _cachedPantryUserId = userId;
    final future = _fetchPantryItems(userId);
    _inFlightGetPantry = future;
    try {
      return await future;
    } finally {
      if (identical(_inFlightGetPantry, future)) {
        _inFlightGetPantry = null;
      }
    }
  }

  Future<Either<ErrorModel, List<PantryItemModel>>> _fetchPantryItems(
    String userId,
  ) async {
    if (!await connectivityService.isConnected) {
      final cached = await appDatabase.getAllCachedPantryItems();
      final models = cached.map(PantryItemMapper.toModel).toList();
      _setMemoryCache(userId, models);
      return Right(models);
    }

    await _remoteSync.waitForPending();

    if (await appDatabase.hasPendingSyncForTable('pantry_items')) {
      await syncService.syncPendingChanges();
      if (await appDatabase.hasPendingSyncForTable('pantry_items')) {
        final cached = await appDatabase.getAllCachedPantryItems();
        final models = cached.map(PantryItemMapper.toModel).toList();
        _setMemoryCache(userId, models);
        return Right(models);
      }
    }

    try {
      final response = await supabaseClient
          .from('pantry_items')
          .select('*, ingredients(*)')
          .eq('household_id', userId)
          .order('storage_location', ascending: true);

      final items = (response as List<dynamic>)
          .map((e) => PantryItemModel.fromJson(e as Map<String, dynamic>))
          .toList();

      await appDatabase.replacePantryItems(
        items.map(PantryItemMapper.toCompanion).toList(),
      );
      _setMemoryCache(userId, items);
      return Right(items);
    } on PostgrestException catch (e) {
      return Left(ErrorModel(errorMessage: e.message));
    } catch (_) {
      final cached = await appDatabase.getAllCachedPantryItems();
      if (cached.isNotEmpty) {
        final models = cached.map(PantryItemMapper.toModel).toList();
        _setMemoryCache(userId, models);
        return Right(models);
      }
      return const Left(
        ErrorModel(errorMessage: 'تعذر تحميل مكونات المطبخ، حاول مرة أخرى.'),
      );
    }
  }

  @override
  Future<Either<ErrorModel, PantryItemModel>> addPantryItem({
    required String ingredientId,
    required double quantity,
    required String unit,
    required String storageLocation,
    DateTime? expiryDate,
  }) async {
    final userId = _userId;
    if (userId == null) {
      return const Left(ErrorModel(errorMessage: 'يرجى تسجيل الدخول أولاً.'));
    }

    final safeQuantity = quantity < 0.1 ? 0.1 : quantity;

    // Smart merge: only merge into a non-expired batch of the same ingredient.
    final cachedPantry = cachedPantryItemsSync ?? await getCachedPantryItems();
    final existingIndex = cachedPantry.indexWhere(
      (e) => e.ingredientId == ingredientId && !e.isExpired,
    );
    // If an existing non-expired batch is found,
    // merge the quantities and update the expiry date if provided. Otherwise, create a new pantry item.
    if (existingIndex != -1) {
      final existing = cachedPantry[existingIndex];
      final addedInExistingUnit = convertPantryQuantity(
        safeQuantity,
        fromUnit: unit,
        toUnit: existing.unit,
      );
      return updatePantryItem(
        id: existing.id,
        quantity: existing.quantity + addedInExistingUnit,
        expiryDate: expiryDate ?? existing.expiryDate,
      );
    }

    final newId = _uuid.v4();
    final cachedIng = await appDatabase.getCachedIngredientById(ingredientId);
    final localItem = PantryItemModel(
      id: newId,
      householdId: userId,
      ingredientId: ingredientId,
      quantity: safeQuantity,
      unit: unit,
      storageLocation: storageLocation,
      expiryDate: expiryDate,
      ingredient: cachedIng != null
          ? IngredientModel(
              id: cachedIng.id,
              nameAr: cachedIng.nameAr,
              category: cachedIng.category,
              defaultUnit: cachedIng.defaultUnit,
              avgPricePerUnit: cachedIng.avgPricePerUnit,
            )
          : null,
    );
    // Insert the new pantry item into the local database and update the memory cache.
    await appDatabase
        .addOrUpdatePantryItem(PantryItemMapper.toCompanion(localItem));
        // ...cachedPantry this is to ensure the new item is added to the beginning of the list, maintaining order.
    _setMemoryCache(userId, [localItem, ...cachedPantry]);
    _pantryChangesController.add(null);

    _remoteSync.enqueueUpsert(newId, PantryItemMapper.toRemotePayload(localItem));
    return Right(localItem);
  }

  @override
  Future<Either<ErrorModel, Set<String>>> addPantryItemsBatch(
    List<PantryBatchItemInput> items,
  ) async {
    final userId = _userId;
    if (userId == null) {
      return const Left(ErrorModel(errorMessage: 'يرجى تسجيل الدخول أولاً.'));
    }
    if (items.isEmpty) return const Right({});

    final cachedPantry = cachedPantryItemsSync ?? await getCachedPantryItems();
    final existingByIngredient = <String, PantryItemModel>{
      for (final item in cachedPantry)
        if (item.ingredientId != null &&
            item.ingredientId!.isNotEmpty &&
            !item.isExpired)
          item.ingredientId!: item,
    };

    final allIngredients = await appDatabase.getAllCachedIngredients();
    final ingredientsById = {for (final ing in allIngredients) ing.id: ing};

    final nowIso = DateTime.now().toUtc().toIso8601String();
    final mutatedById = <String, PantryItemModel>{};
    final newlyAdded = <PantryItemModel>[];
    final movedIngredientIds = <String>{};

    for (final input in items) {
      final safeQuantity = input.quantity < 0.1 ? 0.1 : input.quantity;
      final existing = existingByIngredient[input.ingredientId];

      final PantryItemModel target;
      if (existing != null) {
        final addedInExistingUnit = convertPantryQuantity(
          safeQuantity,
          fromUnit: input.unit,
          toUnit: existing.unit,
        );
        target = existing.copyWith(
          quantity: existing.quantity + addedInExistingUnit,
          expiryDate: input.expiryDate ?? existing.expiryDate,
        );
      } else {
        final newId = _uuid.v4();
        final cachedIng = ingredientsById[input.ingredientId];
        target = PantryItemModel(
          id: newId,
          householdId: userId,
          ingredientId: input.ingredientId,
          quantity: safeQuantity,
          unit: input.unit,
          storageLocation: input.storageLocation,
          expiryDate: input.expiryDate,
          ingredient: cachedIng != null
              ? IngredientModel(
                  id: cachedIng.id,
                  nameAr: cachedIng.nameAr,
                  category: cachedIng.category,
                  defaultUnit: cachedIng.defaultUnit,
                  avgPricePerUnit: cachedIng.avgPricePerUnit,
                )
              : null,
        );
        newlyAdded.add(target);
      }

      existingByIngredient[input.ingredientId] = target;
      mutatedById[target.id] = target;
      movedIngredientIds.add(input.ingredientId);
    }

    await appDatabase.applyPantryDeductions(
      deleteIds: const [],
      updatedItems:
          mutatedById.values.map(PantryItemMapper.toCompanion).toList(),
    );

    _setMemoryCache(userId, [
      ...newlyAdded.reversed,
      for (final item in cachedPantry) mutatedById[item.id] ?? item,
    ]);
    _pantryChangesController.add(null);

    final payloads = mutatedById.values
        .map((item) =>
            PantryItemMapper.toRemotePayload(item, updatedAtIso: nowIso))
        .toList();
    _remoteSync.enqueueBatchUpsert(payloads);

    return Right(movedIngredientIds);
  }

  @override
  Future<Either<ErrorModel, PantryItemModel>> updatePantryItem({
    required String id,
    required double quantity,
    String? unit,
    String? storageLocation,
    DateTime? expiryDate,
  }) async {
    final cachedList = cachedPantryItemsSync;
    PantryItemModel? existingModel =
        cachedList?.where((item) => item.id == id).firstOrNull;
    if (existingModel == null) {
      final existingRow = await appDatabase.getCachedPantryItemById(id);
      if (existingRow == null) {
        return const Left(
          ErrorModel(errorMessage: 'تعذر العثور على المكون للتحديث.'),
        );
      }
      existingModel = PantryItemMapper.toModel(existingRow);
    }

    final localItem = existingModel.copyWith(
      quantity: quantity,
      unit: unit,
      storageLocation: storageLocation,
      expiryDate: expiryDate,
    );

    await appDatabase
        .addOrUpdatePantryItem(PantryItemMapper.toCompanion(localItem));
    final userId = _userId;
    if (userId != null && cachedList != null) {
      _setMemoryCache(userId, [
        for (final item in cachedList) item.id == id ? localItem : item,
      ]);
    } else {
      _invalidatePantryMemoryCache();
    }
    _pantryChangesController.add(null);

    _remoteSync.enqueueUpsert(id, PantryItemMapper.toRemotePayload(localItem));
    return Right(localItem);
  }

  @override
  Future<Either<ErrorModel, void>> deletePantryItem(String id) async {
    await appDatabase.deletePantryItem(id);
    final userId = _userId;
    final cachedList = cachedPantryItemsSync;
    if (userId != null && cachedList != null) {
      _setMemoryCache(
        userId,
        cachedList.where((item) => item.id != id).toList(),
      );
    } else {
      _invalidatePantryMemoryCache();
    }
    _pantryChangesController.add(null);

    _remoteSync.enqueueDelete(recordId: id, userId: userId);
    return const Right(null);
  }

  @override
  Future<Either<ErrorModel, int>> deductRecipeIngredients({
    required RecipeModel recipe,
    required int servings,
  }) async {
    var pantryItems = cachedPantryItemsSync ?? await getCachedPantryItems();
    if (pantryItems.isEmpty) {
      final pantryRes = await getPantryItems();
      final fetched = pantryRes.fold<List<PantryItemModel>?>(
        (_) => null,
        (items) => items,
      );
      if (fetched == null) {
        return pantryRes.fold(Left.new, (_) => const Right(0));
      }
      pantryItems = fetched;
    }

    final plan = computePantryDeductions(
      pantryItems: pantryItems,
      recipeIngredients: recipe.ingredients,
      baseServings: recipe.baseServings,
      servings: servings,
    );
    if (plan.isEmpty) return const Right(0);

    final itemsById = {for (final item in pantryItems) item.id: item};
    final nowIso = DateTime.now().toUtc().toIso8601String();
    final deleteIds = <String>[];
    final deleteIdSet = <String>{};
    final updatedById = <String, PantryItemModel>{};
    final updatedCompanions = <CachedPantryItemsCompanion>[];
    final updatePayloads = <Map<String, dynamic>>[];

    for (final entry in plan) {
      if (entry.shouldDelete) {
        deleteIds.add(entry.pantryItemId);
        deleteIdSet.add(entry.pantryItemId);
      } else {
        final existing = itemsById[entry.pantryItemId];
        if (existing == null) continue;
        final updatedItem = existing.copyWith(quantity: entry.newQuantity!);
        updatedById[updatedItem.id] = updatedItem;
        updatedCompanions.add(PantryItemMapper.toCompanion(updatedItem));
        updatePayloads.add(
          PantryItemMapper.toRemotePayload(updatedItem, updatedAtIso: nowIso),
        );
      }
    }

    await appDatabase.applyPantryDeductions(
      deleteIds: deleteIds,
      updatedItems: updatedCompanions,
    );

    final userId = _userId;
    if (userId != null) {
      _setMemoryCache(userId, [
        for (final item in pantryItems)
          if (!deleteIdSet.contains(item.id)) updatedById[item.id] ?? item,
      ]);
    } else {
      _invalidatePantryMemoryCache();
    }
    _pantryChangesController.add(null);

    _remoteSync.enqueueDeductions(
      userId: userId,
      deleteIds: deleteIds,
      updatePayloads: updatePayloads,
    );
    return Right(plan.length);
  }
}
