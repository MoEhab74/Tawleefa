import 'dart:async';
import 'dart:convert';

import 'package:dartz/dartz.dart';
import 'package:drift/drift.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:tadbirrah/core/cache/cache_helper.dart';
import 'package:tadbirrah/core/database/app_database.dart';
import 'package:tadbirrah/core/errors/errors/error_model.dart';
import 'package:tadbirrah/core/services/connectivity_service.dart';
import 'package:tadbirrah/core/services/sync_service.dart';
import 'package:tadbirrah/core/shared/household/data/models/household_model.dart';
import 'package:tadbirrah/core/shared/household/data/models/ingredient_model.dart';
import 'package:tadbirrah/core/shared/household/data/repos/household_repo.dart';

class HouseholdRepoImpl implements HouseholdRepo {
  final SupabaseClient supabaseClient;
  final AppDatabase appDatabase;
  final ConnectivityService connectivityService;
  final SyncService syncService;
  final _householdChangesController =
      StreamController<HouseholdModel>.broadcast();

  static const _memoryCacheTtl = Duration(seconds: 5);
  String? _cachedHouseholdUserId;
  HouseholdModel? _cachedHousehold;
  DateTime? _cachedHouseholdAt;
  Future<Either<ErrorModel, HouseholdModel>>? _inFlightGetHousehold;
  Future<void>? _pendingRemoteMutation;
  List<IngredientModel>? _cachedIngredients;

  void _trackRemoteMutation(Future<void> Function() task) {
    final previous = _pendingRemoteMutation;
    final next = () async {
      if (previous != null) {
        try {
          await previous;
        } catch (_) {}
      }
      await task();
    }();
    _pendingRemoteMutation = next;
    next.whenComplete(() {
      if (identical(_pendingRemoteMutation, next)) {
        _pendingRemoteMutation = null;
      }
    });
    unawaited(next);
  }

  HouseholdRepoImpl({
    required this.supabaseClient,
    required this.appDatabase,
    required this.connectivityService,
    required this.syncService,
  });

  @override
  Stream<HouseholdModel> get onHouseholdChanged =>
      _householdChangesController.stream;

  @override
  void clearMemoryCache() {
    _cachedHouseholdUserId = null;
    _cachedHousehold = null;
    _cachedHouseholdAt = null;
    _inFlightGetHousehold = null;
  }

  @override
  HouseholdModel? get cachedHousehold {
    final userId = supabaseClient.auth.currentUser?.id;
    if (userId == null || _cachedHouseholdUserId != userId) return null;
    return _cachedHousehold;
  }

  Future<HouseholdModel?> _readCachedHousehold(String userId) async {
    final row = await appDatabase.getCachedHousehold(userId);
    if (row == null) return null;
    try {
      final map = jsonDecode(row.householdJson) as Map<String, dynamic>;
      return HouseholdModel.fromJson(map);
    } catch (_) {
      return null;
    }
  }

  Future<void> _cacheHousehold(HouseholdModel household) async {
    await appDatabase.upsertCachedHousehold(
      CachedHouseholdsCompanion.insert(
        id: household.id,
        householdJson: jsonEncode(household.toJson()),
        updatedAt: Value(household.updatedAt ?? DateTime.now().toUtc()),
      ),
    );
  }

  Future<void> _enqueueHouseholdSync(
    String userId,
    HouseholdModel household,
  ) async {
    await appDatabase.deletePendingSyncForRecord(
      tableName: 'households',
      recordId: userId,
    );
    final payload = {
      ...household.toUpdateJson(),
      'id': userId,
    };
    await appDatabase.enqueueSync(
      tableName: 'households',
      operation: 'upsert',
      recordId: userId,
      payload: jsonEncode(payload),
    );
  }

  @override
  Future<Either<ErrorModel, HouseholdModel>> getHousehold() async {
    final userId = supabaseClient.auth.currentUser?.id;
    if (userId == null) {
      return const Left(
        ErrorModel(errorMessage: 'يرجى تسجيل الدخول أولاً.'),
      );
    }

    if (_cachedHouseholdUserId == userId &&
        _cachedHousehold != null &&
        _cachedHouseholdAt != null &&
        DateTime.now().difference(_cachedHouseholdAt!) < _memoryCacheTtl) {
      return Right(_cachedHousehold!);
    }

    // Deduplicate concurrent household fetches across startup tabs.
    if (_inFlightGetHousehold != null && _cachedHouseholdUserId == userId) {
      return _inFlightGetHousehold!;
    }

    if (_cachedHouseholdUserId != userId) {
      _cachedHousehold = null;
      _cachedHouseholdAt = null;
    }
    _cachedHouseholdUserId = userId;
    final future = _fetchHousehold(userId);
    _inFlightGetHousehold = future;
    try {
      return await future;
    } finally {
      if (identical(_inFlightGetHousehold, future)) {
        _inFlightGetHousehold = null;
      }
    }
  }

  Future<Either<ErrorModel, HouseholdModel>> _fetchHousehold(
    String userId,
  ) async {
    // 1) If offline, return cached household immediately (0ms).
    if (!await connectivityService.isConnected) {
      final cached = await _readCachedHousehold(userId);
      if (cached != null) {
        _cachedHouseholdUserId = userId;
        _cachedHousehold = cached;
        _cachedHouseholdAt = DateTime.now();
        return Right(cached);
      }
      return const Left(
        ErrorModel(
          errorMessage: 'تعذر تحميل بيانات البيت، تأكد من الاتصال بالإنترنت.',
        ),
      );
    }

    // 2) Wait for any in-flight optimistic household update before pulling fresh data.
    if (_pendingRemoteMutation != null) {
      try {
        await _pendingRemoteMutation;
      } catch (_) {}
    }

    // 3) Push any pending offline household edits before pulling fresh data.
    if (await appDatabase.hasPendingSyncForTable('households')) {
      await syncService.syncPendingChanges();
      if (await appDatabase.hasPendingSyncForTable('households')) {
        final cached = await _readCachedHousehold(userId);
        if (cached != null) {
          _cachedHouseholdUserId = userId;
          _cachedHousehold = cached;
          _cachedHouseholdAt = DateTime.now();
          return Right(cached);
        }
      }
    }

    try {
      final response = await supabaseClient
          .from('households')
          .select()
          .eq('id', userId)
          .single();

      final household = HouseholdModel.fromJson(response);
      await _cacheHousehold(household);
      _cachedHousehold = household;
      _cachedHouseholdAt = DateTime.now();
      return Right(household);
    } on PostgrestException catch (e) {
      return Left(
        ErrorModel(
          statusCode: int.tryParse(e.code ?? ''),
          errorMessage: e.message,
        ),
      );
    } catch (_) {
      final cached = await _readCachedHousehold(userId);
      if (cached != null) {
        _cachedHouseholdUserId = userId;
        _cachedHousehold = cached;
        _cachedHouseholdAt = DateTime.now();
        return Right(cached);
      }
      return const Left(
        ErrorModel(
          errorMessage: 'تعذر تحميل بيانات البيت، تأكد من الاتصال بالإنترنت.',
        ),
      );
    }
  }

  static const _ingredientsLastSyncKey = 'ingredients_catalog_last_sync_ms';
  static const _catalogRefreshInterval = Duration(hours: 24);
  static const _catalogVersionCheckCooldown = Duration(minutes: 15);
  DateTime? _lastIngredientsVersionCheckAt;
  Future<void>? _inFlightIngredientsRefresh;

  Future<void> _revalidateIngredientsInBackground(int localCount) async {
    if (_inFlightIngredientsRefresh != null) return;
    if (_lastIngredientsVersionCheckAt != null &&
        DateTime.now().difference(_lastIngredientsVersionCheckAt!) <
            _catalogVersionCheckCooldown) {
      return;
    }
    _lastIngredientsVersionCheckAt = DateTime.now();

    final task = () async {
      try {
        final needsRefresh = _isCatalogStale() ||
            (await supabaseClient
                    .from('ingredients')
                    .count(CountOption.exact)) !=
                localCount;
        if (needsRefresh) {
          await _refreshIngredientsFromSupabase();
        }
      } catch (_) {
        // Offline or transient error: keep serving local Drift cache.
      }
    }();
    _inFlightIngredientsRefresh = task;
    try {
      await task;
    } finally {
      if (identical(_inFlightIngredientsRefresh, task)) {
        _inFlightIngredientsRefresh = null;
      }
    }
  }

  @override
  Future<Either<ErrorModel, List<IngredientModel>>> getAllIngredients() async {
    // 0) Warm RAM cache (0ms) + lightweight background count check.
    if (_cachedIngredients != null && _cachedIngredients!.isNotEmpty) {
      unawaited(_revalidateIngredientsInBackground(_cachedIngredients!.length));
      return Right(_cachedIngredients!);
    }

    // 1) Return cached ingredients immediately from Drift (works offline).
    final cached = await appDatabase.getAllCachedIngredients();
    if (cached.isNotEmpty) {
      final models = cached
          .map(
            (row) => IngredientModel(
              id: row.id,
              nameAr: row.nameAr,
              category: row.category,
              defaultUnit: row.defaultUnit,
              avgPricePerUnit: row.avgPricePerUnit,
            ),
          )
          .toList();
      _cachedIngredients = models;

      unawaited(_revalidateIngredientsInBackground(models.length));
      return Right(models);
    }

    // 2) First run (empty cache): fetch from Supabase and cache locally.
    try {
      final ingredients = await _refreshIngredientsFromSupabase();
      return Right(ingredients);
    } on PostgrestException catch (e) {
      return Left(
        ErrorModel(
          statusCode: int.tryParse(e.code ?? ''),
          errorMessage: e.message,
        ),
      );
    } catch (_) {
      return const Left(
        ErrorModel(
          errorMessage: 'تعذر تحميل المكونات، تأكد من الاتصال بالإنترنت.',
        ),
      );
    }
  }

  bool _isCatalogStale() {
    final lastMs = CacheHelper.getInt(key: _ingredientsLastSyncKey);
    if (lastMs == null) return true;
    final age = DateTime.now().millisecondsSinceEpoch - lastMs;
    return age >= _catalogRefreshInterval.inMilliseconds;
  }

  Future<List<IngredientModel>> _refreshIngredientsFromSupabase() async {
    final response = await supabaseClient
        .from('ingredients')
        .select()
        .order('name_ar', ascending: true);

    final ingredients = (response as List<dynamic>)
        .map((json) => IngredientModel.fromJson(json as Map<String, dynamic>))
        .toList();

    final companions = ingredients
        .map(
          (item) => CachedIngredientsCompanion.insert(
            id: item.id,
            nameAr: item.nameAr,
            category: item.category,
            defaultUnit: item.defaultUnit,
            avgPricePerUnit: Value(item.avgPricePerUnit),
          ),
        )
        .toList();

    if (companions.isNotEmpty) {
      await appDatabase.replaceAllIngredients(companions);
    }
    _cachedIngredients = ingredients;
    await CacheHelper.saveData(
      key: _ingredientsLastSyncKey,
      value: DateTime.now().millisecondsSinceEpoch,
    );
    return ingredients;
  }

  @override
  Future<Either<ErrorModel, HouseholdModel>> saveHouseholdSetup({
    required String name,
    required int familySize,
    List<String> memberNames = const [],
    required double dailyBudget,
    required List<String> preferredCategories,
    required List<String> dislikedIngredientIds,
  }) async {
    final userId = supabaseClient.auth.currentUser?.id;
    if (userId == null) {
      return const Left(
        ErrorModel(errorMessage: 'يرجى تسجيل الدخول أولاً.'),
      );
    }

    final household = HouseholdModel(
      id: userId,
      name: name.trim(),
      familySize: familySize,
      memberNames: HouseholdModel.normalizeMemberNames(memberNames, familySize),
      dailyBudget: dailyBudget,
      preferredCategories: preferredCategories,
      dislikedIngredientIds: dislikedIngredientIds,
      onboardingCompleted: true,
    );

    return updateHousehold(household);
  }

  @override
  Future<Either<ErrorModel, HouseholdModel>> updateHousehold(
    HouseholdModel household,
  ) async {
    final userId = supabaseClient.auth.currentUser?.id;
    if (userId == null) {
      return const Left(
        ErrorModel(errorMessage: 'يرجى تسجيل الدخول أولاً.'),
      );
    }

    final localUpdated = household.copyWith(
      id: userId,
      name: household.name.trim(),
      updatedAt: DateTime.now().toUtc(),
    );

    // 1) Update local Drift cache and notify listeners ONCE immediately (offline-first).
    _cachedHouseholdUserId = userId;
    _cachedHousehold = localUpdated;
    _cachedHouseholdAt = DateTime.now();
    await _cacheHousehold(localUpdated);
    _householdChangesController.add(localUpdated);

    // 2) Persist to Supabase in the background (with offline SyncQueue fallback).
    _trackRemoteMutation(() async {
      if (!await connectivityService.isConnected) {
        await _enqueueHouseholdSync(userId, localUpdated);
        return;
      }

      try {
        await supabaseClient
            .from('households')
            .update(localUpdated.toUpdateJson())
            .eq('id', userId);
        await appDatabase.deletePendingSyncForRecord(
          tableName: 'households',
          recordId: userId,
        );
      } catch (_) {
        // Network dropped mid-request: queue the update to sync once online.
        await _enqueueHouseholdSync(userId, localUpdated);
      }
    });

    return Right(localUpdated);
  }
}
