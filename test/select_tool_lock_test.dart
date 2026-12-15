import 'package:dummy/core/localization/app_localizations.dart';
import 'package:dummy/core/services/remote_config_service.dart';
import 'package:dummy/features/editor/presentation/widgets/select_tool_lock.dart';
import 'package:dummy/features/premium/data/premium_cache_service.dart';
import 'package:dummy/features/premium/data/pro_feature_gate.dart';
import 'package:dummy/features/premium/data/store_region_service.dart';
import 'package:dummy/features/premium/presentation/screens/premium_screen.dart';
import 'package:dummy/features/templates/data/tutorial_access_service.dart';
import 'package:dummy/services/addHelper/ad_maniget.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

/// iOS-only Pro lock on the editor's Select tool. Never locked for Russian
/// users; everyone else goes straight to the Pro screen.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final access = TutorialAccessService.instance;

  setUp(() {
    TutorialAccessService.debugPlatformLocksOverride = true; // act as iOS
    access.resetForTest();
    StoreRegionService.instance.resetForTest(); // country unknown
    PremiumCacheService.setMemoryCacheForTest(false);
    AdManager.isProUser = false;
    RemoteConfigService.instance.setTestValues(
      isShowAds: false,
      selectToolLockEnabled: true,
    );
  });

  tearDown(() {
    TutorialAccessService.debugPlatformLocksOverride = null;
    StoreRegionService.instance.resetForTest();
    PremiumCacheService.setMemoryCacheForTest(false);
    RemoteConfigService.instance.resetTestValues();
  });

  group('ProFeatureGate.isSelectToolLocked', () {
    test('locked for free, non-Russian iOS users', () {
      expect(ProFeatureGate.isSelectToolLocked, isTrue);
    });
    test('never on Android', () {
      TutorialAccessService.debugPlatformLocksOverride = false;
      expect(ProFeatureGate.isSelectToolLocked, isFalse);
    });
    test('never for Pro users', () {
      access.resetForTest(isPro: true);
      expect(ProFeatureGate.isSelectToolLocked, isFalse);
    });
    test('never for Russian App Store accounts', () {
      StoreRegionService.instance.resetForTest(storeCountry: 'RUS');
      expect(ProFeatureGate.isSelectToolLocked, isFalse);
    });
    test('never when Remote Config is_russian = true', () {
      RemoteConfigService.instance.setTestValues(
        isRussian: true,
        selectToolLockEnabled: true,
      );
      expect(ProFeatureGate.isSelectToolLocked, isFalse);
    });
    test('off when Remote Config select_tool_lock_enabled = false', () {
      RemoteConfigService.instance.setTestValues(selectToolLockEnabled: false);
      expect(ProFeatureGate.isSelectToolLocked, isFalse);
    });
  });

  bool? result;

  Widget app() => ProviderScope(
        child: MaterialApp(
          localizationsDelegates: const [
            AppLocalizations.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: Builder(
              builder: (context) => Center(
                child: ElevatedButton(
                  onPressed: () async =>
                      result = await SelectToolLock.requestAccess(context),
                  child: const Text('select'),
                ),
              ),
            ),
          ),
        ),
      );

  Future<void> tapSelect(WidgetTester tester) async {
    result = null;
    tester.view.devicePixelRatio = 3;
    tester.view.physicalSize = const Size(393 * 3, 852 * 3);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(app());
    await tester.tap(find.text('select'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
  }

  Future<void> closePremium(WidgetTester tester) async {
    Navigator.of(tester.element(find.byType(PremiumScreen))).pop();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
  }

  testWidgets('non-Russian free user: Pro screen opens, tool stays off', (tester) async {
    await tapSelect(tester);
    expect(find.byType(PremiumScreen), findsOneWidget);
    await closePremium(tester); // no purchase
    expect(result, isFalse);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('non-Russian user buys Pro there: tool turns on', (tester) async {
    await tapSelect(tester);
    PremiumCacheService.setMemoryCacheForTest(true); // purchase succeeded
    await closePremium(tester);
    expect(result, isTrue);
    expect(ProFeatureGate.isSelectToolLocked, isFalse);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Russian user: no Pro screen, tool turns on', (tester) async {
    StoreRegionService.instance.resetForTest(storeCountry: 'RUS');
    await tapSelect(tester);
    expect(find.byType(PremiumScreen), findsNothing);
    expect(result, isTrue);
  });

  testWidgets('Pro user: no Pro screen, tool turns on', (tester) async {
    access.resetForTest(isPro: true);
    await tapSelect(tester);
    expect(find.byType(PremiumScreen), findsNothing);
    expect(result, isTrue);
  });
}
