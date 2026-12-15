
import 'package:dummy/core/localization/app_localizations.dart';
import 'package:dummy/core/services/remote_config_service.dart';
import 'package:dummy/features/editor/presentation/controllers/editor_controller.dart';
import 'package:dummy/features/editor/presentation/widgets/auto_between_sheet.dart';
import 'package:dummy/features/editor/presentation/widgets/select_tool_lock.dart';
import 'package:dummy/features/premium/data/premium_cache_service.dart';
import 'package:dummy/features/premium/data/pro_feature_gate.dart';
import 'package:dummy/features/premium/data/revenuecat_service.dart';
import 'package:dummy/features/premium/data/store_region_service.dart';
import 'package:dummy/features/premium/presentation/providers/premium_provider.dart';
import 'package:dummy/features/premium/presentation/screens/premium_screen.dart';
import 'package:dummy/features/premium/presentation/widgets/pro_unlock_sheet.dart';
import 'package:dummy/features/projects/data/project_repository.dart';
import 'package:dummy/features/templates/data/tutorial_access_service.dart';
import 'package:dummy/features/templates/data/tutorials_data.dart';
import 'package:dummy/features/templates/domain/template_model.dart';
import 'package:dummy/features/templates/presentation/widgets/tutorial_unlock_sheet.dart';
import 'package:dummy/package_code/paint_contents.dart';
import 'package:dummy/services/addHelper/ad_maniget.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:purchases_flutter/purchases_flutter.dart';

/// Runs ON THE iPhone against the real App Store sandbox + RevenueCat.
/// Never buys or restores (those need the iOS payment sheet / password).
///   flutter drive --profile -d DEVICE_ID --driver=test_driver/screenshot_driver.dart \
///     --target=integration_test/premium_on_device_test.dart
void log(String s) {
  // ignore: avoid_print
  print('[PREMIUM] $s');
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

  testWidgets('1. App Store sandbox: RevenueCat, products, prices, trial eligibility', (t) async {
    final service = RevenueCatService();
    expect(service.isSupportedPlatform, isTrue, reason: 'must run on iOS');

    await container.read(premiumProvider.notifier).initialize();
    // Offerings arrive async: wait up to 25 s.
    for (int i = 0; i < 250; i++) {
      final s = container.read(premiumProvider);
      if (s.packages.isNotEmpty || s.offeringsError != null) break;
      await t.pump(const Duration(milliseconds: 100));
    }
    final s = container.read(premiumProvider);
    log('configured=${s.isConfigured} isPro=${s.isPro} offeringsError=${s.offeringsError}');
    expect(s.isConfigured, isTrue);
    expect(s.offeringsError, isNull);
    expect(s.packages, isNotEmpty, reason: 'no products from the App Store sandbox');

    for (final Package p in s.packages) {
      final prod = p.storeProduct;
      final intro = prod.introductoryPrice;
      log('plan ${p.packageType.name.padRight(8)} id=${prod.identifier} price=${prod.priceString} '
          '(${prod.currencyCode}) period=${prod.subscriptionPeriod} '
          'intro=${intro == null ? 'none' : '${intro.priceString} for ${intro.periodNumberOfUnits} ${intro.periodUnit.name}'} '
          'eligibility=${s.introEligibility[prod.identifier]?.name ?? 'unknown'} '
          'trialShown=${s.freeTrialFor(p) != null}');
      // A trial must only be shown when the App Store says this Apple ID is eligible.
      if (s.freeTrialFor(p) != null) {
        expect(s.introEligibility[prod.identifier], IntroEligibilityStatus.introEligibilityStatusEligible);
      }
    }
    final selected = s.selectedPackage;
    log('default selected plan=${selected?.packageType.name} (${selected?.storeProduct.identifier})');
    expect(selected, isNotNull);
    if (s.packages.any((p) => p.packageType == PackageType.annual)) {
      expect(selected!.packageType, PackageType.annual, reason: 'yearly should be pre-selected');
    }

    final country = await service.getStoreCountry(assumeConfigured: true);
    await StoreRegionService.instance.refresh(service, assumeConfigured: true);
    log('App Store country=$country isRussianStore=${StoreRegionService.instance.isRussianStore} '
        'isRussianUser=${StoreRegionService.instance.isRussianUser}');
    expect(country, isNotNull, reason: 'storefront country unavailable');

    final ent = s.activeEntitlement;
    log('active entitlement=${ent?.identifier} periodType=${ent?.periodType.name} '
        'willRenew=${ent?.willRenew} expires=${ent?.expirationDate}');
    accountIsPro = s.isPro;
    TutorialAccessService.instance.setPro(s.isPro);
  });

  testWidgets('2. Pro screen with real sandbox prices (screenshot)', (t) async {
    await t.pumpWidget(app(const PremiumScreen()));
    await settle(t, 2500);
    expect(find.byType(PremiumScreen), findsOneWidget);
    expect(t.takeException(), isNull);
    final s = container.read(premiumProvider);
    for (final p in s.packages) {
      expect(find.textContaining(p.storeProduct.priceString), findsWidgets,
          reason: 'price ${p.storeProduct.priceString} not shown');
    }
    final trial = s.freeTrialFor(s.selectedPackage);
    log('selected plan shows trial=${trial != null}; "No payment due today" visible='
        '${find.textContaining('No payment').evaluate().isNotEmpty}');
    await binding.takeScreenshot('premium_screen');

    // Tap each plan card (never the Buy button): selection must follow.
    final cards = find.byWidgetPredicate(
        (w) => w.runtimeType.toString() == '_AnimatedPlanCard');
    expect(cards, findsNWidgets(s.packages.length));
    for (var i = 0; i < s.packages.length; i++) {
      final p = s.packages[i];
      final f = cards.at(i);
      await t.ensureVisible(f);
      await t.tap(f, warnIfMissed: false);
      await settle(t, 500);
      log('tapped ${p.packageType.name} → selected=${container.read(premiumProvider).selectedPackage?.packageType.name}');
      expect(container.read(premiumProvider).selectedPackageId, p.identifier);
      await binding.takeScreenshot('premium_selected_${p.packageType.name}');
    }
  });

  TemplateModel tutorial(String id) {
    final d = TutorialsData.definitions.firstWhere((x) => x.id == id);
    return TemplateModel(id: d.id, name: d.name, category: d.category, difficulty: d.difficulty, frameCount: d.frameCount);
  }

  final String lockedId = TutorialsData.definitions
      .firstWhere((d) => !TutorialAccessService.freeTutorialIds.contains(d.id))
      .id;
  final String freeId = TutorialAccessService.freeTutorialIds.first;

  /// Host with buttons that trigger each locked feature like the app does.
  late bool? lastResult;
  late EditorController editor;
  Widget host() => app(Scaffold(
        body: Builder(
          builder: (ctx) => SafeArea(
            child: Column(children: [
              ElevatedButton(
                onPressed: () async => lastResult = await TutorialUnlockSheet.requestAccess(ctx, tutorial(lockedId)),
                child: const Text('locked tutorial'),
              ),
              ElevatedButton(
                onPressed: () async => lastResult = await SelectToolLock.requestAccess(ctx),
                child: const Text('select tool'),
              ),
              ElevatedButton(
                onPressed: () => AutoBetweenSheet.show(ctx, editor),
                child: const Text('auto between'),
              ),
            ]),
          ),
        ),
      ));

  EditorController twoFrames() {
    final c = EditorController(repository: ProjectRepository());
    Circle ball(double x) => Circle.data(
        center: Offset(x, 50), radius: 20, startPoint: Offset(x, 50), endPoint: Offset(x + 20, 50),
        paint: Paint()..color = Colors.black..strokeWidth = 4, id: 'ball');
    c.canvases[0].addContent(ball(50));
    c.addFrame();
    c.canvases[1].addContent(ball(250));
    return c;
  }

  Future<void> closeTop(WidgetTester t) async {
    final nav = t.state<NavigatorState>(find.byType(Navigator).first);
    nav.pop();
    await settle(t, 800);
  }

  testWidgets('3. Non-Russian free user (real US App Store): every lock goes to the Pro screen', (t) async {
    StoreRegionService.instance.resetForTest(storeCountry: 'USA');
    RemoteConfigService.instance.setTestValues(isRussian: false, isShowAds: false);
    TutorialAccessService.instance.resetForTest(isPro: accountIsPro);
    final access = TutorialAccessService.instance;
    log('real platform locks (no test override)=${access.platformLocks}; sandbox account Pro=$accountIsPro');
    expect(access.platformLocks, isTrue);

    if (accountIsPro) {
      log('Sandbox account already has Pro → checking that NOTHING is locked');
      expect(access.isLockedId(lockedId), isFalse);
      expect(ProFeatureGate.isAutoBetweenLocked, isFalse);
      expect(ProFeatureGate.isSelectToolLocked, isFalse);
      expect(ProFeatureGate.isBrushStudioLocked, isFalse);
      // The real app mirrors isPro into AdManager (main.dart / MyApp).
      AdManager.isProUser = accountIsPro;
      RemoteConfigService.instance.setTestValues(isRussian: false, isShowAds: true);
      log('Pro user: shouldShowAds=${AdManager.shouldShowAds} (ads enabled in Remote Config)');
      expect(AdManager.shouldShowAds, isFalse, reason: 'Pro users must never see ads');

      editor = twoFrames();
      await t.pumpWidget(host());
      await settle(t, 600);
      for (final String label in ['locked tutorial', 'select tool', 'auto between']) {
        lastResult = null;
        await t.tap(find.text(label));
        await settle(t, 1500);
        final bool pro = find.byType(PremiumScreen).evaluate().isNotEmpty;
        final bool sheet = find.byType(ProUnlockSheet).evaluate().isNotEmpty;
        final bool tool = find.byType(AutoBetweenSheet).evaluate().isNotEmpty;
        log('PRO user taps "$label" → allowed=$lastResult ProScreen=$pro adSheet=$sheet toolOpened=$tool');
        expect(pro, isFalse, reason: 'Pro user must not see the Pro screen for $label');
        expect(sheet, isFalse, reason: 'Pro user must not see the ad sheet for $label');
        if (label == 'auto between') {
          expect(tool, isTrue);
          await binding.takeScreenshot('pro_user_auto_between');
          await closeTop(t);
        } else {
          expect(lastResult, isTrue, reason: '$label must open for Pro');
        }
      }
      await t.pumpWidget(const SizedBox());
      editor.dispose();
      AdManager.isProUser = false;
      return;
    }

    expect(access.isLockedId(freeId), isFalse, reason: 'first Beginner tutorial must stay free');
    expect(access.isLockedId(lockedId), isTrue);
    expect(ProFeatureGate.isAutoBetweenLocked, isTrue);
    expect(ProFeatureGate.isSelectToolLocked, isTrue);
    expect(ProFeatureGate.isBrushStudioLocked, isTrue);
    log('locks for free US user: tutorial=${access.isLockedId(lockedId)} autoBetween=${ProFeatureGate.isAutoBetweenLocked} '
        'select=${ProFeatureGate.isSelectToolLocked} brushStudio=${ProFeatureGate.isBrushStudioLocked}');

    editor = twoFrames();
    await t.pumpWidget(host());
    await settle(t, 600);

    for (final String label in ['locked tutorial', 'select tool', 'auto between']) {
      lastResult = null;
      await t.tap(find.text(label));
      await settle(t, 1500);
      final bool pro = find.byType(PremiumScreen).evaluate().isNotEmpty;
      final bool sheet = find.byType(ProUnlockSheet).evaluate().isNotEmpty;
      log('US user taps "$label" → ProScreen=$pro adSheet=$sheet');
      expect(pro, isTrue, reason: '$label should open the Pro screen');
      expect(sheet, isFalse);
      if (label == 'locked tutorial') await binding.takeScreenshot('us_locked_tutorial_pro_screen');
      await closeTop(t); // close without buying
      if (label != 'auto between') expect(lastResult, isFalse, reason: '$label must stay locked');
      expect(find.byType(AutoBetweenSheet), findsNothing);
    }
    await t.pumpWidget(const SizedBox());
    editor.dispose();
  });

  testWidgets('4. Russian user (Remote Config is_russian): ad sheet / tools open', (t) async {
    StoreRegionService.instance.resetForTest(storeCountry: 'USA');
    RemoteConfigService.instance.setTestValues(isRussian: true, isShowAds: false);
    TutorialAccessService.instance.resetForTest(isPro: accountIsPro);
    if (accountIsPro) {
      log('Sandbox account has Pro → Russian flow not reachable (nothing locked)');
      return;
    }
    await _russianChecks(t, 'is_russian', host, settle, closeTop, () => lastResult, (c) => editor = c, twoFrames, binding);
  });

  testWidgets('5. Russian App Store account (country RUS, is_russian false)', (t) async {
    StoreRegionService.instance.resetForTest(storeCountry: 'RUS');
    RemoteConfigService.instance.setTestValues(isRussian: false, isShowAds: false);
    TutorialAccessService.instance.resetForTest(isPro: accountIsPro);
    if (accountIsPro) return;
    await _russianChecks(t, 'store RUS', host, settle, closeTop, () => lastResult, (c) => editor = c, twoFrames, binding);
    // Restore the real storefront for anything after this.
    RemoteConfigService.instance.resetTestValues();
    PremiumCacheService.cachedIsPro;
  });
}

Future<void> _russianChecks(
  WidgetTester t,
  String how,
  Widget Function() host,
  Future<void> Function(WidgetTester, [int]) settle,
  Future<void> Function(WidgetTester) closeTop,
  bool? Function() lastResult,
  void Function(EditorController) setEditor,
  EditorController Function() twoFrames,
  IntegrationTestWidgetsFlutterBinding binding,
) async {
  expect(StoreRegionService.instance.isRussianUser, isTrue);
  log('[$how] isRussianUser=true → select locked=${ProFeatureGate.isSelectToolLocked} '
      'brushStudio locked=${ProFeatureGate.isBrushStudioLocked} autoBetween gate=${ProFeatureGate.isAutoBetweenLocked}');
  expect(ProFeatureGate.isSelectToolLocked, isFalse, reason: 'Select is never locked for Russian users');
  expect(ProFeatureGate.isBrushStudioLocked, isFalse, reason: 'Brush Studio is never locked for Russian users');

  final editor = twoFrames();
  setEditor(editor);
  await t.pumpWidget(host());
  await settle(t, 600);

  // Locked tutorial → Pro / watch-ad sheet (not the Pro screen).
  await t.tap(find.text('locked tutorial'));
  await settle(t, 1500);
  final bool sheet = find.byType(ProUnlockSheet).evaluate().isNotEmpty;
  final bool pro = find.byType(PremiumScreen).evaluate().isNotEmpty;
  log('[$how] taps locked tutorial → adSheet=$sheet ProScreen=$pro');
  expect(sheet, isTrue);
  expect(pro, isFalse);
  await binding.takeScreenshot('russian_${how.replaceAll(' ', '_')}_tutorial_sheet');
  await closeTop(t);

  // Select tool → allowed straight away.
  await t.tap(find.text('select tool'));
  await settle(t, 800);
  log('[$how] taps Select → allowed=${lastResult()} ProScreen=${find.byType(PremiumScreen).evaluate().isNotEmpty}');
  expect(lastResult(), isTrue);
  expect(find.byType(PremiumScreen), findsNothing);

  // Auto Between → tool opens (Generate then offers Pro / ad).
  await t.tap(find.text('auto between'));
  await settle(t, 1500);
  final bool tool = find.byType(AutoBetweenSheet).evaluate().isNotEmpty;
  log('[$how] taps Auto Between → toolOpened=$tool ProScreen=${find.byType(PremiumScreen).evaluate().isNotEmpty}');
  expect(tool, isTrue);
  await binding.takeScreenshot('russian_${how.replaceAll(' ', '_')}_auto_between');
  await closeTop(t);
  await t.pumpWidget(const SizedBox());
  editor.dispose();
}
