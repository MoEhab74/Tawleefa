part of 'home_cubit.dart';

enum HomeStatus { initial, loading, success, failure }

class HomeState {
  final HomeStatus status;
  final HouseholdModel? household;
  final List<RecipeModel> allRecipes;
  final List<RecommendedRecipeModel> recommendedRecipes;
  final List<PantryItemModel> pantryItems;
  final Set<String> favoriteRecipeIds;
  final Set<String> recentMealLogIds;
  final List<MealLogSummary> mealHistory;
  final MealType selectedMealType;
  final RecommendationMood selectedMood;
  final Set<String> skippedRecipeIds;
  final Set<String> shownRecipeIds;
  final int shuffleSeed;
  final int currentOffset;
  final double? activeBudget;
  final String? errorMessage;

  const HomeState({
    this.status = HomeStatus.initial,
    this.household,
    this.allRecipes = const [],
    this.recommendedRecipes = const [],
    this.pantryItems = const [],
    this.favoriteRecipeIds = const {},
    this.recentMealLogIds = const {},
    this.mealHistory = const [],
    this.selectedMealType = MealType.lunch,
    this.selectedMood = RecommendationMood.balanced,
    this.skippedRecipeIds = const {},
    this.shownRecipeIds = const {},
    this.shuffleSeed = 0,
    this.currentOffset = 0,
    this.activeBudget,
    this.errorMessage,
  });

  int get effectiveBudget =>
      (activeBudget ?? household?.dailyBudget ?? 150).round();

  int get familySize => household?.familySize ?? 4;

  String get familyName => household?.name ?? 'بيتنا';

  /// Total cooked meals logged in the past 7 days for the Home quick-action badge.
  int get weeklyMealsCount {
    if (mealHistory.isEmpty) return recentMealLogIds.length;
    final cutoff = DateTime.now().subtract(const Duration(days: 7));
    return mealHistory.where((e) => !e.cookedAt.isBefore(cutoff)).length;
  }

  /// Current batch of up to 3 suggestions shown in the carousel
  List<RecommendedRecipeModel> get visibleSuggestions {
    if (recommendedRecipes.isEmpty) return const [];
    final total = recommendedRecipes.length;
    final count = total < 3 ? total : 3;
    return List.generate(
      count,
      (i) => recommendedRecipes[(currentOffset + i) % total],
    );
  }

  /// Non-expired pantry items currently usable for cooking & recommendations.
  List<PantryItemModel> get usablePantryItems =>
      pantryItems.where((item) => !item.isExpired).toList();

  /// First 4 usable (non-expired) pantry items formatted for the "مطبخك فيه إيه؟" card
  List<String> get previewPantryLabels {
    return usablePantryItems
        .take(4)
        .map((item) => '${item.displayName} (${item.formattedQuantity})')
        .toList();
  }

  HomeState copyWith({
    HomeStatus? status,
    HouseholdModel? household,
    List<RecipeModel>? allRecipes,
    List<RecommendedRecipeModel>? recommendedRecipes,
    List<PantryItemModel>? pantryItems,
    Set<String>? favoriteRecipeIds,
    Set<String>? recentMealLogIds,
    List<MealLogSummary>? mealHistory,
    MealType? selectedMealType,
    RecommendationMood? selectedMood,
    Set<String>? skippedRecipeIds,
    Set<String>? shownRecipeIds,
    int? shuffleSeed,
    int? currentOffset,
    double? activeBudget,
    String? errorMessage,
  }) {
    return HomeState(
      status: status ?? this.status,
      household: household ?? this.household,
      allRecipes: allRecipes ?? this.allRecipes,
      recommendedRecipes: recommendedRecipes ?? this.recommendedRecipes,
      pantryItems: pantryItems ?? this.pantryItems,
      favoriteRecipeIds: favoriteRecipeIds ?? this.favoriteRecipeIds,
      recentMealLogIds: recentMealLogIds ?? this.recentMealLogIds,
      mealHistory: mealHistory ?? this.mealHistory,
      selectedMealType: selectedMealType ?? this.selectedMealType,
      selectedMood: selectedMood ?? this.selectedMood,
      skippedRecipeIds: skippedRecipeIds ?? this.skippedRecipeIds,
      shownRecipeIds: shownRecipeIds ?? this.shownRecipeIds,
      shuffleSeed: shuffleSeed ?? this.shuffleSeed,
      currentOffset: currentOffset ?? this.currentOffset,
      activeBudget: activeBudget ?? this.activeBudget,
      errorMessage: errorMessage,
    );
  }
}
