import 'package:easy_localization/easy_localization.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_native_splash/flutter_native_splash.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:tadbirrah/core/api/api_endpoints.dart';
import 'package:tadbirrah/core/routing/app_routes.dart';
import 'package:tadbirrah/core/services/household_setup_service.dart';
import 'package:tadbirrah/core/services/local_notification_service.dart';
import 'package:tadbirrah/core/services/logged_in_service.dart';
import 'package:tadbirrah/core/services/notification_navigation_handler.dart';
import 'package:tadbirrah/core/services/onboarding_service.dart';
import 'package:tadbirrah/core/services/push_notification_service.dart';
import 'package:tadbirrah/core/services/sync_service.dart';
import 'package:tadbirrah/core/theme/theme_cubit.dart';
import 'package:tadbirrah/firebase_options.dart';
import 'core/cache/cache_helper.dart';
import 'core/routing/app_router.dart';
import 'core/services/get_it_service.dart';
import 'core/theme/themes/app_themes.dart';
import 'core/utils/app_strings.dart';

void main() async {
  final widgetsBinding = WidgetsFlutterBinding.ensureInitialized();
  await EasyLocalization.ensureInitialized();
  FlutterNativeSplash.preserve(widgetsBinding: widgetsBinding);

  // Initialize Firebase
  await Firebase.initializeApp(
    options: DefaultFirebaseOptions.currentPlatform,
  );
  // Set up Firebase Messaging background handler
  FirebaseMessaging.onBackgroundMessage(firebaseMessagingBackgroundHandler);

  // Initialize SharedPreferences CacheHelper
  await CacheHelper.init();

  // Setup Dependency Injection (GetIt)
  await setupGetIt();

  // Initialize Local Notification Service
  await getIt<LocalNotificationService>().init();

  // Initialize .env
  await dotenv.load(fileName: ".env");

  // Initalize Supabase through get_it service
  await Supabase.initialize(
    url: ApiEndpoints.supabaseUrl,
    publishableKey:
        ApiKeys.supabasePublishableKey ?? 'YOUR_SUPABASE_PUBLISHABLE_KEY',
  );

  // Initialize Push Notification Service after Supabase so token sync works immediately
  try {
    await getIt<PushNotificationService>().init();
  } catch (e) {
    debugPrint('PushNotificationService init skipped: $e');
  }

  // Start offline-to-online sync listener
  getIt<SyncService>().startListening();
  // Determine the initial route based on onboarding, auth, and household setup status
  final initialLocation = await _getInitialLocation();
  AppRouter.init(initialLocation);

  // Wire notification tap handling (Foreground + Background) after AppRouter init
  final localNotifications = getIt<LocalNotificationService>();
  localNotifications.onNotificationTap =
      NotificationNavigationHandler.handlePayload;

  // Handle app launch from a notification while terminated
  final initialPayload = await localNotifications.getInitialPayload() ??
      await getIt<PushNotificationService>().getInitialPayload();

  // Remove the splash screen after initialization
  FlutterNativeSplash.remove();
  runApp(EasyLocalization(
      supportedLocales: const [Locale('ar'), Locale('en')],
      startLocale: const Locale('ar'),
      path: 'assets/localization',
      fallbackLocale: const Locale('ar'),
      saveLocale: true,
      child: const TadbirrahApp()));

  if (initialPayload != null && initialLocation == AppRoutes.home) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      NotificationNavigationHandler.handlePayload(initialPayload);
    });
  }
}

class TadbirrahApp extends StatelessWidget {
  const TadbirrahApp({super.key});

  @override
  Widget build(BuildContext context) {
    return ScreenUtilInit(
      designSize: const Size(375, 812),
      minTextAdapt: true,
      splitScreenMode: true,
      builder: (ctx, child) {
        return BlocProvider(
          create: (context) => getIt<ThemeCubit>(),
          child: BlocBuilder<ThemeCubit, ThemeMode>(
            builder: (context, state) {
              return MaterialApp.router(
                localizationsDelegates: context.localizationDelegates,
                supportedLocales: context.supportedLocales,
                locale: context.locale,
                title: AppStrings.appName,
                debugShowCheckedModeBanner: false,
                theme: AppThemes.light,
                darkTheme: AppThemes.dark,
                themeMode: state,
                routerConfig: AppRouter.router,
              );
            },
          ),
        );
      },
    );
  }
}

Future<String> _getInitialLocation() async {
  // 1. Onboarding
  final isOnboardingDone = getIt<OnboardingService>().isOnboardingCompleted();
  if (!isOnboardingDone) {
    return AppRoutes.onboarding;
  }

  // 2. Auth
  final isLoggedIn = getIt<LoggedInService>().isLoggedIn();
  if (!isLoggedIn) {
    return AppRoutes.auth;
  }

  // 3. Household Setup
  final isHouseholdSetupDone =
      await getIt<HouseholdSetupService>().isHouseholdSetupScreenSeen();
  if (!isHouseholdSetupDone) {
    return AppRoutes.householdSetup;
  }

  // 4. كله تمام -> Home
  return AppRoutes.home;
}
