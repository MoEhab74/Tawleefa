import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:tadbirrah/core/theme/styles/app_colors.dart';
import 'package:tadbirrah/core/widgets/app_sized_box.dart';
import 'package:tadbirrah/features/home/data/models/recipe_model.dart';
import 'package:tadbirrah/features/home/data/models/recommended_recipe_model.dart';
import 'package:tadbirrah/features/home/data/services/recommendation/recommendation_context.dart';
import 'package:tadbirrah/features/home/presentation/widgets/recipe_suggestion_card.dart';
import 'package:tadbirrah/features/recipe_details/presentation/widgets/recipe_open_container.dart';

class HomeRecipesCarousel extends StatefulWidget {
  const HomeRecipesCarousel({
    super.key,
    required this.suggestions,
    required this.favoriteIds,
    required this.selectedMealType,
    required this.showSidePairings,
    required this.onFavoriteTap,
    required this.onSkipTap,
  });

  final List<RecommendedRecipeModel> suggestions;
  final Set<String> favoriteIds;
  final MealType selectedMealType;
  final bool showSidePairings;
  final ValueChanged<String> onFavoriteTap;
  final ValueChanged<RecipeModel> onSkipTap;

  @override
  State<HomeRecipesCarousel> createState() => _HomeRecipesCarouselState();
}

class _HomeRecipesCarouselState extends State<HomeRecipesCarousel> {
  late final PageController _pageController;
  late final ValueNotifier<int> _currentIndexNotifier;

  int get _defaultPage => 0;

  @override
  void initState() {
    super.initState();
    final initial = _defaultPage;
    _currentIndexNotifier = ValueNotifier<int>(initial);
    _pageController = PageController(
      viewportFraction: 0.82,
      initialPage: initial,
    );
  }

  @override
  void didUpdateWidget(covariant HomeRecipesCarousel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.suggestions != widget.suggestions &&
        _pageController.hasClients) {
      final target = _defaultPage;
      _currentIndexNotifier.value = target;
      _pageController.animateToPage(
        target,
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeOutCubic,
      );
    }
  }

  @override
  void dispose() {
    _currentIndexNotifier.dispose();
    _pageController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final hasReasonBadges = widget.suggestions.any(
      (item) =>
          item.reasons.isNotEmpty || item.rescuedIngredientNames.isNotEmpty,
    );
    final textScale = MediaQuery.textScalerOf(context).scale(1.0);
    final extraTextHeight = ((textScale - 1.0).clamp(0.0, 1.0)) * 68.h;
    final carouselHeight = (hasReasonBadges ? 348.h : 314.h) + extraTextHeight;

    return Column(
      children: [
        SizedBox(
          height: carouselHeight,
          child: PageView.builder(
            controller: _pageController,
            itemCount: widget.suggestions.length,
            onPageChanged: (index) => _currentIndexNotifier.value = index,
            itemBuilder: (context, index) {
              final item = widget.suggestions[index];
              final recipe = item.recipe;
              final isFav = widget.favoriteIds.contains(recipe.id);
              final heroTag = 'home_recipe_${recipe.id}';

              return AnimatedBuilder(
                animation: _pageController,
                child: RepaintBoundary(
                  child: RecipeOpenContainer(
                    recipe: recipe,
                    initialIsFavorite: isFav,
                    mealType: widget.selectedMealType,
                    showSidePairings: widget.showSidePairings,
                    heroTag: heroTag,
                    closedBuilder: (openContainer) => RecipeSuggestionCard(
                      title: recipe.nameAr,
                      matchPercent: item.matchPercent,
                      totalMinutes: recipe.totalTimeMin,
                      availableCount: item.availableCount,
                      totalIngredientsCount: item.totalRequiredCount,
                      missingCostEgp: item.missingCostEgp,
                      imageUrl: recipe.imageUrl,
                      heroTag: heroTag,
                      rescuedIngredientNames: item.rescuedIngredientNames,
                      reasons: item.reasons,
                      isFavorite: isFav,
                      onFavoriteTap: () => widget.onFavoriteTap(recipe.id),
                      onSkipTap: () => widget.onSkipTap(recipe),
                      onViewRecipeTap: openContainer,
                    ),
                  ),
                ),
                builder: (context, child) {
                  final page = _pageController.hasClients &&
                          _pageController.position.haveDimensions
                      ? (_pageController.page ??
                          _currentIndexNotifier.value.toDouble())
                      : _currentIndexNotifier.value.toDouble();
                  final distance = (page - index).abs().clamp(0.0, 1.0);
                  final scale = 1.0 - (distance * 0.10);
                  final opacity = 1.0 - (distance * 0.22);

                  return Transform.scale(
                    scale: scale,
                    child: Opacity(
                      opacity: opacity,
                      child: Padding(
                        padding: EdgeInsetsDirectional.symmetric(vertical: 8.h),
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(22.r),
                            boxShadow: [
                              BoxShadow(
                                color: AppColors.roastedEspresso.withValues(
                                  alpha: 0.10 * (1 - distance),
                                ),
                                blurRadius: 18 * (1 - distance),
                                offset: const Offset(0, 8),
                              ),
                            ],
                          ),
                          child: child,
                        ),
                      ),
                    ),
                  );
                },
              );
            },
          ),
        ),
        if (widget.suggestions.length > 1) ...[
          const AppSizedBox(height: 8),
          ValueListenableBuilder<int>(
            valueListenable: _currentIndexNotifier,
            builder: (context, currentIndex, _) {
              return Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: List.generate(widget.suggestions.length, (index) {
                  final isActive = index == currentIndex;
                  return AnimatedContainer(
                    duration: const Duration(milliseconds: 220),
                    curve: Curves.easeOutCubic,
                    margin: EdgeInsets.symmetric(horizontal: 3.w),
                    width: isActive ? 20.w : 7.w,
                    height: 7.h,
                    decoration: BoxDecoration(
                      color: isActive
                          ? AppColors.primary
                          : AppColors.outlineVariant.withValues(alpha: 0.6),
                      borderRadius: BorderRadius.circular(100.r),
                    ),
                  );
                }),
              );
            },
          ),
        ],
      ],
    );
  }
}
