import 'package:dummy/core/localization/app_localizations.dart';
import 'package:dummy/core/services/remote_config_service.dart';
import 'package:dummy/features/editor/presentation/controllers/editor_controller.dart';
import 'package:dummy/features/editor/presentation/widgets/auto_between_sheet.dart';
import 'package:dummy/features/premium/data/premium_cache_service.dart';
import 'package:dummy/features/premium/data/pro_feature_gate.dart';
import 'package:dummy/features/premium/data/store_region_service.dart';
import 'package:dummy/features/premium/presentation/screens/premium_screen.dart';
import 'package:dummy/features/projects/data/project_repository.dart';
import 'package:dummy/features/templates/data/tutorial_access_service.dart';
import 'package:dummy/package_code/paint_contents.dart';
import 'package:dummy/services/addHelper/ad_maniget.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

/// iOS-only Pro lock on Auto Between "Generate": free users need Pro or one
/// rewarded ad per use; opening and previewing the tool stays free.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final access = TutorialAccessService.instance;

  setUp(() {
    TutorialAccessService.debugPlatformLocksOverride = true; // act as iOS
    access.resetForTest();
    StoreRegionService.instance.resetForTest(); // country unknown
    PremiumCacheService.setMemoryCacheForTest(false);
    AdManager.isProUser = false;
    // No ads available in tests: the ad path must still let users continue.
    RemoteConfigService.instance.setTestValues(
      isShowAds: false,
      autoBetweenLockEnabled: true,
    );
  });

  tearDown(() {
    TutorialAccessService.debugPlatformLocksOverride = null;
    StoreRegionService.instance.resetForTest();
    PremiumCacheService.setMemoryCacheForTest(false);
    RemoteConfigService.instance.resetTestValues();
  });

  group('ProFeatureGate.isAutoBetweenLocked', () {
    test('locked for free iOS users', () {
      expect(ProFeatureGate.isAutoBetweenLocked, isTrue);
    });
    test('never on Android', () {
      TutorialAccessService.debugPlatformLocksOverride = false;
      expect(ProFeatureGate.isAutoBetweenLocked, isFalse);
    });
    test('never for Pro users', () {
      access.resetForTest(isPro: true);
      expect(ProFeatureGate.isAutoBetweenLocked, isFalse);
    });
    test('off when Remote Config auto_between_lock_enabled = false', () {
      RemoteConfigService.instance.setTestValues(autoBetweenLockEnabled: false);
      expect(ProFeatureGate.isAutoBetweenLocked, isFalse);
    });
  });

  EditorController twoFrameController() {
    final controller = EditorController(repository: ProjectRepository());
    Circle ball(double x) => Circle.data(
          center: Offset(x, 50),
          radius: 20,
          startPoint: Offset(x, 50),
          endPoint: Offset(x + 20, 50),
          paint: Paint()
            ..color = Colors.black
            ..strokeWidth = 4.0,
          id: 'ball',
        );
    controller.canvases[0].addContent(ball(50));
    controller.addFrame();
    controller.canvases[1].addContent(ball(250));
    return controller;
  }

  Widget app(EditorController controller) => ProviderScope(child: MaterialApp(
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
                onPressed: () => showModalBottomSheet<void>(
                  context: context,
                  isScrollControlled: true,
                  builder: (_) => AutoBetweenSheet(
                    controller: controller,
                    initialStartIndex: 0,
                    initialEndIndex: 1,
                  ),
                ),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ));

  /// Opens the tool the way the toolbar / frame menu do.
  Widget toolApp(EditorController controller) => ProviderScope(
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
                  onPressed: () => AutoBetweenSheet.show(context, controller),
                  child: const Text('tool'),
                ),
              ),
            ),
          ),
        ),
      );

  Finder generateButton() => find.byWidgetPredicate(
        (w) => w is ElevatedButton && w.child is! Text,
      );

  /// Presses Generate (the test font makes the sheet taller than a real
  /// phone, so the button can sit below the test screen).
  void pressGenerate(WidgetTester tester) =>
      tester.widget<ElevatedButton>(generateButton()).onPressed!();

  Future<void> settle(WidgetTester tester) async {
    for (int i = 0; i < 20; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  testWidgets('Russian user: tool opens, PRO tag, ad sheet, then frames are generated', (tester) async {
    RemoteConfigService.instance.setTestValues(
      isShowAds: false,
      isRussian: true,
      autoBetweenLockEnabled: true,
    );
    tester.view.devicePixelRatio = 3;
    tester.view.physicalSize = const Size(393 * 3, 852 * 3);
    addTearDown(tester.view.reset);
    final controller = twoFrameController();
    await tester.pumpWidget(app(controller));
    await tester.tap(find.text('open'));
    await tester.pump(const Duration(milliseconds: 500));

    // Tool opens and previews for free; Generate carries the PRO tag.
    expect(find.byType(AutoBetweenSheet), findsOneWidget);
    expect(find.descendant(of: generateButton(), matching: find.text('PRO')), findsOneWidget);

    pressGenerate(tester);
    await tester.pump(); // sheet route starts sliding in
    await tester.pump(const Duration(milliseconds: 500)); // fully shown
    expect(find.text('Auto Between is Pro'), findsOneWidget);
    expect(find.text('Unlock All with Pro'), findsOneWidget);
    expect(find.text('Watch Ad to Generate'), findsOneWidget);
    expect(controller.canvases.length, 2, reason: 'nothing generated yet');

    // No ad available -> continue anyway and generate.
    await tester.tap(find.text('Watch Ad to Generate'));
    await settle(tester);
    expect(find.text('Auto Between is Pro'), findsNothing);
    expect(controller.canvases.length, greaterThan(2), reason: 'frames generated');
    await tester.pump(const Duration(seconds: 6)); // let the undo banner expire
    controller.dispose();
  });

  testWidgets('Pro user: no tag, no sheet, generates directly', (tester) async {
    access.resetForTest(isPro: true);
    tester.view.devicePixelRatio = 3;
    tester.view.physicalSize = const Size(393 * 3, 852 * 3);
    addTearDown(tester.view.reset);
    final controller = twoFrameController();
    await tester.pumpWidget(app(controller));
    await tester.tap(find.text('open'));
    await tester.pump(const Duration(milliseconds: 500));

    expect(find.descendant(of: generateButton(), matching: find.text('PRO')), findsNothing);
    pressGenerate(tester);
    await settle(tester);
    expect(find.text('Auto Between is Pro'), findsNothing);
    expect(controller.canvases.length, greaterThan(2));
    await tester.pump(const Duration(seconds: 6));
    controller.dispose();
  });

  Future<void> openTool(WidgetTester tester, EditorController controller) async {
    tester.view.devicePixelRatio = 3;
    tester.view.physicalSize = const Size(393 * 3, 852 * 3);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(toolApp(controller));
    await tester.tap(find.text('tool'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
  }

  Future<void> closePremium(WidgetTester tester) async {
    Navigator.of(tester.element(find.byType(PremiumScreen))).pop();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
  }

  testWidgets('non-Russian free user: tap goes straight to Pro, tool does not open', (tester) async {
    final controller = twoFrameController();
    await openTool(tester, controller);

    expect(find.byType(PremiumScreen), findsOneWidget);
    expect(find.byType(AutoBetweenSheet), findsNothing);

    await closePremium(tester); // no purchase
    expect(find.byType(AutoBetweenSheet), findsNothing);
    expect(controller.canvases.length, 2);
    await tester.pumpWidget(const SizedBox());
    controller.dispose();
  });

  testWidgets('non-Russian user buys Pro on that screen: tool opens right after', (tester) async {
    final controller = twoFrameController();
    await openTool(tester, controller);
    expect(find.byType(PremiumScreen), findsOneWidget);

    PremiumCacheService.setMemoryCacheForTest(true); // purchase succeeded
    await closePremium(tester);
    expect(find.byType(AutoBetweenSheet), findsOneWidget);
    expect(find.descendant(of: generateButton(), matching: find.text('PRO')), findsNothing);
    await tester.pumpWidget(const SizedBox());
    controller.dispose();
  });

  testWidgets('Russian App Store account (is_russian false): tool opens', (tester) async {
    StoreRegionService.instance.resetForTest(storeCountry: 'RUS');
    final controller = twoFrameController();
    await openTool(tester, controller);

    expect(find.byType(PremiumScreen), findsNothing);
    expect(find.byType(AutoBetweenSheet), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    controller.dispose();
  });

  testWidgets('only 1 frame: shows the "add 2 frames" hint, no Pro screen', (tester) async {
    final controller = EditorController(repository: ProjectRepository());
    await openTool(tester, controller);
    expect(find.byType(PremiumScreen), findsNothing);
    expect(find.byType(AutoBetweenSheet), findsNothing);
    await tester.pumpWidget(const SizedBox());
    controller.dispose();
  });
}
