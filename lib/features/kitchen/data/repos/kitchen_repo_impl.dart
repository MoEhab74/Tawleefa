import 'dart:async';
import 'dart:convert';

import 'package:dartz/dartz.dart';
import 'package:drift/drift.dart' show Value;
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:tadbirrah/core/database/app_database.dart';
import 'package:tadbirrah/core/errors/errors/error_model.dart';
import 'package:tadbirrah/core/functions/pantry_unit_converter.dart';
import 'package:tadbirrah/core/services/connectivity_service.dart';
import 'package:tadbirrah/core/services/sync_service.dart';
import 'package:tadbirrah/core/shared/household/data/models/ingredient_model.dart';
import 'package:tadbirrah/features/home/data/models/recipe_model.dart';
import 'package:tadbirrah/features/kitchen/data/models/pantry_item_model.dart';
import 'package:tadbirrah/features/kitchen/data/repos/kitchen_repo.dart';
import 'package:uuid/uuid.dart';

class KitchenRepoImpl implements KitchenRepo {
  final SupabaseClient supabaseClient;
  final AppDatabase appDatabase;
  final ConnectivityService connectivityService;
  final SyncService syncService;
  final _pantryChangesController = StreamController<void>.broadcast();
  final _uuid = const Uuid();

  static const _memoryCacheTtl = Duration(seconds: 5);
  String? _cachedPantryUserId;
  List<PantryItemModel>? _cachedPantry;
  DateTime? _cachedPantryAt;
  Future<Either<ErrorModel, List<PantryItemModel>>>? _inFlightGetPantry;

  void _invalidatePantryMemoryCache() {
    _cachedPantry = null;
    _cachedPantryAt = null;
  }

  KitchenRepoImpl({
    required this.supabaseClient,
    required this.appDatabase,
    required this.connectivityService,
    required this.syncService,
  });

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
    final cached = await appDatabase.getAllCachedPantryItems();
    final models = cached.map(_toModel).toList();
    final userId = _userId;
    if (userId != null) {
      _cachedPantryUserId = userId;
      _cachedPantry = models;
      _cachedPantryAt = DateTime.now();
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

    // Deduplicate concurrent fetches from multiple tabs launching together.
    if (_inFlightGetPantry != null && _cachedPantryUserId == userId) {
      return _inFlightGetPantry!;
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
    // 1) If offline, read immediately from Drift (0ms, no Supabase warnings!)
    if (!await connectivityService.isConnected) {
      final cached = await appDatabase.getAllCachedPantryItems();
      final models = cached.map(_toModel).toList();
      _cachedPantryUserId = userId;
      _cachedPantry = models;
      _cachedPantryAt = DateTime.now();
      return Right(models);
    }

    // 2) Push any pending offline edits to Supabase BEFORE pulling fresh data
    if (await appDatabase.hasPendingSyncForTable('pantry_items')) {
      await syncService.syncPendingChanges();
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

      final companions = items.map(_toCompanion).toList();
      await appDatabase.replacePantryItems(companions);

      _cachedPantry = items;
      _cachedPantryAt = DateTime.now();
      return Right(items);
    } on PostgrestException catch (e) {
      return Left(ErrorModel(errorMessage: e.message));
    } catch (_) {
      final cached = await appDatabase.getAllCachedPantryItems();
      if (cached.isNotEmpty) {
        final models = cached.map(_toModel).toList();
        _cachedPantryUserId = userId;
        _cachedPantry = models;
        _cachedPantryAt = DateTime.now();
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

    // Ensure tiny quantities (e.g. 0.03 kg garlic) don't appear as 0.0
    final safeQuantity = quantity < 0.1 ? 0.1 : quantity;

    // Smart merge: if this ingredient is already in the pantry, increase its quantity
    // instead of creating a duplicate row.
    final cachedPantry = await appDatabase.getAllCachedPantryItems();
    final existingIndex =
        cachedPantry.indexWhere((e) => e.ingredientId == ingredientId);
    if (existingIndex != -1) {
      final existing = cachedPantry[existingIndex];
      return updatePantryItem(
        id: existing.id,
        quantity: existing.quantity + safeQuantity,
      );
    }

    // 1) Generate UUID locally so local & remote rows share the exact same ID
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

    // 2) Save locally in Drift immediately (0ms UI response)
    _invalidatePantryMemoryCache();
    await appDatabase.addOrUpdatePantryItem(_toCompanion(localItem));

    // 3) Prepare payload for Supabase to match the local row (same ID, same data)
    final payload = <String, dynamic>{
      'id': newId,
      'household_id': userId,
      'ingredient_id': ingredientId,
      'quantity': safeQuantity,
      'unit': unit,
      'storage_location': storageLocation,
      if (expiryDate != null)
        'expiry_date': expiryDate.toIso8601String().split('T').first,
    };

    // 3) If offline -> enqueue in SyncQueue and return immediately!
    if (!await connectivityService.isConnected) {
      await appDatabase.enqueueSync(
        tableName: 'pantry_items',
        operation: 'upsert',
        recordId: newId,
        payload: jsonEncode(payload),
      );
      _pantryChangesController.add(null);
      return Right(localItem);
    }

    // 4) If online -> send to Supabase (enqueue if request fails)
    try {
      final response = await supabaseClient
          .from('pantry_items')
          .upsert(payload)
          .select('*, ingredients(*)')
          .single();

      final serverItem = PantryItemModel.fromJson(response);
      await appDatabase.addOrUpdatePantryItem(_toCompanion(serverItem));
      _pantryChangesController.add(null);
      return Right(serverItem);
    } catch (_) {
      await appDatabase.enqueueSync(
        tableName: 'pantry_items',
        operation: 'upsert',
        recordId: newId,
        payload: jsonEncode(payload),
      );
      _pantryChangesController.add(null);
      return Right(localItem);
    }
  }

  @override
  Future<Either<ErrorModel, Set<String>>> addPantryItemsBatch(
    List<PantryBatchItemInput> items,
  ) async {
    final userId = _userId;
    if (userId == null) {
      return const Left(ErrorModel(errorMessage: 'يرجى تسجيل الدخول أولاً.'));
    }
    if (items.isEmpty) {
      return const Right({});
    }

    _invalidatePantryMemoryCache();

    // 1) Read existing pantry & ingredients once from Drift (0ms).
    final cachedPantry = await appDatabase.getAllCachedPantryItems();
    final existingByIngredient = <String, PantryItemModel>{
      for (final row in cachedPantry)
        if (row.ingredientId.isNotEmpty) row.ingredientId: _toModel(row),
    };

    final allIngredients = await appDatabase.getAllCachedIngredients();
    final ingredientsById = {for (final ing in allIngredients) ing.id: ing};

    final nowIso = DateTime.now().toUtc().toIso8601String();
    final mutatedById = <String, PantryItemModel>{};
    final movedIngredientIds = <String>{};

    for (final input in items) {
      final safeQuantity = input.quantity < 0.1 ? 0.1 : input.quantity;
      final existing = existingByIngredient[input.ingredientId];

      final PantryItemModel target;
      if (existing != null) {
        target = existing.copyWith(
          quantity: existing.quantity + safeQuantity,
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
      }

      existingByIngredient[input.ingredientId] = target;
      mutatedById[target.id] = target;
      movedIngredientIds.add(input.ingredientId);
    }

    // 2) Persist all rows locally in Drift in parallel (~5ms).
    await Future.wait(
      mutatedById.values.map(
        (item) => appDatabase.addOrUpdatePantryItem(_toCompanion(item)),
      ),
    );

    // Build uniform-key payloads required by PostgREST bulk upsert.
    final payloads = mutatedById.values
        .map(
          (item) => <String, dynamic>{
            'id': item.id,
            'household_id': item.householdId,
            'ingredient_id': item.ingredientId,
            'custom_name': item.customName,
            'quantity': item.quantity,
            'unit': item.unit,
            'storage_location': item.storageLocation,
            'updated_at': nowIso,
            'expiry_date': item.expiryDate?.toIso8601String().split('T').first,
          },
        )
        .toList();

    Future<void> enqueueAll() async {
      await Future.wait(
        payloads.map(
          (payload) => appDatabase.enqueueSync(
            tableName: 'pantry_items',
            operation: 'upsert',
            recordId: payload['id'] as String,
            payload: jsonEncode(payload),
          ),
        ),
      );
    }

    // 3) Single batch upsert to Supabase (or queue offline on failure).
    if (!await connectivityService.isConnected) {
      await enqueueAll();
    } else {
      try {
        await supabaseClient.from('pantry_items').upsert(payloads);
      } catch (_) {
        await enqueueAll();
      }
    }

    // 4) Notify listening tabs ONCE.
    _pantryChangesController.add(null);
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
    // 1) Update locally in Drift immediately
    final existingRow = await appDatabase.getCachedPantryItemById(id);
    if (existingRow == null) {
      return const Left(
        ErrorModel(errorMessage: 'تعذر العثور على المكون للتحديث.'),
      );
    }

    final localItem = _toModel(existingRow).copyWith(
      quantity: quantity,
      unit: unit,
      storageLocation: storageLocation,
      expiryDate: expiryDate,
    );

    _invalidatePantryMemoryCache();
    await appDatabase.addOrUpdatePantryItem(_toCompanion(localItem));

    final payload = <String, dynamic>{
      'id': localItem.id,
      'household_id': localItem.householdId,
      if (localItem.ingredientId != null)
        'ingredient_id': localItem.ingredientId,
      if (localItem.customName != null) 'custom_name': localItem.customName,
      'quantity': localItem.quantity,
      'unit': localItem.unit,
      'storage_location': localItem.storageLocation,
      'updated_at': DateTime.now().toUtc().toIso8601String(),
      if (localItem.expiryDate != null)
        'expiry_date': localItem.expiryDate!.toIso8601String().split('T').first,
    };

    // 2) If offline -> enqueue in SyncQueue and return immediately!
    if (!await connectivityService.isConnected) {
      await appDatabase.enqueueSync(
        tableName: 'pantry_items',
        operation: 'upsert',
        recordId: id,
        payload: jsonEncode(payload),
      );
      _pantryChangesController.add(null);
      return Right(localItem);
    }

    // 3) If online -> send to Supabase (enqueue if request fails)
    try {
      final response = await supabaseClient
          .from('pantry_items')
          .upsert(payload)
          .select('*, ingredients(*)')
          .single();

      final serverItem = PantryItemModel.fromJson(response);
      await appDatabase.addOrUpdatePantryItem(_toCompanion(serverItem));
      _pantryChangesController.add(null);
      return Right(serverItem);
    } catch (_) {
      await appDatabase.enqueueSync(
        tableName: 'pantry_items',
        operation: 'upsert',
        recordId: id,
        payload: jsonEncode(payload),
      );
      _pantryChangesController.add(null);
      return Right(localItem);
    }
  }

  @override
  Future<Either<ErrorModel, void>> deletePantryItem(String id) async {
    // 1) Delete locally in Drift immediately
    _invalidatePantryMemoryCache();
    await appDatabase.deletePantryItem(id);

    // 2) If offline -> enqueue in SyncQueue and return immediately!
    if (!await connectivityService.isConnected) {
      await appDatabase.enqueueSync(
        tableName: 'pantry_items',
        operation: 'delete',
        recordId: id,
      );
      _pantryChangesController.add(null);
      return const Right(null);
    }

    // 3) If online -> delete from Supabase (enqueue if request fails)
    try {
      await supabaseClient.from('pantry_items').delete().eq('id', id);
      _pantryChangesController.add(null);
      return const Right(null);
    } catch (_) {
      await appDatabase.enqueueSync(
        tableName: 'pantry_items',
        operation: 'delete',
        recordId: id,
      );
      _pantryChangesController.add(null);
      return const Right(null);
    }
  }

  @override
  Future<Either<ErrorModel, int>> deductRecipeIngredients({
    required RecipeModel recipe,
    required int servings,
  }) async {
    // 1) Read from local Drift cache immediately (0ms) instead of a network round-trip.
    var pantryItems = await getCachedPantryItems();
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

    if (plan.isEmpty) {
      return const Right(0);
    }

    final itemsById = {for (final item in pantryItems) item.id: item};
    final nowIso = DateTime.now().toUtc().toIso8601String();
    final deleteIds = <String>[];
    final updatePayloads = <Map<String, dynamic>>[];
    final localOps = <Future<void>>[];

    for (final entry in plan) {
      if (entry.shouldDelete) {
        deleteIds.add(entry.pantryItemId);
        localOps.add(appDatabase.deletePantryItem(entry.pantryItemId));
      } else {
        final existing = itemsById[entry.pantryItemId];
        if (existing == null) continue;
        final updatedItem = existing.copyWith(quantity: entry.newQuantity!);
        localOps.add(appDatabase.addOrUpdatePantryItem(_toCompanion(updatedItem)));
        updatePayloads.add(<String, dynamic>{
          'id': updatedItem.id,
          'household_id': updatedItem.householdId,
          'ingredient_id': updatedItem.ingredientId,
          'custom_name': updatedItem.customName,
          'quantity': updatedItem.quantity,
          'unit': updatedItem.unit,
          'storage_location': updatedItem.storageLocation,
          'updated_at': nowIso,
          'expiry_date':
              updatedItem.expiryDate?.toIso8601String().split('T').first,
        });
      }
    }

    // 2) Apply all Drift cache mutations in parallel (~5ms).
    _invalidatePantryMemoryCache();
    await Future.wait(localOps);

    Future<void> enqueueAllOffline() async {
      final queueOps = <Future<void>>[
        for (final id in deleteIds)
          appDatabase.enqueueSync(
            tableName: 'pantry_items',
            operation: 'delete',
            recordId: id,
          ),
        for (final payload in updatePayloads)
          appDatabase.enqueueSync(
            tableName: 'pantry_items',
            operation: 'upsert',
            recordId: payload['id'] as String,
            payload: jsonEncode(payload),
          ),
      ];
      await Future.wait(queueOps);
    }

    // 3) Persist to Supabase in a single parallel batch (at most 1 delete + 1 upsert).
    if (!await connectivityService.isConnected) {
      await enqueueAllOffline();
    } else {
      try {
        final remoteOps = <Future<void>>[
          if (deleteIds.isNotEmpty)
            supabaseClient
                .from('pantry_items')
                .delete()
                .inFilter('id', deleteIds),
          if (updatePayloads.isNotEmpty)
            supabaseClient.from('pantry_items').upsert(updatePayloads),
        ];
        await Future.wait(remoteOps);
      } catch (_) {
        await enqueueAllOffline();
      }
    }

    // 4) Notify all listening tabs exactly ONCE instead of N times.
    _pantryChangesController.add(null);
    return Right(plan.length);
  }

  CachedPantryItemsCompanion _toCompanion(PantryItemModel item) {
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

  PantryItemModel _toModel(CachedPantryItem row) {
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
}
