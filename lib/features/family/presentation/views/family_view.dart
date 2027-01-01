import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:go_router/go_router.dart';
import 'package:tadbirrah/core/functions/animated_snack_bar.dart';
import 'package:tadbirrah/core/localization/locale_keys.dart';
import 'package:tadbirrah/core/routing/app_router.dart';
import 'package:tadbirrah/core/routing/app_routes.dart';
import 'package:tadbirrah/core/shared/household/cubit/household_cubit.dart';
import 'package:tadbirrah/core/shared/household/data/models/household_model.dart';
import 'package:tadbirrah/core/widgets/app_offline_widget.dart';
import 'package:tadbirrah/core/widgets/app_sized_box.dart';
import 'package:tadbirrah/features/family/presentation/manager/cubit/family_cubit.dart';
import 'package:tadbirrah/features/family/presentation/widgets/family_header_section.dart';
import 'package:tadbirrah/features/family/presentation/widgets/family_loading_skilltone.dart';
import 'package:tadbirrah/features/family/presentation/widgets/family_profile_tab_content.dart';
import 'package:tadbirrah/features/family/presentation/widgets/family_voting_empty_state.dart';
import 'package:tadbirrah/features/family/presentation/widgets/family_voting_section.dart';
import 'package:tadbirrah/features/family/presentation/widgets/family_voting_winner_dialog.dart';

class FamilyView extends StatefulWidget {
  const FamilyView({
    super.key,
    this.openVotingTab = false,
    this.votingRequestId,
  });

  final bool openVotingTab;
  final String? votingRequestId;

  static const List<String> _allCategories = [
    'اقتصادي',
    'فراخ',
    'طواجن',
    'سريع',
    'لحوم',
    'شعبي',
  ];

  @override
  State<FamilyView> createState() => _FamilyViewState();
}

class _FamilyViewState extends State<FamilyView> {
  @override
  void initState() {
    super.initState();
    if (widget.openVotingTab) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          context.read<FamilyCubit>().selectTab(true);
        }
      });
    }
  }

  @override
  void didUpdateWidget(covariant FamilyView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.openVotingTab &&
        (widget.votingRequestId != oldWidget.votingRequestId ||
            !oldWidget.openVotingTab)) {
      context.read<FamilyCubit>().selectTab(true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final _ = context.locale;
    final familyCubit = context.read<FamilyCubit>();
    final householdCubit = context.read<HouseholdCubit>();

    return BlocListener<FamilyCubit, FamilyState>(
      listenWhen: (prev, curr) =>
          curr.isLoggedOut != prev.isLoggedOut ||
          (curr.winnerResult != null &&
              curr.winnerResult != prev.winnerResult) ||
          (curr.feedbackMessage != null &&
              curr.feedbackMessage != prev.feedbackMessage) ||
          (curr.errorMessage != null && curr.errorMessage != prev.errorMessage),
      listener: (context, state) {
        if (state.isLoggedOut) {
          context.go(AppRoutes.auth);
          return;
        }
        if (state.winnerResult != null) {
          final result = state.winnerResult!;
          familyCubit.clearWinnerResult();
          FamilyVotingWinnerDialog.show(
            context,
            result: result,
            onOpenRecipe: () => context.push(
              AppRoutes.recipeDetails,
              extra: RecipeDetailsArgs(
                recipe: result.winner.recipe,
                mealType: familyCubit.activeVotingMealType,
              ),
            ),
            onResetVoting: familyCubit.resetVotes,
          );
          return;
        }
        if (state.feedbackMessage != null) {
          AppSnackBar.showSuccess(context, message: state.feedbackMessage!);
        } else if (state.errorMessage != null) {
          AppSnackBar.showError(context, message: state.errorMessage!);
        }
      },
      child: Scaffold(
        body: SafeArea(
          bottom: false,
          child: RefreshIndicator(
            onRefresh: () async {
              await Future.wait([
                householdCubit.loadHousehold(),
                familyCubit.loadFamilyData(),
              ]);
            },
            child: SingleChildScrollView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: EdgeInsetsDirectional.fromSTEB(16.w, 14.h, 16.w, 120.h),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  BlocBuilder<HouseholdCubit, HouseholdState>(
                    buildWhen: (prev, curr) =>
                        prev.household?.name != curr.household?.name ||
                        prev.household?.familySize !=
                            curr.household?.familySize,
                    builder: (context, householdState) {
                      final household = householdState.household ??
                          const HouseholdModel(id: '');
                      return BlocBuilder<FamilyCubit, FamilyState>(
                        buildWhen: (prev, curr) =>
                            prev.isVotingTab != curr.isVotingTab ||
                            prev.totalVotes != curr.totalVotes,
                        builder: (context, familyState) {
                          return FamilyHeaderSection(
                            familyName: household.name,
                            isVotingTab: familyState.isVotingTab,
                            votedCount: familyState.totalVotes,
                            totalVoters: household.familySize,
                            onTabChanged: familyCubit.selectTab,
                          );
                        },
                      );
                    },
                  ),
                  const AppSizedBox(height: 16),
                  BlocBuilder<FamilyCubit, FamilyState>(
                    buildWhen: (prev, curr) =>
                        prev.status != curr.status ||
                        prev.isVotingTab != curr.isVotingTab ||
                        prev.candidates != curr.candidates ||
                        prev.canShuffleCandidates !=
                            curr.canShuffleCandidates ||
                        prev.allIngredients != curr.allIngredients ||
                        prev.isArabic != curr.isArabic ||
                        prev.isLightTheme != curr.isLightTheme,
                    builder: (context, familyState) {
                      if (familyState.isVotingTab &&
                          familyState.status == FamilyStatus.loading &&
                          familyState.candidates.isEmpty) {
                        return const FamilyLoadingSkeleton();
                      }

                      if (familyState.status == FamilyStatus.failure &&
                          familyState.candidates.isEmpty &&
                          familyState.isVotingTab) {
                        return AppOfflineWidget(
                          subtitle: LocaleKeys.familyOfflineSubtitle.tr(),
                          onRetry: familyCubit.loadFamilyData,
                          secondaryActionLabel:
                              LocaleKeys.familyOpenKitchenOffline.tr(),
                          onSecondaryAction: () =>
                              context.go(AppRoutes.kitchen),
                        );
                      }

                      return BlocBuilder<HouseholdCubit, HouseholdState>(
                        builder: (context, householdState) {
                          final household = householdState.household ??
                              const HouseholdModel(id: '');

                          return AnimatedSwitcher(
                            duration: const Duration(milliseconds: 260),
                            switchInCurve: Curves.easeOut,
                            switchOutCurve: Curves.easeIn,
                            transitionBuilder: (child, animation) =>
                                FadeTransition(
                              opacity: animation,
                              child: child,
                            ),
                            child: familyState.isVotingTab
                                ? (familyState.candidates.isEmpty
                                    ? FamilyVotingEmptyState(
                                        key: const ValueKey(
                                            'family_voting_empty'),
                                        onRefreshTap:
                                            familyCubit.loadFamilyData,
                                      )
                                    : FamilyVotingSection(
                                        key:
                                            const ValueKey('family_voting_tab'),
                                        candidates: familyState.candidates,
                                        totalVoters: household.familySize,
                                        memberNames: household.memberNames,
                                        onVoteTap: (id) => familyCubit.castVote(
                                          id,
                                          familySize: household.familySize,
                                          memberNames: household.memberNames,
                                        ),
                                        onConfirmWinnerTap:
                                            familyCubit.confirmWinner,
                                        onResetTap: familyCubit.resetVotes,
                                        canShuffle:
                                            familyState.canShuffleCandidates,
                                        onShuffleTap:
                                            familyCubit.shuffleCandidates,
                                      ))
                                : FamilyProfileTabContent(
                                    key: const ValueKey('family_profile_tab'),
                                    household: household,
                                    familyState: familyState,
                                    allCategories: FamilyView._allCategories,
                                  ),
                          );
                        },
                      );
                    },
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
