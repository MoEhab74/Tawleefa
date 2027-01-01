part of 'kitchen_cubit.dart';

enum KitchenStatus { initial, loading, success, failure }

class KitchenState {
  final KitchenStatus status;
  final bool isSubmitting;
  final List<PantryItemModel> pantryItems;
  final List<IngredientModel> catalogIngredients;
  final String searchQuery;
  final String selectedCategory;
  final String? errorMessage;

  /// Precomputed filtered & urgency-sorted list (avoids O(N log N) work in build).
  final List<PantryItemModel> filteredItems;

  /// Precomputed category counts for filter chips.
  final Map<String, int> categoryCounts;

  const KitchenState({
    this.status = KitchenStatus.initial,
    this.isSubmitting = false,
    this.pantryItems = const [],
    this.catalogIngredients = const [],
    this.searchQuery = '',
    this.selectedCategory = 'الكل',
    this.errorMessage,
    this.filteredItems = const [],
    this.categoryCounts = const {'الكل': 0},
  });

  static List<PantryItemModel> _computeFilteredItems({
    required List<PantryItemModel> items,
    required String searchQuery,
    required String selectedCategory,
  }) {
    if (items.isEmpty) return const [];
    final query = normalizeArabic(searchQuery);
    final now = DateTime.now();
    final filtered = items.where((item) {
      final matchesCategory =
          selectedCategory == 'الكل' || item.category == selectedCategory;
      final matchesSearch = query.isEmpty ||
          normalizeArabic(item.displayName).contains(query) ||
          normalizeArabic(item.category).contains(query) ||
          normalizeArabic(item.storageLocation).contains(query);
      return matchesCategory && matchesSearch;
    }).toList();

    int urgencyRank(PantryItemModel item) {
      final days = item.daysUntilExpiry(now);
      if (days == null || days > 3) return 1000;
      return days; // expired (<0) first, then today (0), 1, 2, 3
    }

    filtered.sort((a, b) => urgencyRank(a).compareTo(urgencyRank(b)));
    return filtered;
  }

  static Map<String, int> _computeCategoryCounts(List<PantryItemModel> items) {
    final counts = <String, int>{'الكل': items.length};
    for (final item in items) {
      counts[item.category] = (counts[item.category] ?? 0) + 1;
    }
    return counts;
  }

  /// Helper for Smart Merge preview in Bottom Sheet (never merges into expired items).
  PantryItemModel? findExistingByIngredientId(String ingredientId) {
    for (final item in pantryItems) {
      if (item.ingredientId == ingredientId && !item.isExpired) return item;
    }
    return null;
  }

  KitchenState copyWith({
    KitchenStatus? status,
    bool? isSubmitting,
    List<PantryItemModel>? pantryItems,
    List<IngredientModel>? catalogIngredients,
    String? searchQuery,
    String? selectedCategory,
    String? errorMessage,
  }) {
    final nextItems = pantryItems ?? this.pantryItems;
    final nextQuery = searchQuery ?? this.searchQuery;
    final nextCategory = selectedCategory ?? this.selectedCategory;

    final itemsChanged = !identical(nextItems, this.pantryItems);
    final filterInputsChanged = itemsChanged ||
        nextQuery != this.searchQuery ||
        nextCategory != this.selectedCategory;

    return KitchenState(
      status: status ?? this.status,
      isSubmitting: isSubmitting ?? this.isSubmitting,
      pantryItems: nextItems,
      catalogIngredients: catalogIngredients ?? this.catalogIngredients,
      searchQuery: nextQuery,
      selectedCategory: nextCategory,
      errorMessage: errorMessage,
      filteredItems: filterInputsChanged
          ? _computeFilteredItems(
              items: nextItems,
              searchQuery: nextQuery,
              selectedCategory: nextCategory,
            )
          : filteredItems,
      categoryCounts:
          itemsChanged ? _computeCategoryCounts(nextItems) : categoryCounts,
    );
  }
}
