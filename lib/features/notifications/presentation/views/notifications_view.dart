import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:go_router/go_router.dart';
import 'package:tadbirrah/core/localization/locale_keys.dart';
import 'package:tadbirrah/core/routing/app_router.dart';
import 'package:tadbirrah/core/routing/app_routes.dart';
import 'package:tadbirrah/core/services/get_it_service.dart';
import 'package:tadbirrah/core/services/notification_scheduler_service.dart';
import 'package:tadbirrah/core/theme/styles/app_text_styles.dart';
import 'package:tadbirrah/core/theme/styles/theme_extensions.dart';
import 'package:tadbirrah/core/widgets/app_sized_box.dart';
import 'package:tadbirrah/features/home/data/services/recommendation/recommendation_context.dart';
import 'package:tadbirrah/features/notifications/presentation/widgets/all_clear_banner.dart';
import 'package:tadbirrah/features/notifications/presentation/widgets/cooked_today_banner.dart';
import 'package:tadbirrah/features/notifications/presentation/widgets/daily_reminder_status_card.dart';
import 'package:tadbirrah/features/notifications/presentation/widgets/expirey_alert_tile.dart';
import 'package:tadbirrah/features/notifications/presentation/widgets/today_pick_card.dart';

class NotificationsView extends StatelessWidget {
  const NotificationsView({super.key});

  TimeOfDay _parseReminderTime(String raw) {
    final parts = raw.split(':');
    final hour = parts.isNotEmpty ? (int.tryParse(parts[0]) ?? 11) : 11;
    final minute = parts.length > 1 ? (int.tryParse(parts[1]) ?? 0) : 0;
    return TimeOfDay(hour: hour.clamp(0, 23), minute: minute.clamp(0, 59));
  }

  @override
  Widget build(BuildContext context) {
    final _ = context.locale;
    final scheduler = getIt<NotificationSchedulerService>();

    return Scaffold(
      backgroundColor: context.scaffoldBg,
      body: SafeArea(
        bottom: false,
        child: ValueListenableBuilder<NotificationCenterSnapshot>(
          valueListenable: scheduler.snapshotNotifier,
          builder: (context, snapshot, _) {
            final formattedTime =
                _parseReminderTime(snapshot.reminderTime).format(context);

            return SingleChildScrollView(
              padding: EdgeInsetsDirectional.fromSTEB(16.w, 12.h, 16.w, 32.h),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // 1. Calm Top Bar (matching ShoppingListView & MealHistoryView)
                  Row(
                    children: [
                      Material(
                        color: context.cardBg,
                        shape: CircleBorder(
                          side: BorderSide(color: context.cardBorder),
                        ),
                        child: InkWell(
                          onTap: () => Navigator.of(context).maybePop(),
                          customBorder: const CircleBorder(),
                          child: SizedBox(
                            width: 38.w,
                            height: 38.w,
                            child: Icon(
                              Icons.arrow_back_ios_new_rounded,
                              size: 16.sp,
                              color: context.textPrimary,
                            ),
                          ),
                        ),
                      ),
                      const AppSizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              LocaleKeys.notificationsCenterTitle.tr(),
                              style: AppTextStyles.semiBold20.copyWith(
                                color: context.textPrimary,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            Text(
                              LocaleKeys.notificationsCenterSubtitle.tr(),
                              style: AppTextStyles.regular12.copyWith(
                                color: context.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const AppSizedBox(height: 20),

                  // 2. Daily Reminder Status Card
                  DailyReminderStatusCard(
                    isEnabled: snapshot.notificationsEnabled,
                    formattedTime: formattedTime,
                    onManageTap: () {
                      Navigator.of(context).pop();
                      context.go(AppRoutes.family);
                    },
                  ),
                  const AppSizedBox(height: 20),

                  // 3. Expiring Pantry Alerts & Expired Items (separated clearly)
                  if (snapshot.expiryAlerts.isNotEmpty) ...[
                    Builder(
                      builder: (context) {
                        final expiringSoonAlerts = snapshot.expiryAlerts
                            .where((a) => !a.item.isExpired)
                            .toList();
                        final expiredAlerts = snapshot.expiryAlerts
                            .where((a) => a.item.isExpired)
                            .toList();

                        Widget buildAlertTile(ExpiryRescueAlert alert) {
                          return Padding(
                            padding: EdgeInsetsDirectional.only(bottom: 10.h),
                            child: Dismissible(
                              key: ValueKey(
                                'expiry_${alert.item.id}_${alert.item.expiryDate?.toIso8601String()}',
                              ),
                              direction: DismissDirection.endToStart,
                              onDismissed: (_) =>
                                  scheduler.dismissExpiryAlert(alert.item),
                              background: Container(
                                alignment: AlignmentDirectional.centerEnd,
                                padding: EdgeInsetsDirectional.only(end: 20.w),
                                decoration: BoxDecoration(
                                  color: context.oliveBadgeBg,
                                  borderRadius: BorderRadius.circular(18.r),
                                ),
                                child: Icon(
                                  Icons.done_rounded,
                                  size: 22.sp,
                                  color: context.oliveBadgeText,
                                ),
                              ),
                              child: ExpiryAlertTile(
                                alert: alert,
                                cookedToday: snapshot.hasCookedLunchToday,
                                onDismiss: () =>
                                    scheduler.dismissExpiryAlert(alert.item),
                                onTap: () {
                                  final cookedLunchToday =
                                      snapshot.hasCookedLunchToday;
                                  final isPostLunchToday = cookedLunchToday &&
                                      !alert.item.isExpired &&
                                      alert.item.isExpiringToday;
                                  final rescue = alert.rescueRecipe;
                                  if (!alert.item.isExpired &&
                                      !isPostLunchToday &&
                                      rescue != null) {
                                    context.push(
                                      AppRoutes.recipeDetails,
                                      extra: rescue.recipe,
                                    );
                                  } else {
                                    Navigator.of(context).pop();
                                    context.go(AppRoutes.kitchen);
                                  }
                                },
                              ),
                            ),
                          );
                        }

                        var dismissAllShown = false;
                        Widget buildHeader(String title) {
                          final showClearAll = !dismissAllShown;
                          dismissAllShown = true;
                          return Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                title,
                                style: AppTextStyles.semiBold16.copyWith(
                                  color: context.textPrimary,
                                ),
                              ),
                              if (showClearAll)
                                TextButton(
                                  onPressed: scheduler.dismissAllExpiryAlerts,
                                  style: TextButton.styleFrom(
                                    foregroundColor: context.textSecondary,
                                    padding: EdgeInsetsDirectional.symmetric(
                                      horizontal: 8.w,
                                      vertical: 4.h,
                                    ),
                                    minimumSize: Size.zero,
                                    tapTargetSize:
                                        MaterialTapTargetSize.shrinkWrap,
                                  ),
                                  child: Text(
                                    LocaleKeys.notificationsDismissAll.tr(),
                                    style: AppTextStyles.semiBold12.copyWith(
                                      color: context.textSecondary,
                                    ),
                                  ),
                                ),
                            ],
                          );
                        }

                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            if (expiringSoonAlerts.isNotEmpty) ...[
                              buildHeader(
                                LocaleKeys.notificationsExpirySectionTitle.tr(
                                  namedArgs: {
                                    'count': '${expiringSoonAlerts.length}',
                                  },
                                ),
                              ),
                              const AppSizedBox(height: 10),
                              ...expiringSoonAlerts.map(buildAlertTile),
                            ],
                            if (expiredAlerts.isNotEmpty) ...[
                              if (expiringSoonAlerts.isNotEmpty)
                                const AppSizedBox(height: 10),
                              buildHeader(
                                LocaleKeys.notificationsExpiredSectionTitle.tr(
                                  namedArgs: {
                                    'count': '${expiredAlerts.length}',
                                  },
                                ),
                              ),
                              const AppSizedBox(height: 10),
                              ...expiredAlerts.map(buildAlertTile),
                            ],
                          ],
                        );
                      },
                    ),
                  ] else if (snapshot.leftoverExpiringTodayItems.isEmpty) ...[
                    const AllClearBanner(),
                  ],

                  // 4. Today's Logged Meals Banner (breakfast / lunch / dinner / side)
                  if (snapshot.cookedTodayMeals.isNotEmpty) ...[
                    const AppSizedBox(height: 20),
                    CookedTodayBanner(
                      cookedMeals: snapshot.cookedTodayMeals,
                      leftoverExpiringItems:
                          snapshot.leftoverExpiringTodayItems,
                      onOpenKitchenTap: () {
                        Navigator.of(context).pop();
                        context.go(AppRoutes.kitchen);
                      },
                    ),
                  ],

                  // 5. Today's Lunch Top Pick (stays visible until LUNCH is cooked!)
                  if (!snapshot.hasCookedLunchToday &&
                      snapshot.todayTopPick != null) ...[
                    const AppSizedBox(height: 20),
                    Text(
                      LocaleKeys.notificationsTodayPickTitle.tr(),
                      style: AppTextStyles.semiBold16.copyWith(
                        color: context.textPrimary,
                      ),
                    ),
                    const AppSizedBox(height: 10),
                    TodayPickCard(
                      recommendation: snapshot.todayTopPick!,
                      onTap: () {
                        context.push(
                          AppRoutes.recipeDetails,
                          extra: RecipeDetailsArgs(
                            recipe: snapshot.todayTopPick!.recipe,
                            mealType: MealType.lunch,
                          ),
                        );
                      },
                    ),
                  ],
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}
