import 'dart:async';

import 'package:dartz/dartz.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:tadbirrah/core/errors/errors/error_model.dart';
import 'package:tadbirrah/features/meal_history/data/models/meal_log_model.dart';
import 'package:tadbirrah/features/meal_history/data/repos/meal_history_repo.dart';
import 'package:tadbirrah/features/recipe_details/data/repos/recipe_details_repo.dart';

class MealHistoryRepoImpl implements MealHistoryRepo {
  final SupabaseClient supabaseClient;
  final _mealLogDeletedController = StreamController<void>.broadcast();

  static const _cacheTtl = Duration(seconds: 30);
  String? _cachedUserId;
  final Map<int, ({List<MealLogModel> logs, DateTime fetchedAt})> _logsCache =
      {};

  MealHistoryRepoImpl({
    required this.supabaseClient,
    Stream<MealLoggedEvent>? onMealLogged,
  }) {
    onMealLogged?.listen((_) => _logsCache.clear());
  }

  @override
  Stream<void> get onMealLogDeleted => _mealLogDeletedController.stream;

  @override
  void clearMemoryCache() {
    _cachedUserId = null;
    _logsCache.clear();
  }

  String? get _userId => supabaseClient.auth.currentUser?.id;

  @override
  Future<Either<ErrorModel, List<MealLogModel>>> getRecentMealLogs({
    int days = 7,
  }) async {
    try {
      final userId = _userId;
      if (userId == null) return const Right([]);

      if (_cachedUserId != userId) {
        _cachedUserId = userId;
        _logsCache.clear();
      }

      final cached = _logsCache[days];
      if (cached != null &&
          DateTime.now().difference(cached.fetchedAt) < _cacheTtl) {
        return Right(List<MealLogModel>.of(cached.logs));
      }

      final cutoff = DateTime.now()
          .subtract(Duration(days: days))
          .toIso8601String()
          .split('T')
          .first;

      final response = await supabaseClient
          .from('meal_logs')
          .select(
            'id, cooked_at, created_at, recipes(*, recipe_ingredients(*, ingredients(*)))',
          )
          .eq('household_id', userId)
          .gte('cooked_at', cutoff)
          .order('cooked_at', ascending: false)
          .order('created_at', ascending: false);

      final logs = (response as List<dynamic>)
          .map((e) => MealLogModel.fromJson(e as Map<String, dynamic>))
          .toList();

      _logsCache[days] = (logs: logs, fetchedAt: DateTime.now());
      return Right(List<MealLogModel>.of(logs));
    } on PostgrestException catch (e) {
      return Left(ErrorModel(errorMessage: e.message));
    } catch (_) {
      return const Left(
        ErrorModel(
          errorMessage: 'تعذر تحميل سجل الأكلات، تأكد من الاتصال بالإنترنت.',
        ),
      );
    }
  }

  @override
  Future<Either<ErrorModel, void>> deleteMealLog(String logId) async {
    try {
      final userId = _userId;
      if (userId == null) return const Right(null);

      await supabaseClient
          .from('meal_logs')
          .delete()
          .eq('id', logId)
          .eq('household_id', userId);

      // Update cached windows in-place so returning to Meal History is instant.
      if (_cachedUserId == userId) {
        for (final entry in _logsCache.entries.toList()) {
          _logsCache[entry.key] = (
            logs: entry.value.logs.where((l) => l.id != logId).toList(),
            fetchedAt: entry.value.fetchedAt,
          );
        }
      }
      _mealLogDeletedController.add(null);

      return const Right(null);
    } on PostgrestException catch (e) {
      return Left(ErrorModel(errorMessage: e.message));
    } catch (_) {
      return const Left(
        ErrorModel(errorMessage: 'تعذر حذف السجل، حاول مرة أخرى.'),
      );
    }
  }
}
