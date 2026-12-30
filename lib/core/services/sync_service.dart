import 'dart:async';
import 'dart:convert';

import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:tadbirrah/core/database/app_database.dart';
import 'package:tadbirrah/core/services/connectivity_service.dart';

/// Background synchronization engine (Outbox / Sync Queue pattern).
/// Watches connectivity and pushes queued offline mutations to Supabase in order.
class SyncService {
  final AppDatabase appDatabase;
  final SupabaseClient supabaseClient;
  final ConnectivityService connectivityService;

  StreamSubscription<bool>? _connectivitySub;
  bool _isSyncing = false;

  SyncService({
    required this.appDatabase,
    required this.supabaseClient,
    required this.connectivityService,
  });

  /// Call once after Supabase.initialize() in main.dart.
  void startListening() {
    _connectivitySub?.cancel();
    _connectivitySub =
        connectivityService.onConnectivityChanged.listen((isOnline) {
      if (isOnline) {
        syncPendingChanges();
      }
    });

    // Also attempt an initial sync on startup if online
    syncPendingChanges();
  }

  /// Pushes all pending rows in [SyncQueue] to Supabase using per-table
  /// deduplication and bulk upserts/deletes to minimize network round-trips.
  Future<void> syncPendingChanges() async {
    if (_isSyncing) return;
    final userId = supabaseClient.auth.currentUser?.id;
    if (userId == null) return;
    if (!await connectivityService.isConnected) return;

    _isSyncing = true;
    try {
      final pending = await appDatabase.getPendingSyncItems();
      if (pending.isEmpty) return;

      // 1) Deduplicate by (targetTable, recordId), keeping the latest operation
      //    so repeated offline edits on the same row result in a single write.
      final latestByKey = <String, SyncQueueData>{};
      final supersededIds = <int>[];
      for (final item in pending) {
        final key = '${item.targetTable}:${item.recordId}';
        final previous = latestByKey[key];
        if (previous != null) {
          supersededIds.add(previous.id);
        }
        latestByKey[key] = item;
      }
      if (supersededIds.isNotEmpty) {
        await appDatabase.deleteSyncItems(supersededIds);
      }

      final active = latestByKey.values.toList();

      // 2) Partition into bulk-eligible tables vs sequential fallback.
      final pantryUpserts = <SyncQueueData>[];
      final pantryDeletes = <SyncQueueData>[];
      final favUpserts = <SyncQueueData>[];
      final favDeletes = <SyncQueueData>[];
      final otherItems = <SyncQueueData>[];

      for (final item in active) {
        if (item.targetTable == 'pantry_items') {
          if (item.operation == 'upsert' && item.payload != null) {
            pantryUpserts.add(item);
          } else if (item.operation == 'delete') {
            pantryDeletes.add(item);
          }
        } else if (item.targetTable == 'favorites') {
          if (item.operation == 'upsert' && item.payload != null) {
            favUpserts.add(item);
          } else if (item.operation == 'delete') {
            favDeletes.add(item);
          }
        } else {
          otherItems.add(item);
        }
      }

      final syncedIds = <int>[];

      // 3) Run bulk operations per table (at most 1 request per op type).
      try {
        final bulkOps = <Future<void>>[];

        if (pantryUpserts.isNotEmpty) {
          final payloads = _uniformPayloads(
            pantryUpserts
                .map((e) => jsonDecode(e.payload!) as Map<String, dynamic>)
                .toList(),
          );
          bulkOps.add(
            supabaseClient.from('pantry_items').upsert(payloads).then((_) {
              syncedIds.addAll(pantryUpserts.map((e) => e.id));
            }),
          );
        }
        if (pantryDeletes.isNotEmpty) {
          final ids = pantryDeletes.map((e) => e.recordId).toList();
          bulkOps.add(
            supabaseClient
                .from('pantry_items')
                .delete()
                .eq('household_id', userId)
                .inFilter('id', ids)
                .then((_) {
              syncedIds.addAll(pantryDeletes.map((e) => e.id));
            }),
          );
        }
        if (favUpserts.isNotEmpty) {
          final payloads = favUpserts
              .map((e) => jsonDecode(e.payload!) as Map<String, dynamic>)
              .toList();
          bulkOps.add(
            supabaseClient.from('favorites').upsert(payloads).then((_) {
              syncedIds.addAll(favUpserts.map((e) => e.id));
            }),
          );
        }
        if (favDeletes.isNotEmpty) {
          final ids = favDeletes.map((e) => e.recordId).toList();
          bulkOps.add(
            supabaseClient
                .from('favorites')
                .delete()
                .eq('household_id', userId)
                .inFilter('recipe_id', ids)
                .then((_) {
              syncedIds.addAll(favDeletes.map((e) => e.id));
            }),
          );
        }

        if (bulkOps.isNotEmpty) {
          await Future.wait(bulkOps);
        }
      } catch (_) {
        // Partial failures remain in SyncQueue for next sync attempt.
      }

      // 4) Remaining tables (e.g. households) run sequentially.
      for (final item in otherItems) {
        try {
          if (item.operation == 'upsert' && item.payload != null) {
            final data = jsonDecode(item.payload!) as Map<String, dynamic>;
            await supabaseClient.from(item.targetTable).upsert(data);
          } else if (item.operation == 'delete') {
            await supabaseClient
                .from(item.targetTable)
                .delete()
                .eq('id', item.recordId);
          }
          syncedIds.add(item.id);
        } catch (_) {
          break;
        }
      }

      if (syncedIds.isNotEmpty) {
        await appDatabase.deleteSyncItems(syncedIds);
      }
    } finally {
      _isSyncing = false;
    }
  }

  /// PostgREST bulk upsert requires all objects in the JSON array to have
  /// identical keys; fills any omitted keys with `null`.
  List<Map<String, dynamic>> _uniformPayloads(
    List<Map<String, dynamic>> rows,
  ) {
    if (rows.length <= 1) return rows;
    final allKeys = <String>{};
    for (final row in rows) {
      allKeys.addAll(row.keys);
    }
    return rows
        .map((row) => <String, dynamic>{
              for (final key in allKeys) key: row[key],
            })
        .toList();
  }

  void dispose() {
    _connectivitySub?.cancel();
  }
}
