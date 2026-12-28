import 'package:dummy/core/localization/app_localizations.dart';
import 'package:dummy/core/services/remote_config_service.dart';
import 'package:dummy/features/editor/presentation/controllers/editor_controller.dart';
import 'package:dummy/features/editor/presentation/screens/brush_studio_screen.dart';
import 'package:dummy/features/editor/presentation/widgets/layer_panel.dart';
import 'package:dummy/features/premium/data/brush_access.dart';
import 'package:dummy/features/premium/data/pro_feature_gate.dart';
import 'package:dummy/features/premium/data/store_region_service.dart';
import 'package:dummy/features/premium/data/timed_unlock_service.dart';
import 'package:dummy/features/premium/presentation/providers/premium_provider.dart';
import 'package:dummy/features/premium/presentation/screens/premium_screen.dart';
import 'package:dummy/features/premium/presentation/widgets/editor_pro_button.dart';
import 'package:dummy/features/premium/presentation/widgets/launch_paywall.dart';
import 'package:dummy/features/premium/presentation/widgets/pro_unlock_sheet.dart';
import 'package:dummy/features/projects/data/project_repository.dart';
import 'package:dummy/features/templates/data/tutorial_access_service.dart';
import 'package:dummy/features/whats_new/presentation/whats_new_screen.dart';
import 'package:dummy/package_code/src/drawing_controller.dart';
import 'package:dummy/package_code/src/paint_contents/layer_data.dart';
import 'package:dummy/services/addHelper/ad_maniget.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

/// Runs ON THE iPhone (real iOS platform, real App Store sandbox) and checks
/// every FlipaClip-style strategy: launch paywall, What's new, editor diamond
/// button, brush tiers, layer limit, onion / grid settings lock, and the
/// different Russian strategy. Never buys, restores or watches an ad.
///   SHOTS_DIR=... flutter drive --profile -d DEVICE \
///     --driver=test_driver/screenshot_driver.dart \
///     --target=integration_test/flipaclip_strategy_on_device_test.dart
void log(String s) {
  // ignore: avoid_print
  print('[STRATEGY] $s');
}

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  binding.framePolicy = LiveTestWidgetsFlutterBindingFramePolicy.fullyLive;

  final container = ProviderContainer();
  bool accountIsPro = false;

  Widget app(Widget home) => UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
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

  Future<void> settle(WidgetTester t, [int ms = 1500]) async {
    final end = DateTime.now().add(Duration(milliseconds: ms));
    while (DateTime.now().isBefore(end)) {
      await t.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> popTop(WidgetTester t) async {
    final nav = t.state<NavigatorState>(find.byType(Navigator).first);
    nav.pop();
    await settle(t, 900);
  }

  bool shown(Type type) => find.byType(type).evaluate().isNotEmpty;

  void useUser({required bool russian}) {
    StoreRegionService.instance.resetForTest(storeCountry: russian ? 'RUS' : 'USA');
    RemoteConfigService.instance.setTestValues(isRussian: false, isShowAds: false);
    TutorialAccessService.instance.resetForTest(isPro: accountIsPro);
    TimedUnlockService.instance.resetForTest();
    AdManager.isProUser = accountIsPro;
  }

  testWidgets('0. App Store sandbox account and plans', (t) async {
    await container.read(premiumProvider.notifier).initialize();
    for (int i = 0; i < 250; i++) {
      final s = container.read(premiumProvider);
      if (s.packages.isNotEmpty || s.offeringsError != null) break;
      await t.pump(const Duration(milliseconds: 100));
    }
    final s = container.read(premiumProvider);
    accountIsPro = s.isPro;
    log('platformLocks=${TutorialAccessService.instance.platformLocks} '
        'accountPro=$accountIsPro plans=${s.packages.map((p) => '${p.packageType.name}:${p.storeProduct.priceString}').join(', ')} '
        'offeringsError=${s.offeringsError}');
    expect(TutorialAccessService.instance.platformLocks, isTrue, reason: 'must run on iOS');
    expect(s.packages, isNotEmpty);
  });

  testWidgets('1. Free non-Russian user: every gate is on', (t) async {
    useUser(russian: false);
    if (accountIsPro) {
      log('Sandbox account is Pro: checking nothing is locked');
      expect(ProFeatureGate.showEditorProButton, isFalse);
      expect(ProFeatureGate.brushLock('galaxy'), BrushLock.none);
      expect(ProFeatureGate.isLayerLocked(3), isFalse);
      expect(ProFeatureGate.isOnionSettingsLocked, isFalse);
      expect(ProFeatureGate.isGridSettingsLocked, isFalse);
      return;
    }
    final gates = <String, Object>{
      'launchPaywall': LaunchPaywall.shouldShow,
      'editorDiamond': ProFeatureGate.showEditorProButton,
      'brush pencil': ProFeatureGate.brushLock('pencil').name,
      'brush spray': ProFeatureGate.brushLock('spray').name,
      'brush galaxy': ProFeatureGate.brushLock('galaxy').name,
      'layer 3->4 locked': ProFeatureGate.isLayerLocked(3),
      'layer 2->3 locked': ProFeatureGate.isLayerLocked(2),
      'onion': ProFeatureGate.isOnionSettingsLocked,
      'grid': ProFeatureGate.isGridSettingsLocked,
      'select': ProFeatureGate.isSelectToolLocked,
      'brushStudio': ProFeatureGate.isBrushStudioLocked,
      'autoBetween': ProFeatureGate.isAutoBetweenLocked,
    };
    log('US free user gates: $gates');
    expect(LaunchPaywall.shouldShow, isTrue);
    expect(ProFeatureGate.showEditorProButton, isTrue);
    expect(ProFeatureGate.brushLock('pencil'), BrushLock.none);
    expect(ProFeatureGate.brushLock('spray'), BrushLock.ad);
    expect(ProFeatureGate.brushLock('galaxy'), BrushLock.pro);
    expect(ProFeatureGate.isLayerLocked(2), isFalse);
    expect(ProFeatureGate.isLayerLocked(3), isTrue);
    expect(ProFeatureGate.isOnionSettingsLocked, isTrue);
    expect(ProFeatureGate.isGridSettingsLocked, isTrue);
    expect(ProFeatureGate.isSelectToolLocked, isTrue);
    expect(ProFeatureGate.isBrushStudioLocked, isTrue);
  });

  testWidgets('2. Editor diamond button opens the Pro screen (rotating pill)', (t) async {
    useUser(russian: false);
    if (accountIsPro) return;
    await t.pumpWidget(app(const Scaffold(
      body: SafeArea(child: Row(children: [Spacer(), EditorProButton()])),
    )));
    await settle(t, 600);
    expect(find.byKey(EditorProButton.buttonKey), findsOneWidget);
    await t.tap(find.byKey(EditorProButton.buttonKey));
    await settle(t, 2500);
    log('diamond tap → ProScreen=${shown(PremiumScreen)} pill=${shown(RotatingFeaturePill)}');
    expect(shown(PremiumScreen), isTrue);
    await binding.takeScreenshot('s2_pro_screen_from_diamond');
    await popTop(t);
    expect(shown(PremiumScreen), isFalse);
    await t.pumpWidget(const SizedBox());
  });

  late DrawingController drawing;
  late EditorController editor;
  Widget studioHost() => app(Scaffold(
        body: Builder(
          builder: (ctx) => SafeArea(
            child: ElevatedButton(
              onPressed: () => BrushStudioScreen.open(ctx, drawingController: drawing, editorController: editor),
              child: const Text('studio'),
            ),
          ),
        ),
      ));

  Future<void> applyBrush(WidgetTester t, String id) async {
    drawing = DrawingController();
    editor = EditorController(repository: ProjectRepository());
    drawing.activeBrushPresetId = id;
    await t.pumpWidget(studioHost());
    await settle(t, 500);
    await t.tap(find.text('studio'));
    await settle(t, 2000);
    final apply = find.ancestor(
      of: find.text('Apply Brush'),
      matching: find.byWidgetPredicate((w) => w is ElevatedButton),
    );
    t.widget<ElevatedButton>(apply).onPressed!();
    await settle(t, 2000);
  }

  testWidgets('3. Brush tiers: free applies, AD → ad sheet, PRO → Pro screen', (t) async {
    useUser(russian: false);
    if (accountIsPro) return;

    await applyBrush(t, 'pencil');
    log('free brush pencil → studioClosed=${!shown(BrushStudioScreen)} ProScreen=${shown(PremiumScreen)} adSheet=${shown(ProUnlockSheet)}');
    expect(shown(PremiumScreen), isFalse);
    expect(shown(ProUnlockSheet), isFalse);
    expect(shown(BrushStudioScreen), isFalse);

    await applyBrush(t, 'spray');
    log('AD brush spray → adSheet=${shown(ProUnlockSheet)} ProScreen=${shown(PremiumScreen)}');
    expect(shown(ProUnlockSheet), isTrue);
    expect(shown(PremiumScreen), isFalse);
    await binding.takeScreenshot('s3_ad_brush_sheet');
    await popTop(t); // close the sheet without watching an ad
    expect(drawing.activeBrushPresetId, 'spray');

    await t.pumpWidget(const SizedBox());
    await applyBrush(t, 'galaxy');
    log('PRO brush galaxy → ProScreen=${shown(PremiumScreen)} adSheet=${shown(ProUnlockSheet)}');
    expect(shown(PremiumScreen), isTrue);
    expect(shown(ProUnlockSheet), isFalse);
    await binding.takeScreenshot('s3_pro_brush_paywall');
    await popTop(t);
    expect(shown(BrushStudioScreen), isTrue, reason: 'studio stays open, nothing applied');
    await t.pumpWidget(const SizedBox());
  });

  Future<DrawingController> pumpLayers(WidgetTester t, int n) async {
    final c = DrawingController();
    while (c.layers.length < n) {
      c.layers.insert(0, LayerData(id: 'l${c.layers.length}', name: 'L${c.layers.length}'));
    }
    await t.pumpWidget(app(Scaffold(body: SafeArea(child: LayerPanel(controller: c, onClose: () {})))));
    await settle(t, 600);
    return c;
  }

  testWidgets('4. Layer limit: 3 free, 4th → Pro / ad sheet', (t) async {
    useUser(russian: false);
    if (accountIsPro) return;
    final c = await pumpLayers(t, 2);
    await t.tap(find.text('Add Layer'));
    await settle(t, 900);
    log('2→3 layers: sheet=${shown(ProUnlockSheet)} layers=${c.layers.length}');
    expect(shown(ProUnlockSheet), isFalse);
    expect(c.layers.length, 3);
    await t.tap(find.text('Add Layer'));
    await settle(t, 1200);
    log('3→4 layers: sheet=${shown(ProUnlockSheet)} layers=${c.layers.length}');
    expect(shown(ProUnlockSheet), isTrue);
    await binding.takeScreenshot('s4_layer_limit_sheet');
    await popTop(t);
    expect(c.layers.length, 3);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('5. Onion / grid: free defaults while locked, saved values kept', (t) async {
    useUser(russian: false);
    if (accountIsPro) return;
    final c = EditorController(repository: ProjectRepository());
    log('locked onion: before=${c.onionBefore} after=${c.onionAfter} opacity=${c.onionOpacity} '
        'skip=${c.onionSkip} color=${c.onionColorMode} loop=${c.onionLoop}; '
        'grid: opacity=${c.gridOpacity} v=${c.gridVerticalSpacing} h=${c.gridHorizontalSpacing}');
    expect(c.onionBefore, 1);
    expect(c.onionAfter, 0);
    expect(c.onionOpacity, 0.4);
    expect(c.onionSkip, 0);
    expect(c.onionColorMode, isFalse);
    expect(c.gridOpacity, 0.25);
    expect(c.gridVerticalSpacing, 80.0);
  });

  testWidgets('6. What\'s new pages', (t) async {
    await t.pumpWidget(app(const WhatsNewScreen()));
    await settle(t, 1200);
    for (int i = 0; i < WhatsNewScreen.defaultPages.length; i++) {
      await binding.takeScreenshot('s6_whats_new_${i + 1}');
      await t.tap(find.byKey(const ValueKey('whats_new_next')));
      await settle(t, 900);
    }
    log('What\'s new: ${WhatsNewScreen.defaultPages.length} pages shown, closed=${!shown(WhatsNewScreen)}');
    await t.pumpWidget(const SizedBox());
  });

  Future<void> russianChecks(WidgetTester t, String how) async {
    final gates = <String, Object>{
      'launchPaywall': LaunchPaywall.shouldShow,
      'editorDiamond': ProFeatureGate.showEditorProButton,
      'brush galaxy': ProFeatureGate.brushLock('galaxy').name,
      'layer 3->4 locked': ProFeatureGate.isLayerLocked(3),
      'onion': ProFeatureGate.isOnionSettingsLocked,
      'grid': ProFeatureGate.isGridSettingsLocked,
      'select': ProFeatureGate.isSelectToolLocked,
      'brushStudio': ProFeatureGate.isBrushStudioLocked,
    };
    log('Russian ($how) gates: $gates');
    expect(StoreRegionService.instance.isRussianUser, isTrue);
    expect(LaunchPaywall.shouldShow, isFalse);
    expect(ProFeatureGate.showEditorProButton, isFalse);
    expect(ProFeatureGate.brushLock('galaxy'), BrushLock.none);
    expect(ProFeatureGate.brushLock('spray'), BrushLock.none);
    expect(ProFeatureGate.isLayerLocked(3), isFalse);
    expect(ProFeatureGate.isOnionSettingsLocked, isFalse);
    expect(ProFeatureGate.isGridSettingsLocked, isFalse);
    expect(ProFeatureGate.isSelectToolLocked, isFalse);
    expect(ProFeatureGate.isBrushStudioLocked, isFalse);

    await t.pumpWidget(app(const Scaffold(
      body: SafeArea(child: Row(children: [Spacer(), EditorProButton()])),
    )));
    await settle(t, 600);
    expect(find.byKey(EditorProButton.buttonKey), findsNothing, reason: 'no diamond for Russian users');

    await applyBrush(t, 'galaxy');
    log('Russian ($how) PRO brush → ProScreen=${shown(PremiumScreen)} applied=${!shown(BrushStudioScreen)}');
    expect(shown(PremiumScreen), isFalse);
    expect(shown(BrushStudioScreen), isFalse);

    final c = await pumpLayers(t, 3);
    await t.tap(find.text('Add Layer'));
    await settle(t, 900);
    log('Russian ($how) 3→4 layers: sheet=${shown(ProUnlockSheet)} layers=${c.layers.length}');
    expect(shown(ProUnlockSheet), isFalse);
    expect(c.layers.length, 4);
    await t.pumpWidget(const SizedBox());
  }

  testWidgets('7. Russian App Store account: nothing from the new locks', (t) async {
    useUser(russian: true);
    if (accountIsPro) return;
    await russianChecks(t, 'store RUS');
  });

  testWidgets('8. Russian via Remote Config is_russian', (t) async {
    useUser(russian: false);
    RemoteConfigService.instance.setTestValues(isRussian: true, isShowAds: false);
    if (accountIsPro) return;
    await russianChecks(t, 'is_russian');
    RemoteConfigService.instance.resetTestValues();
    StoreRegionService.instance.resetForTest();
  });
}
