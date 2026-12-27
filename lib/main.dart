import 'dart:async';
import 'dart:io';
import 'package:clarity_flutter/clarity_flutter.dart';
import 'package:dummy/utils/theme/theme.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter/services.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'core/services/firebase_options.dart';
import 'core/localization/app_language.dart';
import 'core/localization/app_localizations.dart';
import 'core/localization/locale_provider.dart';
import 'core/services/analytics_service.dart';
import 'core/services/remote_config_service.dart';
import 'core/utils/app_path_provider.dart';
import 'core/services/runtime_font_service.dart';
import 'features/premium/data/premium_cache_service.dart';
import 'features/premium/presentation/providers/premium_provider.dart';
import 'features/premium/data/store_region_service.dart';
import 'features/premium/data/timed_unlock_service.dart';
import 'core/services/stabilizer_prefs.dart';
import 'core/services/stylus_prefs.dart';
import 'features/projects/data/project_repository.dart';
import 'features/templates/data/tutorial_access_service.dart';
import 'features/splash/presentation/screens/splash_screen.dart';
import 'package_code/src/paint_contents/paper_tooth.dart';
import 'services/addHelper/ad_maniget.dart';
import 'utils/theme/customThems/app_bar_theme.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    );
  } catch (e) {
    debugPrint(
      'Firebase.initializeApp with options failed: $e, attempting native fallback...',
    );
    try {
      await Firebase.initializeApp();
    } catch (e2) {
      debugPrint('Firebase.initializeApp native fallback error: $e2');
    }
  }

  // Crashlytics: native crashes and ANRs (Android 11+) are reported by the
  // SDK automatically; Dart errors are sent from the handlers below.
  // Debug builds never upload, so testing doesn't pollute the dashboard.
  final FirebaseCrashlytics? crashlytics = _crashlyticsOrNull();
  if (crashlytics != null) {
    unawaited(
      crashlytics
          .setCrashlyticsCollectionEnabled(!kDebugMode)
          .catchError((Object e) => debugPrint('Crashlytics setup failed: $e')),
    );
  }

  await LanguageService.loadSavedLocale();
  await PremiumCacheService.loadCachedIsPro();
  AdManager.isProUser = PremiumCacheService.cachedIsPro;
  TutorialAccessService.instance.setPro(PremiumCacheService.cachedIsPro);
  unawaited(TutorialAccessService.instance.load());
  unawaited(StoreRegionService.instance.load());
  unawaited(TimedUnlockService.instance.load());
  RuntimeFontService.instance.init();
  // Start fetching Remote Config but DON'T block launch on the network (this
  // used to hold a blank screen for up to 4s). The splash screen waits for
  // it (bounded) and then initializes the right ad SDK (AdMob / Yandex).
  unawaited(RemoteConfigService.instance.init());
  // Free storage left by exports/imports that were interrupted earlier.
  unawaited(AppPathProvider.cleanStaleTempWorkDirs());
  // Restore the user's brush stabilizer setting (tiny file, non-blocking).
  unawaited(StabilizerPrefs.load());
  unawaited(StylusPrefs.load());
  AnalyticsService.instance.syncDefaultUserProperties(
    languageCode: LanguageService.currentLocale.languageCode,
    themeMode: 'light',
  );

  await SystemChrome.setPreferredOrientations([
    DeviceOrientation.portraitUp,
    DeviceOrientation.portraitDown,
  ]);

  SystemChrome.setSystemUIOverlayStyle(
    CustomAppBarTheme.lightSystemUiOverlayStyle,
  );

  // Report errors but NEVER kill the app. This used to call exit(1) in
  // release builds, so any reported error — an image that failed to load,
  // an exception in one button's handler, a build error in one widget —
  // instantly closed the whole app and lost unsaved work.
  FlutterError.onError = (FlutterErrorDetails details) {
    FlutterError.dumpErrorToConsole(details);
    _reportNonFatalError(details.exception, details.stack, details.library);
    // Non-fatal: the app keeps running (see above).
    crashlytics?.recordFlutterError(details).catchError((Object _) {});
  };
  // Uncaught errors outside the widget tree (async gaps, timers, plugins).
  PlatformDispatcher.instance.onError = (Object error, StackTrace stack) {
    debugPrint('Uncaught async error: $error\n$stack');
    _reportNonFatalError(error, stack, 'async');
    crashlytics
        ?.recordError(error, stack, reason: 'uncaught async error')
        .catchError((Object _) {});
    return true; // handled: keep running
  };

  final String clarityProjectId = (!kIsWeb && Platform.isAndroid)
      ? "z1h0d12027"
      : "yzh1itpfc3";

  final config = ClarityConfig(
    projectId: clarityProjectId,
    logLevel: LogLevel
        .None, // Note: Use "LogLevel.Verbose" value while testing to debug initialization issues.
  );

  runApp(
    ProviderScope(
      child: ClarityWidget(
        app: MyApp(repository: ProjectRepository()),
        clarityConfig: config,
      ),
    ),
  );

  // Build the pencil paper texture on a background isolate right away, so
  // it is ready long before the first pencil stroke.
  PaperTooth.warmUp();
}

int _reportedErrorCount = 0;
const int _maxReportedErrorsPerSession = 20;

/// Crashlytics, or null when Firebase failed to start (the app must keep
/// working without it).
FirebaseCrashlytics? _crashlyticsOrNull() {
  try {
    if (Firebase.apps.isEmpty) return null;
    return FirebaseCrashlytics.instance;
  } catch (e) {
    debugPrint('Crashlytics unavailable: $e');
    return null;
  }
}

/// Sends a short, privacy-safe summary of an error to Firebase Analytics as
/// an `app_error` event (full reports go to Crashlytics). Capped per session
/// so a per-frame error can't flood analytics.
void _reportNonFatalError(Object error, StackTrace? stack, String? source) {
  if (_reportedErrorCount >= _maxReportedErrorsPerSession) return;
  _reportedErrorCount++;
  String clip(String s) => s.length <= 100 ? s : s.substring(0, 100);
  final String firstFrame = (stack?.toString().split('\n').firstWhere(
            (String l) => l.contains('package:dummy/'),
            orElse: () => '',
          ) ??
          '')
      .trim();
  AnalyticsService.instance.logEvent(
    name: 'app_error',
    parameters: <String, Object>{
      'source': clip(source ?? 'unknown'),
      'type': clip(error.runtimeType.toString()),
      'message': clip(error.toString()),
      if (firstFrame.isNotEmpty) 'location': clip(firstFrame),
    },
  );
}

final RouteObserver<ModalRoute<void>> routeObserver =
    RouteObserver<ModalRoute<void>>();

class MyApp extends ConsumerWidget {
  final ProjectRepository repository;
  const MyApp({super.key, required this.repository});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final currentLocale = ref.watch(localeProvider);
    final isPro = ref.watch(premiumProvider.select((s) => s.isPro));
    AdManager.isProUser = isPro;
    TutorialAccessService.instance.setPro(isPro);

    return MaterialApp(
      title: 'Clipax',
      locale: currentLocale,
      supportedLocales: AppLocalizations.supportedLocales,
      localeResolutionCallback: (deviceLocale, supportedLocales) {
        if (AppLanguage.isSupported(currentLocale.languageCode)) {
          return currentLocale;
        }
        return AppLanguage.resolveLocale(deviceLocale);
      },
      localizationsDelegates: const [
        AppLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      theme: AppTheme.lightTheme,
      darkTheme: AppTheme.darkTheme,
      navigatorKey: NavigationService.navigatorKey,
      navigatorObservers: [routeObserver, AnalyticsService.instance.observer],
      themeMode: ThemeMode.light,
      debugShowCheckedModeBanner: false,
      builder: (context, child) {
        final isDark = Theme.of(context).brightness == Brightness.dark;
        return AnnotatedRegion<SystemUiOverlayStyle>(
          value: isDark
              ? CustomAppBarTheme.darkSystemUiOverlayStyle
              : CustomAppBarTheme.lightSystemUiOverlayStyle,
          child: child ?? const SizedBox.shrink(),
        );
      },
      home: SplashScreen(repository: repository),
    );
  }
}

class NavigationService {
  static GlobalKey<NavigatorState> navigatorKey = GlobalKey<NavigatorState>();
}
