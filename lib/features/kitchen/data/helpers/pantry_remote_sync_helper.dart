import 'dart:async';
import 'dart:convert';

import 'package:drift/drift.dart' show Value;
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:tadbirrah/core/database/app_database.dart';
import 'package:tadbirrah/core/services/connectivity_service.dart';

/// Serializes background Supabase writes for `pantry_items` and automatically
/// falls back to the Drift offline outbox (`sync_queue`) when offline or on error.
class PantryRemoteSyncHelper {
  PantryRemoteSyncHelper({
    required this.supabaseClient,
    required this.appDatabase,
    required this.connectivityService,
  });

  final SupabaseClient supabaseClient;
  final AppDatabase appDatabase;
  final ConnectivityService connectivityService;

  Future<void>? _pendingRemoteMutation;

  /// Waits for any in-flight optimistic write to finish before a fresh pull.
  Future<void> waitForPending() async {
    final pending = _pendingRemoteMutation;
    if (pending == null) return;
    try {
      await pending;
    } catch (_) {}
  }

  void _track(Future<void> Function() task) {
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

  void enqueueUpsert(String recordId, Map<String, dynamic> payload) {
    _track(() async {
      if (!await connectivityService.isConnected) {
        await appDatabase.enqueueSync(
          tableName: 'pantry_items',
          operation: 'upsert',
          recordId: recordId,
          payload: jsonEncode(payload),
        );
        return;
      }
      try {
        await supabaseClient.from('pantry_items').upsert(payload);
      } catch (_) {
        await appDatabase.enqueueSync(
          tableName: 'pantry_items',
          operation: 'upsert',
          recordId: recordId,
          payload: jsonEncode(payload),
        );
      }
    });
  }

  void enqueueBatchUpsert(List<Map<String, dynamic>> payloads) {
    if (payloads.isEmpty) return;
    _track(() async {
      Future<void> enqueueAll() async {
        await appDatabase.enqueueSyncBatch([
          for (final payload in payloads)
            SyncQueueCompanion.insert(
              targetTable: 'pantry_items',
              operation: 'upsert',
              recordId: payload['id'] as String,
              payload: Value(jsonEncode(payload)),
            ),
        ]);
      }

      if (!await connectivityService.isConnected) {
        await enqueueAll();
        return;
      }
      try {
        await supabaseClient.from('pantry_items').upsert(payloads);
      } catch (_) {
        await enqueueAll();
      }
    });
  }

  void enqueueDelete({required String recordId, required String? userId}) {
    _track(() async {
      if (!await connectivityService.isConnected) {
        await appDatabase.enqueueSync(
          tableName: 'pantry_items',
          operation: 'delete',
          recordId: recordId,
        );
        return;
      }
      try {
        if (userId != null) {
          await supabaseClient
              .from('pantry_items')
              .delete()
              .eq('household_id', userId)
              .eq('id', recordId);
        } else {
          await supabaseClient.from('pantry_items').delete().eq('id', recordId);
        }
      } catch (_) {
        await appDatabase.enqueueSync(
          tableName: 'pantry_items',
          operation: 'delete',
          recordId: recordId,
        );
      }
    });
  }

  void enqueueDeductions({
    required String? userId,
    required List<String> deleteIds,
    required List<Map<String, dynamic>> updatePayloads,
  }) {
    _track(() async {
      Future<void> enqueueAllOffline() async {
        await appDatabase.enqueueSyncBatch([
          for (final id in deleteIds)
            SyncQueueCompanion.insert(
              targetTable: 'pantry_items',
              operation: 'delete',
              recordId: id,
            ),
          for (final payload in updatePayloads)
            SyncQueueCompanion.insert(
              targetTable: 'pantry_items',
              operation: 'upsert',
              recordId: payload['id'] as String,
              payload: Value(jsonEncode(payload)),
            ),
        ]);
      }

      if (!await connectivityService.isConnected) {
        await enqueueAllOffline();
        return;
      }

      try {
        final remoteOps = <Future<void>>[
          if (deleteIds.isNotEmpty)
            userId != null
                ? supabaseClient
                    .from('pantry_items')
                    .delete()
                    .eq('household_id', userId)
                    .inFilter('id', deleteIds)
                : supabaseClient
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
    });
  }
}
