import 'package:dartz/dartz.dart';
import 'package:tadbirrah/core/errors/errors/error_model.dart';
import 'package:tadbirrah/features/meal_history/data/models/meal_log_model.dart';

abstract class MealHistoryRepo {
  /// Emits whenever a meal log is deleted so dependent caches can invalidate.
  Stream<void> get onMealLogDeleted;

  Future<Either<ErrorModel, List<MealLogModel>>> getRecentMealLogs({
    int days = 7,
  });

  Future<Either<ErrorModel, void>> deleteMealLog(String logId);

  /// Clears user-specific in-memory meal logs cache on logout / account switch.
  void clearMemoryCache();
}
