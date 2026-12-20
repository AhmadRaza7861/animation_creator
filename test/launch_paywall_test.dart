import 'package:dummy/core/localization/app_localizations.dart';
import 'package:dummy/core/services/remote_config_service.dart';
import 'package:dummy/features/premium/data/premium_cache_service.dart';
import 'package:dummy/features/premium/data/store_region_service.dart';
import 'package:dummy/features/premium/presentation/screens/premium_screen.dart';
import 'package:dummy/features/premium/presentation/widgets/launch_paywall.dart';
import 'package:dummy/features/projects/data/project_repository.dart';
import 'package:dummy/features/projects/presentation/screens/projects_screen.dart';
import 'package:dummy/features/templates/data/tutorial_access_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

/// Pro screen shown once per launch after the splash / onboarding.
/// iOS free users only; never Pro, never Russian, Remote Config switchable.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final access = TutorialAccessService.instance;

  setUp(() {
    TutorialAccessService.debugPlatformLocksOverride = true; // act as iOS
    access.resetForTest();
    StoreRegionService.instance.resetForTest(storeCountry: 'USA');
    PremiumCacheService.setMemoryCacheForTest(false);
    RemoteConfigService.instance.setTestValues(
      isShowAds: false,
      launchPaywallEnabled: true,
    );
    LaunchPaywall.resetForTest();
  });

  tearDown(() {
    TutorialAccessService.debugPlatformLocksOverride = null;
    access.resetForTest();
    StoreRegionService.instance.resetForTest();
    PremiumCacheService.setMemoryCacheForTest(false);
    RemoteConfigService.instance.resetTestValues();
    LaunchPaywall.resetForTest();
  });

  group('LaunchPaywall.shouldShow', () {
    test('free non-Russian iOS user: yes', () {
      expect(LaunchPaywall.shouldShow, isTrue);
    });
    test('never on Android', () {
      TutorialAccessService.debugPlatformLocksOverride = false;
      expect(LaunchPaywall.shouldShow, isFalse);
    });
    test('never for Pro users (live status)', () {
      access.resetForTest(isPro: true);
      expect(LaunchPaywall.shouldShow, isFalse);
    });
    test('never for Pro users (saved status at startup)', () {
      PremiumCacheService.setMemoryCacheForTest(true);
      expect(LaunchPaywall.shouldShow, isFalse);
    });
    test('never for Russian App Store accounts', () {
      StoreRegionService.instance.resetForTest(storeCountry: 'RUS');
      expect(LaunchPaywall.shouldShow, isFalse);
    });
    test('never when Remote Config is_russian = true', () {
      RemoteConfigService.instance.setTestValues(
        isRussian: true,
        launchPaywallEnabled: true,
      );
      expect(LaunchPaywall.shouldShow, isFalse);
    });
    test('off when Remote Config launch_paywall_enabled = false', () {
      RemoteConfigService.instance.setTestValues(launchPaywallEnabled: false);
      expect(LaunchPaywall.shouldShow, isFalse);
    });
  });

  Widget app(Widget home) => ProviderScope(
        child: MaterialApp(
          localizationsDelegates: const [
            AppLocalizations.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          supportedLocales: AppLocalizations.supportedLocales,
          home: home,
        ),
      );

  Future<void> open(WidgetTester tester, {required bool fromLaunch}) async {
    await tester.pumpWidget(app(ProjectsScreen(
      repository: ProjectRepository(),
      showLaunchPaywall: fromLaunch,
    )));
    await tester.pump();
    await tester.pump(LaunchPaywall.openDelay);
    await tester.pump(const Duration(milliseconds: 500));
  }

  Future<void> cleanUp(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 5));
  }

  testWidgets('home after splash/onboarding opens the Pro screen', (tester) async {
    await open(tester, fromLaunch: true);
    expect(find.byType(PremiumScreen), findsOneWidget);
    await cleanUp(tester);
  });

  testWidgets('home opened any other way does not', (tester) async {
    await open(tester, fromLaunch: false);
    expect(find.byType(PremiumScreen), findsNothing);
    await cleanUp(tester);
  });

  testWidgets('only once per launch', (tester) async {
    await open(tester, fromLaunch: true);
    expect(find.byType(PremiumScreen), findsOneWidget);
    await cleanUp(tester);

    await open(tester, fromLaunch: true); // e.g. home rebuilt
    expect(find.byType(PremiumScreen), findsNothing);
    await cleanUp(tester);
  });

  testWidgets('Pro user is never interrupted', (tester) async {
    access.resetForTest(isPro: true);
    await open(tester, fromLaunch: true);
    expect(find.byType(PremiumScreen), findsNothing);
    await cleanUp(tester);
  });

  testWidgets('Russian user is never interrupted', (tester) async {
    StoreRegionService.instance.resetForTest(storeCountry: 'RUS');
    await open(tester, fromLaunch: true);
    expect(find.byType(PremiumScreen), findsNothing);
    await cleanUp(tester);
  });
}
