import 'dart:async';

import 'package:dartz/dartz.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:tadbirrah/core/errors/errors/error_model.dart';
import 'package:tadbirrah/features/home/data/models/recipe_model.dart';
import 'package:tadbirrah/features/home/data/services/recommendation/recommendation_context.dart';
import 'package:tadbirrah/features/recipe_details/data/models/cooking_note_model.dart';
import 'package:tadbirrah/features/recipe_details/data/repos/recipe_details_repo.dart';

class RecipeDetailsRepoImpl implements RecipeDetailsRepo {
  final SupabaseClient supabaseClient;
  final _mealLoggedController = StreamController<MealLoggedEvent>.broadcast();
  final _notesChangedController = StreamController<void>.broadcast();

  String? _cachedNoteIdsUserId;
  Set<String>? _cachedNoteRecipeIds;
  DateTime? _cachedNoteIdsAt;
  Future<Either<ErrorModel, Set<String>>>? _inFlightNoteIds;
  static const _noteIdsCacheTtl = Duration(seconds: 30);

  String? _cachedNotesUserId;
  final Map<String, ({List<CookingNoteModel> notes, DateTime fetchedAt})>
      _notesByRecipeCache = {};

  String? _cookedTodayUserId;
  String? _cookedTodayDate;
  Set<String>? _cookedTodayRecipeIds;
  Future<Set<String>>? _inFlightCookedToday;

  @override
  void clearMemoryCache() {
    _cachedNoteIdsUserId = null;
    _cachedNoteRecipeIds = null;
    _cachedNoteIdsAt = null;
    _inFlightNoteIds = null;
    _cachedNotesUserId = null;
    _notesByRecipeCache.clear();
    _cookedTodayUserId = null;
    _cookedTodayDate = null;
    _cookedTodayRecipeIds = null;
    _inFlightCookedToday = null;
  }

  void _invalidateNoteIdsCache() {
    _cachedNoteRecipeIds = null;
    _cachedNoteIdsAt = null;
  }

  RecipeDetailsRepoImpl({required this.supabaseClient});

  @override
  Stream<MealLoggedEvent> get onMealLogged => _mealLoggedController.stream;

  @override
  Stream<void> get onNotesChanged => _notesChangedController.stream;

  String? get _userId => supabaseClient.auth.currentUser?.id;

  String get _todayIsoDate => DateTime.now().toIso8601String().split('T').first;

  @override
  Future<Either<ErrorModel, List<CookingNoteModel>>> getCookingNotes(
    String recipeId,
  ) async {
    try {
      final userId = _userId;
      if (userId == null) return const Right([]);

      if (_cachedNotesUserId != userId) {
        _cachedNotesUserId = userId;
        _notesByRecipeCache.clear();
      }
      final cached = _notesByRecipeCache[recipeId];
      if (cached != null &&
          DateTime.now().difference(cached.fetchedAt) < _noteIdsCacheTtl) {
        return Right(List<CookingNoteModel>.of(cached.notes));
      }

      final response = await supabaseClient
          .from('cooking_notes')
          .select()
          .eq('household_id', userId)
          .eq('recipe_id', recipeId)
          .order('updated_at', ascending: false);

      final notes = (response as List<dynamic>)
          .map((e) => CookingNoteModel.fromJson(e as Map<String, dynamic>))
          .toList();

      _notesByRecipeCache[recipeId] = (notes: notes, fetchedAt: DateTime.now());
      return Right(List<CookingNoteModel>.of(notes));
    } on PostgrestException catch (e) {
      return Left(ErrorModel(errorMessage: e.message));
    } catch (_) {
      return const Left(
        ErrorModel(errorMessage: 'تعذر تحميل الملاحظات، حاول مرة أخرى.'),
      );
    }
  }

  @override
  Future<Either<ErrorModel, Set<String>>> getRecipeIdsWithNotes() async {
    final userId = _userId;
    if (userId == null) return const Right({});

    if (_cachedNoteIdsUserId == userId &&
        _cachedNoteRecipeIds != null &&
        _cachedNoteIdsAt != null &&
        DateTime.now().difference(_cachedNoteIdsAt!) < _noteIdsCacheTtl) {
      return Right(Set<String>.of(_cachedNoteRecipeIds!));
    }

    if (_inFlightNoteIds != null && _cachedNoteIdsUserId == userId) {
      return _inFlightNoteIds!;
    }

    if (_cachedNoteIdsUserId != userId) {
      _cachedNoteRecipeIds = null;
      _cachedNoteIdsAt = null;
    }
    _cachedNoteIdsUserId = userId;
    final future = _fetchRecipeIdsWithNotes(userId);
    _inFlightNoteIds = future;
    try {
      return await future;
    } finally {
      if (identical(_inFlightNoteIds, future)) {
        _inFlightNoteIds = null;
      }
    }
  }

  Future<Either<ErrorModel, Set<String>>> _fetchRecipeIdsWithNotes(
    String userId,
  ) async {
    try {
      final response = await supabaseClient
          .from('cooking_notes')
          .select('recipe_id')
          .eq('household_id', userId);

      final ids = (response as List<dynamic>)
          .map((e) => (e as Map<String, dynamic>)['recipe_id'] as String?)
          .whereType<String>()
          .toSet();

      _cachedNoteRecipeIds = ids;
      _cachedNoteIdsAt = DateTime.now();
      return Right(Set<String>.of(ids));
    } catch (_) {
      return const Right({});
    }
  }

  @override
  Future<Either<ErrorModel, CookingNoteModel>> addCookingNote({
    required String recipeId,
    required String content,
  }) async {
    try {
      final userId = _userId;
      if (userId == null) {
        return const Left(ErrorModel(errorMessage: 'برجاء تسجيل الدخول أولاً.'));
      }

      final response = await supabaseClient
          .from('cooking_notes')
          .insert({
            'household_id': userId,
            'recipe_id': recipeId,
            'content': content.trim(),
          })
          .select()
          .single();

      final saved = CookingNoteModel.fromJson(response);
      if (_cachedNotesUserId == userId) {
        final existing = _notesByRecipeCache[recipeId]?.notes ?? const [];
        _notesByRecipeCache[recipeId] = (
          notes: [saved, ...existing],
          fetchedAt: DateTime.now(),
        );
      }
      if (_cachedNoteIdsUserId == userId && _cachedNoteRecipeIds != null) {
        _cachedNoteRecipeIds!.add(recipeId);
        _cachedNoteIdsAt = DateTime.now();
      } else {
        _invalidateNoteIdsCache();
      }
      _notesChangedController.add(null);
      return Right(saved);
    } on PostgrestException catch (e) {
      return Left(ErrorModel(errorMessage: e.message));
    } catch (_) {
      return const Left(
        ErrorModel(errorMessage: 'تعذر حفظ الملاحظة، تأكد من الاتصال بالإنترنت.'),
      );
    }
  }

  @override
  Future<Either<ErrorModel, void>> deleteCookingNote(String noteId) async {
    try {
      final userId = _userId;
      if (userId == null) return const Right(null);

      // Update per-recipe RAM cache immediately.
      if (_cachedNotesUserId == userId) {
        for (final entry in _notesByRecipeCache.entries.toList()) {
          final filtered =
              entry.value.notes.where((n) => n.id != noteId).toList();
          if (filtered.length != entry.value.notes.length) {
            _notesByRecipeCache[entry.key] = (
              notes: filtered,
              fetchedAt: DateTime.now(),
            );
          }
        }
      }

      await supabaseClient
          .from('cooking_notes')
          .delete()
          .eq('id', noteId)
          .eq('household_id', userId);

      _invalidateNoteIdsCache();
      _notesChangedController.add(null);
      return const Right(null);
    } on PostgrestException catch (e) {
      return Left(ErrorModel(errorMessage: e.message));
    } catch (_) {
      return const Left(
        ErrorModel(errorMessage: 'تعذر حذف الملاحظة، حاول مرة أخرى.'),
      );
    }
  }

  Future<Set<String>> _getCookedTodayIds(String userId) async {
    final today = _todayIsoDate;
    if (_cookedTodayUserId == userId &&
        _cookedTodayDate == today &&
        _cookedTodayRecipeIds != null) {
      return _cookedTodayRecipeIds!;
    }
    if (_inFlightCookedToday != null &&
        _cookedTodayUserId == userId &&
        _cookedTodayDate == today) {
      return _inFlightCookedToday!;
    }

    if (_cookedTodayUserId != userId || _cookedTodayDate != today) {
      _cookedTodayRecipeIds = null;
    }
    _cookedTodayUserId = userId;
    _cookedTodayDate = today;
    final future = () async {
      final response = await supabaseClient
          .from('meal_logs')
          .select('recipe_id')
          .eq('household_id', userId)
          .eq('cooked_at', today);
      final ids = (response as List<dynamic>)
          .map((e) => (e as Map<String, dynamic>)['recipe_id'] as String?)
          .whereType<String>()
          .toSet();
      _cookedTodayRecipeIds = ids;
      return ids;
    }();
    _inFlightCookedToday = future;
    try {
      return await future;
    } finally {
      if (identical(_inFlightCookedToday, future)) {
        _inFlightCookedToday = null;
      }
    }
  }

  @override
  Future<Either<ErrorModel, bool>> isCookedToday(String recipeId) async {
    try {
      final userId = _userId;
      if (userId == null) return const Right(false);

      final ids = await _getCookedTodayIds(userId);
      return Right(ids.contains(recipeId));
    } catch (_) {
      return const Right(false);
    }
  }

  @override
  Future<Either<ErrorModel, void>> logMealCookedToday(
    String recipeId, {
    MealType? mealType,
    RecipeModel? recipe,
  }) async {
    try {
      final userId = _userId;
      if (userId == null) {
        return const Left(ErrorModel(errorMessage: 'برجاء تسجيل الدخول أولاً.'));
      }

      final today = _todayIsoDate;
      await supabaseClient.from('meal_logs').insert({
        'household_id': userId,
        'recipe_id': recipeId,
        'cooked_at': today,
      });

      if (_cookedTodayUserId == userId && _cookedTodayDate == today) {
        (_cookedTodayRecipeIds ??= <String>{}).add(recipeId);
      } else {
        _cookedTodayUserId = userId;
        _cookedTodayDate = today;
        _cookedTodayRecipeIds = {recipeId};
      }

      _mealLoggedController.add(
        MealLoggedEvent(
          recipeId: recipeId,
          mealType: mealType,
          recipe: recipe,
        ),
      );
      return const Right(null);
    } on PostgrestException catch (e) {
      return Left(ErrorModel(errorMessage: e.message));
    } catch (_) {
      return const Left(
        ErrorModel(errorMessage: 'تعذر تسجيل الوجبة، تأكد من الاتصال بالإنترنت.'),
      );
    }
  }

  @override
  void clearCookedTodayCacheFor(String recipeId) {
    _cookedTodayRecipeIds?.remove(recipeId);
  }
}
