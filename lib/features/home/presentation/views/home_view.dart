import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:go_router/go_router.dart';
import 'package:tadbirrah/core/functions/animated_snack_bar.dart';
import 'package:tadbirrah/core/localization/locale_keys.dart';
import 'package:tadbirrah/core/routing/app_routes.dart';
import 'package:tadbirrah/core/theme/styles/app_text_styles.dart';
import 'package:tadbirrah/core/theme/styles/theme_extensions.dart';
import 'package:tadbirrah/core/widgets/app_offline_widget.dart';
import 'package:tadbirrah/core/widgets/app_shimmer.dart';
import 'package:tadbirrah/core/widgets/app_sized_box.dart';
import 'package:tadbirrah/core/widgets/family_top_bar.dart';
import 'package:tadbirrah/features/home/data/services/recommendation/recommendation_context.dart';
import 'package:tadbirrah/features/home/presentation/manager/cubit/home_cubit.dart';
import 'package:tadbirrah/features/home/presentation/widgets/edit_budget_bottom_sheet.dart';
import 'package:tadbirrah/features/home/presentation/widgets/home_budget_card.dart';
import 'package:tadbirrah/features/home/presentation/widgets/home_kitchen_preview_card.dart';
import 'package:tadbirrah/features/home/presentation/widgets/home_meal_type_bar.dart';
import 'package:tadbirrah/features/home/presentation/widgets/home_mood_selector_bar.dart';
import 'package:tadbirrah/features/home/presentation/widgets/home_quick_actions_row.dart';
import 'package:tadbirrah/features/home/presentation/widgets/home_recipes_carousel.dart';
import 'package:tadbirrah/features/home/presentation/widgets/refresh_suggestions_card.dart';

class HomeView extends StatelessWidget {
  const HomeView({super.key});

  String _suggestionsTitleFor(MealType mealType) {
    switch (mealType) {
      case MealType.breakfast:
        return LocaleKeys.homeSuggestionsBreakfast.tr();
      case MealType.lunch:
        return LocaleKeys.homeSuggestionsLunch.tr();
      case MealType.dinner:
        return LocaleKeys.homeSuggestionsDinner.tr();
      case MealType.side:
        return LocaleKeys.homeSuggestionsSide.tr();
    }
  }

  @override
  Widget build(BuildContext context) {
    final _ = context.locale;
    final cubit = context.read<HomeCubit>();

    return _HomeDayRolloverWatcher(
      onResume: cubit.refreshIfDayChanged,
      child: Scaffold(
        body: SafeArea(
          bottom: false,
          child: BlocConsumer<HomeCubit, HomeState>(
            listenWhen: (prev, curr) =>
                curr.errorMessage != null &&
                prev.errorMessage != curr.errorMessage &&
                curr.recommendedRecipes.isNotEmpty,
            listener: (context, state) {
              if (state.errorMessage != null) {
                AppSnackBar.showError(context, message: state.errorMessage!);
              }
            },
            builder: (context, state) {
              final suggestions = state.visibleSuggestions;
              final isOfflineFailure =
                  state.status == HomeStatus.failure && suggestions.isEmpty;

              return RefreshIndicator(
                onRefresh: cubit.loadHomeData,
                child: SingleChildScrollView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: EdgeInsetsDirectional.only(top: 14.h, bottom: 120.h),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // 1. Shared Top Bar
                      Padding(
                        padding:
                            EdgeInsetsDirectional.symmetric(horizontal: 16.w),
                        child: FamilyTopBar(familyName: state.familyName),
                      ),

                      if (isOfflineFailure)
                        Padding(
                          padding: EdgeInsetsDirectional.symmetric(
                            horizontal: 16.w,
                          ),
                          child: AppOfflineWidget(
                            subtitle: LocaleKeys.homeOfflineSubtitle.tr(),
                            onRetry: cubit.loadHomeData,
                            secondaryActionLabel:
                                LocaleKeys.familyOpenKitchenOffline.tr(),
                            onSecondaryAction: () =>
                                context.go(AppRoutes.kitchen),
                          ),
                        )
                      else ...[
                        // Budget Card + Today's Suggestions Header
                        Padding(
                          padding: EdgeInsetsDirectional.symmetric(
                            horizontal: 16.w,
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              const AppSizedBox(height: 16),
                              HomeBudgetCard(
                                dailyBudget: state.effectiveBudget,
                                familySize: state.familySize,
                                onEditBudgetTap: () =>
                                    EditBudgetBottomSheet.show(
                                  context,
                                  currentBudget: state.effectiveBudget,
                                  onBudgetSelected: cubit.updateDailyBudget,
                                ),
                              ),
                              const AppSizedBox(height: 20),

                              // 2. Today's Suggestions Header
                              Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  Text(
                                    _suggestionsTitleFor(
                                      state.selectedMealType,
                                    ),
                                    style: AppTextStyles.semiBold20.copyWith(
                                      color: context.textPrimary,
                                    ),
                                  ),
                                  Container(
                                    padding: EdgeInsetsDirectional.symmetric(
                                      horizontal: 10.w,
                                      vertical: 5.h,
                                    ),
                                    decoration: BoxDecoration(
                                      color: context.oliveBadgeBg,
                                      borderRadius:
                                          BorderRadius.circular(100.r),
                                    ),
                                    child: Text(
                                      LocaleKeys.homeSuitableRecipesCount.tr(
                                        namedArgs: {
                                          'count':
                                              '${state.recommendedRecipes.length}',
                                        },
                                      ),
                                      style: AppTextStyles.semiBold12.copyWith(
                                        color: context.oliveBadgeText,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                        const AppSizedBox(height: 12),

                        // Meal-Time Selector (Breakfast / Lunch / Dinner / Side)
                        HomeMealTypeBar(
                          selectedMealType: state.selectedMealType,
                          onMealTypeSelected: cubit.selectMealType,
                        ),
                        const AppSizedBox(height: 10),

                        // Mood Selector Chips (0ms local re-ranking)
                        HomeMoodSelectorBar(
                          selectedMood: state.selectedMood,
                          onMoodSelected: cubit.selectMood,
                        ),
                        const AppSizedBox(height: 10),

                        // 3. Horizontal Recipe Suggestions Carousel
                        if (state.status == HomeStatus.loading &&
                            suggestions.isEmpty)
                          Padding(
                            padding: EdgeInsetsDirectional.symmetric(
                              horizontal: 24.w,
                            ),
                            child: const RecipeCardSkeleton(imageHeight: 150),
                          )
                        else if (suggestions.isEmpty)
                          Padding(
                            padding: EdgeInsetsDirectional.symmetric(
                              horizontal: 20.w,
                              vertical: 32.h,
                            ),
                            child: Text(
                              LocaleKeys.homeNoSuggestions.tr(),
                              textAlign: TextAlign.center,
                              style: AppTextStyles.semiBold14.copyWith(
                                color: context.textSecondary,
                              ),
                            ),
                          )
                        else
                          HomeRecipesCarousel(
                            suggestions: suggestions,
                            favoriteIds: state.favoriteRecipeIds,
                            selectedMealType: state.selectedMealType,
                            showSidePairings:
                                state.selectedMealType == MealType.lunch,
                            onFavoriteTap: cubit.toggleFavorite,
                            onSkipTap: (recipe) {
                              cubit.skipRecipe(recipe.id);
                              AppSnackBar.showUndo(
                                context,
                                message: LocaleKeys.homeSkippedSnackbar.tr(
                                  namedArgs: {'name': recipe.nameAr},
                                ),
                                actionLabel: LocaleKeys.homeUndoAction.tr(),
                                onUndo: () => cubit.undoSkipRecipe(recipe.id),
                              );
                            },
                          ),
                        const AppSizedBox(height: 16),

                        // 4. Shuffle Suggestions + Kitchen Preview + Quick Actions
                        Padding(
                          padding: EdgeInsetsDirectional.symmetric(
                            horizontal: 16.w,
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              RefreshSuggestionsCard(
                                onTap: cubit.shuffleSuggestions,
                              ),
                              const AppSizedBox(height: 16),
                              HomeKitchenPreviewCard(
                                totalPantryItems:
                                    state.usablePantryItems.length,
                                previewItems: state.previewPantryLabels,
                                onOpenKitchenTap: () =>
                                    context.go(AppRoutes.kitchen),
                              ),
                              const AppSizedBox(height: 16),
                              HomeQuickActionsRow(
                                familySize: state.familySize,
                                votingReadyCount: suggestions.length,
                                weeklyMealsCount: state.weeklyMealsCount,
                                onMealHistoryTap: () =>
                                    context.push(AppRoutes.mealHistory),
                                onFamilyVotingTap: () => context.go(
                                  '${AppRoutes.family}?tab=voting&t=${DateTime.now().millisecondsSinceEpoch}',
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

class _HomeDayRolloverWatcher extends StatefulWidget {
  const _HomeDayRolloverWatcher({
    required this.onResume,
    required this.child,
  });

  final VoidCallback onResume;
  final Widget child;

  @override
  State<_HomeDayRolloverWatcher> createState() =>
      _HomeDayRolloverWatcherState();
}

class _HomeDayRolloverWatcherState extends State<_HomeDayRolloverWatcher> {
  late final AppLifecycleListener _lifecycleListener;

  @override
  void initState() {
    super.initState();
    _lifecycleListener = AppLifecycleListener(onResume: widget.onResume);
  }

  @override
  void dispose() {
    _lifecycleListener.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
