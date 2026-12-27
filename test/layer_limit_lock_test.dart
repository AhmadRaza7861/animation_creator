import 'dart:io';

import 'package:dummy/core/localization/app_localizations.dart';
import 'package:dummy/core/services/remote_config_service.dart';
import 'package:dummy/features/editor/presentation/widgets/layer_panel.dart';
import 'package:dummy/features/premium/data/premium_cache_service.dart';
import 'package:dummy/features/premium/data/store_region_service.dart';
import 'package:dummy/features/premium/data/timed_unlock_service.dart';
import 'package:dummy/features/premium/presentation/widgets/pro_unlock_sheet.dart';
import 'package:dummy/features/templates/data/tutorial_access_service.dart';
import 'package:dummy/package_code/src/drawing_controller.dart';
import 'package:dummy/package_code/src/paint_contents/layer_data.dart';
import 'package:dummy/services/addHelper/ad_maniget.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Free iOS users get 3 layers per frame (like FlipaClip); the 4th needs Pro
/// or a rewarded ad. Never locked for Russian users.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    TimedUnlockService.instance.resetForTest();
    TimedUnlockService.debugDirectoryOverride =
        Directory.systemTemp.createTempSync('unlocks');
    TutorialAccessService.debugPlatformLocksOverride = true; // act as iOS
    TutorialAccessService.instance.resetForTest();
    StoreRegionService.instance.resetForTest();
    PremiumCacheService.setMemoryCacheForTest(false);
    AdManager.isProUser = false;
    RemoteConfigService.instance.setTestValues(isShowAds: false, layerLockEnabled: true);
  });

  tearDown(() {
    TimedUnlockService.instance.resetForTest();
    TimedUnlockService.debugDirectoryOverride = null;
    TutorialAccessService.debugPlatformLocksOverride = null;
    StoreRegionService.instance.resetForTest();
    RemoteConfigService.instance.resetTestValues();
  });

  Future<DrawingController> pumpPanel(WidgetTester tester, int layers) async {
    tester.view.physicalSize = const Size(800, 1400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final DrawingController c = DrawingController();
    while (c.layers.length < layers) {
      c.layers.insert(0, LayerData(id: 'l${c.layers.length}', name: 'L${c.layers.length}'));
    }
    await tester.pumpWidget(MaterialApp(
      localizationsDelegates: const [AppLocalizations.delegate],
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(body: LayerPanel(controller: c, onClose: () {})),
    ));
    await tester.pump();
    return c;
  }

  Future<void> tapAdd(WidgetTester tester) async {
    await tester.tap(find.text('Add Layer'));
    for (int i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 150));
    }
  }

  testWidgets('2 -> 3 layers is free', (tester) async {
    final c = await pumpPanel(tester, 2);
    await tapAdd(tester);
    expect(find.byType(ProUnlockSheet), findsNothing);
    expect(c.layers.length, 3);
  });

  testWidgets('4th layer: Pro / watch-ad sheet, nothing added on close', (tester) async {
    final c = await pumpPanel(tester, 3);
    await tapAdd(tester);
    expect(find.byType(ProUnlockSheet), findsOneWidget);
    expect(find.text('Unlock more layers'), findsOneWidget);
    Navigator.of(tester.element(find.byType(ProUnlockSheet))).pop(false);
    await tester.pump(const Duration(milliseconds: 400));
    expect(c.layers.length, 3);
  });

  testWidgets('the ad unlocks extra layers and adds the layer', (tester) async {
    final c = await pumpPanel(tester, 3);
    await tapAdd(tester);
    await tester.tap(find.text('Watch Ad · Unlock for 24h'));
    for (int i = 0; i < 10; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
      await tester.pump(const Duration(milliseconds: 150));
    }
    expect(c.layers.length, 4);
    expect(TimedUnlockService.instance.isActive(TimedUnlock.extraLayers), isTrue);
    await tapAdd(tester); // 5th: no sheet while unlocked
    expect(find.byType(ProUnlockSheet), findsNothing);
    expect(c.layers.length, 5);
  });

  testWidgets('Russian user: no limit', (tester) async {
    StoreRegionService.instance.resetForTest(storeCountry: 'RUS');
    final c = await pumpPanel(tester, 3);
    await tapAdd(tester);
    expect(find.byType(ProUnlockSheet), findsNothing);
    expect(c.layers.length, 4);
  });
}
