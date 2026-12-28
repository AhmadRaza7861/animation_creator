import 'package:dummy/core/localization/app_localizations.dart';
import 'package:dummy/core/services/remote_config_service.dart';
import 'package:dummy/features/premium/data/premium_cache_service.dart';
import 'package:dummy/features/premium/data/pro_feature_gate.dart';
import 'package:dummy/features/premium/data/store_region_service.dart';
import 'package:dummy/features/premium/presentation/screens/premium_screen.dart';
import 'package:dummy/features/premium/presentation/widgets/editor_pro_button.dart';
import 'package:dummy/features/templates/data/tutorial_access_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

/// Diamond Pro button in the editor top bar (FlipaClip has the same entry
/// point): free iOS users only, never for Pro or Russian users.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    TutorialAccessService.debugPlatformLocksOverride = true; // act as iOS
    TutorialAccessService.instance.resetForTest();
    StoreRegionService.instance.resetForTest(storeCountry: 'USA');
    PremiumCacheService.setMemoryCacheForTest(false);
    RemoteConfigService.instance.setTestValues(isShowAds: false);
  });

  tearDown(() {
    TutorialAccessService.debugPlatformLocksOverride = null;
    TutorialAccessService.instance.resetForTest();
    StoreRegionService.instance.resetForTest();
    RemoteConfigService.instance.resetTestValues();
  });

  Future<void> pumpBar(WidgetTester tester) async {
    await tester.pumpWidget(ProviderScope(
      child: MaterialApp(
        localizationsDelegates: const [
          AppLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        supportedLocales: AppLocalizations.supportedLocales,
        home: const Scaffold(
          body: Center(child: Row(children: [Spacer(), EditorProButton()])),
        ),
      ),
    ));
    await tester.pump();
  }

  test('gate: free iOS user sees it; Pro, Russian, Android, RC off do not', () {
    expect(ProFeatureGate.showEditorProButton, isTrue);

    TutorialAccessService.instance.setPro(true);
    expect(ProFeatureGate.showEditorProButton, isFalse);
    TutorialAccessService.instance.setPro(false);

    StoreRegionService.instance.resetForTest(storeCountry: 'RUS');
    expect(ProFeatureGate.showEditorProButton, isFalse);
    StoreRegionService.instance.resetForTest(storeCountry: 'USA');

    TutorialAccessService.debugPlatformLocksOverride = false; // Android
    expect(ProFeatureGate.showEditorProButton, isFalse);
    TutorialAccessService.debugPlatformLocksOverride = true;

    RemoteConfigService.instance.setTestValues(editorProButtonEnabled: false);
    expect(ProFeatureGate.showEditorProButton, isFalse);
  });

  testWidgets('tapping the diamond opens the Pro screen', (tester) async {
    await pumpBar(tester);
    expect(find.byKey(EditorProButton.buttonKey), findsOneWidget);
    expect(find.byIcon(Icons.diamond_rounded), findsOneWidget);

    await tester.tap(find.byKey(EditorProButton.buttonKey));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.byType(PremiumScreen), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('disappears the moment the user becomes Pro', (tester) async {
    await pumpBar(tester);
    expect(find.byKey(EditorProButton.buttonKey), findsOneWidget);
    TutorialAccessService.instance.setPro(true); // notifies in a microtask
    await tester.pump();
    await tester.pump();
    expect(find.byKey(EditorProButton.buttonKey), findsNothing);
  });

  testWidgets('Russian users never see it', (tester) async {
    StoreRegionService.instance.resetForTest(storeCountry: 'RUS');
    await pumpBar(tester);
    expect(find.byKey(EditorProButton.buttonKey), findsNothing);
  });
}
