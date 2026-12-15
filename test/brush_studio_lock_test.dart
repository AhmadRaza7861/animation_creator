import 'package:dummy/core/localization/app_localizations.dart';
import 'package:dummy/core/services/remote_config_service.dart';
import 'package:dummy/features/editor/presentation/controllers/editor_controller.dart';
import 'package:dummy/features/editor/presentation/screens/brush_studio_screen.dart';
import 'package:dummy/features/editor/presentation/screens/brush_tip_studio_screen.dart';
import 'package:dummy/features/premium/data/premium_cache_service.dart';
import 'package:dummy/features/premium/data/pro_feature_gate.dart';
import 'package:dummy/features/premium/data/store_region_service.dart';
import 'package:dummy/features/premium/presentation/screens/premium_screen.dart';
import 'package:dummy/features/projects/data/project_repository.dart';
import 'package:dummy/features/templates/data/tutorial_access_service.dart';
import 'package:dummy/package_code/src/drawing_controller.dart';
import 'package:dummy/services/addHelper/ad_maniget.dart';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

/// iOS-only Pro lock on "Apply Brush" (Brush Studio) and "Apply Tip Shape"
/// (Customize Tip). Never locked for Russian users.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final access = TutorialAccessService.instance;

  // Real font metrics: the default test font is much wider than the phone's
  // and would overflow the studio's bottom bar.
  setUpAll(() async {
    final String fonts =
        '${Platform.environment['FLUTTER_ROOT']}/bin/cache/artifacts/material_fonts';
    final loader = FontLoader('Roboto');
    for (final w in ['Regular', 'Medium', 'Bold', 'Black']) {
      final file = File('$fonts/Roboto-$w.ttf');
      if (file.existsSync()) {
        loader.addFont(Future.value(ByteData.sublistView(file.readAsBytesSync())));
      }
    }
    await loader.load();
  });

  setUp(() {
    TutorialAccessService.debugPlatformLocksOverride = true; // act as iOS
    access.resetForTest();
    StoreRegionService.instance.resetForTest(); // country unknown
    PremiumCacheService.setMemoryCacheForTest(false);
    AdManager.isProUser = false;
    RemoteConfigService.instance.setTestValues(
      isShowAds: false,
      brushStudioLockEnabled: true,
    );
  });

  tearDown(() {
    TutorialAccessService.debugPlatformLocksOverride = null;
    StoreRegionService.instance.resetForTest();
    PremiumCacheService.setMemoryCacheForTest(false);
    RemoteConfigService.instance.resetTestValues();
  });

  group('ProFeatureGate.isBrushStudioLocked', () {
    test('locked for free, non-Russian iOS users', () {
      expect(ProFeatureGate.isBrushStudioLocked, isTrue);
    });
    test('never on Android', () {
      TutorialAccessService.debugPlatformLocksOverride = false;
      expect(ProFeatureGate.isBrushStudioLocked, isFalse);
    });
    test('never for Pro users', () {
      access.resetForTest(isPro: true);
      expect(ProFeatureGate.isBrushStudioLocked, isFalse);
    });
    test('never for Russian App Store accounts', () {
      StoreRegionService.instance.resetForTest(storeCountry: 'RUS');
      expect(ProFeatureGate.isBrushStudioLocked, isFalse);
    });
    test('never when Remote Config is_russian = true', () {
      RemoteConfigService.instance.setTestValues(
        isRussian: true,
        brushStudioLockEnabled: true,
      );
      expect(ProFeatureGate.isBrushStudioLocked, isFalse);
    });
    test('off when Remote Config brush_studio_lock_enabled = false', () {
      RemoteConfigService.instance.setTestValues(brushStudioLockEnabled: false);
      expect(ProFeatureGate.isBrushStudioLocked, isFalse);
    });
  });

  late DrawingController drawing;
  late EditorController editor;
  bool? tipResult;

  /// Host page with buttons that open each studio the way the editor does.
  Widget host() => ProviderScope(
        child: MaterialApp(
          localizationsDelegates: const [
            AppLocalizations.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          supportedLocales: AppLocalizations.supportedLocales,
          theme: ThemeData(fontFamily: 'Roboto'),
          home: Scaffold(
            body: Builder(
              builder: (context) => Column(
                children: [
                  ElevatedButton(
                    onPressed: () => BrushStudioScreen.open(
                      context,
                      drawingController: drawing,
                      editorController: editor,
                    ),
                    child: const Text('studio'),
                  ),
                  ElevatedButton(
                    onPressed: () async => tipResult = await BrushTipStudioScreen.open(
                      context,
                      drawingController: drawing,
                      editorController: editor,
                    ),
                    child: const Text('tip'),
                  ),
                ],
              ),
            ),
          ),
        ),
      );

  Future<void> open(WidgetTester tester, String which) async {
    tipResult = null;
    drawing = DrawingController();
    editor = EditorController(repository: ProjectRepository());
    tester.view.devicePixelRatio = 3;
    tester.view.physicalSize = const Size(393 * 3, 852 * 3);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(host());
    await tester.tap(find.text(which));
    for (int i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }
  }

  ElevatedButton applyButton(WidgetTester tester, String label) => tester.widget<ElevatedButton>(
        find.ancestor(
          of: find.text(label),
          matching: find.byWidgetPredicate((w) => w is ElevatedButton),
        ),
      );

  bool applyShowsLock(String label) => find
      .descendant(
        of: find.ancestor(
          of: find.text(label),
          matching: find.byWidgetPredicate((w) => w is ElevatedButton),
        ),
        matching: find.byIcon(Icons.lock_rounded),
      )
      .evaluate()
      .isNotEmpty;

  Future<void> press(WidgetTester tester, String label) async {
    applyButton(tester, label).onPressed!();
    for (int i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 150));
    }
  }

  Future<void> closePremium(WidgetTester tester) async {
    Navigator.of(tester.element(find.byType(PremiumScreen))).pop();
    for (int i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 150));
    }
  }

  Future<void> finish(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    for (int i = 0; i < 20; i++) {
      await tester.pump(const Duration(seconds: 1));
    }
  }

  group('Brush Studio: Apply Brush', () {
    testWidgets('non-Russian free user: lock icon, Pro screen, nothing applied', (tester) async {
      await open(tester, 'studio');
      expect(applyShowsLock('Apply Brush'), isTrue);
      final before = drawing.activeBrushPresetId;

      await press(tester, 'Apply Brush');
      expect(find.byType(PremiumScreen), findsOneWidget);
      await closePremium(tester); // no purchase

      expect(find.byType(BrushStudioScreen), findsOneWidget); // still open
      expect(drawing.activeBrushPresetId, before);
      await finish(tester);
    });

    testWidgets('non-Russian user buys Pro there: brush is applied', (tester) async {
      await open(tester, 'studio');
      await press(tester, 'Apply Brush');
      PremiumCacheService.setMemoryCacheForTest(true); // purchase succeeded
      await closePremium(tester);

      expect(find.byType(BrushStudioScreen), findsNothing); // applied + closed
      expect(editor.activeCategory, 'Brush');
      await finish(tester);
    });

    testWidgets('Russian user: no lock, applies straight away', (tester) async {
      StoreRegionService.instance.resetForTest(storeCountry: 'RUS');
      await open(tester, 'studio');
      expect(applyShowsLock('Apply Brush'), isFalse);

      await press(tester, 'Apply Brush');
      expect(find.byType(PremiumScreen), findsNothing);
      expect(find.byType(BrushStudioScreen), findsNothing);
      expect(editor.activeCategory, 'Brush');
      await finish(tester);
    });
  });

  group('Customize Tip: Apply Tip Shape', () {
    testWidgets('non-Russian free user: lock icon, Pro screen, nothing applied', (tester) async {
      await open(tester, 'tip');
      expect(applyShowsLock('Apply Tip Shape'), isTrue);

      await press(tester, 'Apply Tip Shape');
      expect(find.byType(PremiumScreen), findsOneWidget);
      await closePremium(tester); // no purchase

      expect(find.byType(BrushTipStudioScreen), findsOneWidget); // still open
      expect(drawing.activeBrushPresetId, isNot('custom_tip'));
      expect(tipResult, isNull);
      await finish(tester);
    });

    testWidgets('non-Russian user buys Pro there: tip is applied', (tester) async {
      await open(tester, 'tip');
      await press(tester, 'Apply Tip Shape');
      PremiumCacheService.setMemoryCacheForTest(true); // purchase succeeded
      await closePremium(tester);

      expect(find.byType(BrushTipStudioScreen), findsNothing);
      expect(drawing.activeBrushPresetId, 'custom_tip');
      expect(tipResult, isTrue);
      await finish(tester);
    });

    testWidgets('Russian user (is_russian): no lock, applies straight away', (tester) async {
      RemoteConfigService.instance.setTestValues(
        isShowAds: false,
        isRussian: true,
        brushStudioLockEnabled: true,
      );
      await open(tester, 'tip');
      expect(applyShowsLock('Apply Tip Shape'), isFalse);

      await press(tester, 'Apply Tip Shape');
      expect(find.byType(PremiumScreen), findsNothing);
      expect(drawing.activeBrushPresetId, 'custom_tip');
      expect(tipResult, isTrue);
      await finish(tester);
    });
  });
}
