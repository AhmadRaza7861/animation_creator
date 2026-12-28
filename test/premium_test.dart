import 'dart:io';
import 'package:dummy/core/localization/app_localizations.dart';
import 'package:dummy/core/localization/translations/en_translations.dart';
import 'package:dummy/core/localization/translations/translations.dart';
import 'package:dummy/features/premium/data/premium_cache_service.dart';
import 'package:dummy/features/premium/data/revenuecat_service.dart';
import 'package:dummy/features/premium/domain/premium_state.dart';
import 'package:dummy/features/premium/presentation/providers/premium_provider.dart';
import 'package:dummy/features/premium/presentation/screens/premium_screen.dart';
import 'package:dummy/features/premium/presentation/widgets/animated_pro_button.dart';
import 'package:dummy/features/premium/presentation/widgets/premium_hero_stage.dart';
import 'package:dummy/features/projects/data/project_repository.dart';
import 'package:dummy/features/projects/presentation/screens/projects_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:purchases_flutter/purchases_flutter.dart';

class FakeRevenueCatService extends RevenueCatService {
  bool supported;
  bool configuredResult;
  bool throwCancelledOnPurchase = false;
  bool restoreHasPro = false;
  CustomerInfo currentCustomerInfo;
  Offerings offeringsToReturn;

  /// App Store answer for trial eligibility (default: new user, eligible).
  IntroEligibilityStatus trialStatus =
      IntroEligibilityStatus.introEligibilityStatusEligible;
  bool eligibilityThrows = false;
  bool purchaseStartsTrial = false;

  int configureCalls = 0;
  int purchaseCalls = 0;
  int restoreCalls = 0;

  FakeRevenueCatService({
    this.supported = true,
    this.configuredResult = true,
    CustomerInfo? initialInfo,
    Offerings? initialOfferings,
  })  : currentCustomerInfo = initialInfo ?? _emptyCustomerInfo(),
        offeringsToReturn = initialOfferings ?? _sampleOfferings();

  @override
  bool get isSupportedPlatform => supported;

  @override
  Future<bool> configure() async {
    configureCalls++;
    return configuredResult;
  }

  @override
  Future<Offerings> getOfferings() async => offeringsToReturn;

  @override
  Future<CustomerInfo> getCustomerInfo() async => currentCustomerInfo;

  @override
  Future<CustomerInfo> purchasePackage(Package package) async {
    purchaseCalls++;
    if (throwCancelledOnPurchase) {
      throw PlatformException(
        code: '${PurchasesErrorCode.purchaseCancelledError.index}',
        message: 'User cancelled',
      );
    }
    currentCustomerInfo = _proCustomerInfo(
      periodType: purchaseStartsTrial ? PeriodType.trial : PeriodType.normal,
    );
    return currentCustomerInfo;
  }

  @override
  Future<Map<String, IntroEligibilityStatus>> checkTrialEligibility(
    List<String> productIds,
  ) async {
    if (eligibilityThrows) throw PlatformException(code: 'store');
    return {for (final id in productIds) id: trialStatus};
  }

  @override
  Future<CustomerInfo> restorePurchases() async {
    restoreCalls++;
    if (restoreHasPro) {
      currentCustomerInfo = _proCustomerInfo();
    }
    return currentCustomerInfo;
  }

  @override
  void addCustomerInfoUpdateListener(CustomerInfoUpdateListener listener) {}

  @override
  void removeCustomerInfoUpdateListener(CustomerInfoUpdateListener listener) {}
}

CustomerInfo _emptyCustomerInfo() {
  return const CustomerInfo(
    EntitlementInfos({}, {}),
    {},
    [],
    [],
    [],
    '2026-01-01T00:00:00Z',
    'user_free',
    {},
    '2026-01-01T00:00:00Z',
  );
}

CustomerInfo _proCustomerInfo({
  String entitlementKey = 'pro',
  PeriodType periodType = PeriodType.normal,
  bool willRenew = true,
}) {
  final entitlement = EntitlementInfo(
    'pro',
    true,
    willRenew,
    '2026-12-01T00:00:00Z',
    '2026-12-01T00:00:00Z',
    'clipax_pro_yearly',
    true,
    store: Store.appStore,
    periodType: periodType,
    expirationDate: '2027-03-15T12:00:00Z',
  );
  return CustomerInfo(
    EntitlementInfos({entitlementKey: entitlement}, {entitlementKey: entitlement}),
    const {'clipax_pro_yearly': '2026-12-01T00:00:00Z'},
    const ['clipax_pro_yearly'],
    const ['clipax_pro_yearly'],
    const [],
    '2026-01-01T00:00:00Z',
    'user_pro',
    const {'clipax_pro_yearly': '2027-12-01T00:00:00Z'},
    '2026-12-01T00:00:00Z',
  );
}

Offerings _sampleOfferings() {
  const ctx = PresentedOfferingContext('default', null, null);
  const monthly = Package(
    r'$rc_monthly',
    PackageType.monthly,
    StoreProduct(
      'clipax_pro_monthly',
      'Monthly Pro Access',
      'Clipax Pro Monthly',
      4.99,
      r'$4.99',
      'USD',
      subscriptionPeriod: 'P1M',
    ),
    ctx,
  );
  const yearly = Package(
    r'$rc_annual',
    PackageType.annual,
    StoreProduct(
      'clipax_pro_yearly',
      'Yearly Pro Access',
      'Clipax Pro Yearly',
      29.99,
      r'$29.99',
      'USD',
      subscriptionPeriod: 'P1Y',
      pricePerMonthString: r'$2.49',
      introductoryPrice: IntroductoryPrice(
        0.0,
        r'$0.00',
        'P3D',
        1,
        PeriodUnit.day,
        3,
      ),
    ),
    ctx,
  );

  // Deliberately unsorted order [monthly, yearly] to test sorting!
  const offering = Offering(
    'default',
    'Default offering',
    {},
    [monthly, yearly],
    annual: yearly,
    monthly: monthly,
  );
  return const Offerings({'default': offering}, current: offering);
}

Widget _wrapWithApp(Widget child, FakeRevenueCatService fakeService) {
  return ProviderScope(
    overrides: [
      revenueCatServiceProvider.overrideWithValue(fakeService),
    ],
    child: MaterialApp(
      localizationsDelegates: const [
        AppLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      supportedLocales: AppLocalizations.supportedLocales,
      home: child,
    ),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    PremiumCacheService.setMemoryCacheForTest(false);
  });

  group('RevenueCat Service & State Unit Tests', () {
    test('Uses configured iOS RevenueCat key and checks entitlements accurately', () {
      expect(RevenueCatService.iosApiKey, 'appl_qJqeGFNOVIlnLCGvzVsQcSWAOgw');

      final service = RevenueCatService();
      expect(service.hasActiveProEntitlement(_emptyCustomerInfo()), isFalse);
      expect(service.hasActiveProEntitlement(_proCustomerInfo()), isTrue);
      expect(
        service.hasActiveProEntitlement(_proCustomerInfo(entitlementKey: 'premium')),
        isTrue,
      );
    });

    test('PremiumNotifier initializes offerings, sorts annual first, handles purchase and restore', () async {
      final fakeService = FakeRevenueCatService();
      final container = ProviderContainer(
        overrides: [
          revenueCatServiceProvider.overrideWithValue(fakeService),
        ],
      );
      addTearDown(container.dispose);

      await container.read(premiumProvider.notifier).initialize();
      final state = container.read(premiumProvider);

      expect(fakeService.configureCalls, 1);
      expect(state.isConfigured, isTrue);
      expect(state.isPro, isFalse);
      expect(state.packages.length, 2);
      expect(state.packages.first.packageType, PackageType.annual);
      expect(state.selectedPackage?.packageType, PackageType.annual);
      expect(state.computeSavingsPercent(state.packages.first), 50);

      // Cancelled purchase keeps isPro false silently
      fakeService.throwCancelledOnPurchase = true;
      final cancelOutcome =
          await container.read(premiumProvider.notifier).purchaseSelectedPackage();
      expect(cancelOutcome.status, PurchaseOutcomeStatus.cancelled);
      expect(container.read(premiumProvider).isPro, isFalse);

      // Successful purchase unlocks Pro
      fakeService.throwCancelledOnPurchase = false;
      final successOutcome =
          await container.read(premiumProvider.notifier).purchaseSelectedPackage();
      expect(successOutcome.isSuccess, isTrue);
      expect(container.read(premiumProvider).isPro, isTrue);
      expect(PremiumCacheService.cachedIsPro, isTrue);
    });

    test('Restore Purchases updates Pro status only when active entitlement exists', () async {
      final fakeService = FakeRevenueCatService();
      final container = ProviderContainer(
        overrides: [
          revenueCatServiceProvider.overrideWithValue(fakeService),
        ],
      );
      addTearDown(container.dispose);

      await container.read(premiumProvider.notifier).initialize();

      fakeService.restoreHasPro = false;
      final emptyRestore =
          await container.read(premiumProvider.notifier).restorePurchases();
      expect(emptyRestore.status, PurchaseOutcomeStatus.nothingToRestore);
      expect(container.read(premiumProvider).isPro, isFalse);

      fakeService.restoreHasPro = true;
      final okRestore =
          await container.read(premiumProvider.notifier).restorePurchases();
      expect(okRestore.status, PurchaseOutcomeStatus.success);
      expect(container.read(premiumProvider).isPro, isTrue);
    });

    test('All 41 Pro localization keys exist across all 15 supported languages', () {
      final proKeys = enTranslations.keys
          .where((k) => RegExp(r'^pro[A-Z]').hasMatch(k))
          .toList();
      expect(proKeys.length, greaterThanOrEqualTo(41));

      for (final entry in allTranslations.entries) {
        for (final key in proKeys) {
          expect(
            entry.value.containsKey(key),
            isTrue,
            reason: '${entry.key} missing Pro key $key',
          );
        }
      }
    });
  });

  group('Clipax Pro UI & Navigation Widget Tests', () {
    testWidgets('AnimatedProButton displays PRO pill and responds to tap', (tester) async {
      bool tapped = false;
      final fakeService = FakeRevenueCatService();

      await tester.pumpWidget(
        _wrapWithApp(
          Scaffold(
            body: Center(
              child: AnimatedProButton(
                isPro: false,
                onTap: () => tapped = true,
              ),
            ),
          ),
          fakeService,
        ),
      );
      await tester.pump(const Duration(milliseconds: 150));

      expect(find.text('PRO'), findsOneWidget);
      await tester.tap(find.byType(AnimatedProButton));
      await tester.pump();
      expect(tapped, isTrue);
    });

    testWidgets('PremiumScreen renders benefits, sorted RevenueCat plans, trial CTA and restores', (tester) async {
      final fakeService = FakeRevenueCatService();

      await tester.pumpWidget(_wrapWithApp(const PremiumScreen(), fakeService));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 450));

      expect(find.text('Unlock Unlimited Motion'), findsOneWidget);
      expect(find.text('100% Ad-Free Studio'), findsOneWidget);
      expect(find.text('Yearly Plan'), findsOneWidget);
      expect(find.text('Monthly Plan'), findsOneWidget);
      expect(find.text(r'$29.99'), findsOneWidget);
      expect(find.text(r'$4.99'), findsOneWidget);
      expect(find.text('SAVE 50%'), findsOneWidget);
      expect(find.text('3 DAYS FREE'), findsOneWidget);
      expect(find.text('Start Free Trial'), findsOneWidget);
      expect(find.text('Restore Purchases'), findsOneWidget);

      // Select Monthly (no free trial -> CTA changes to Unlock Clipax Pro)
      await tester.ensureVisible(find.text('Monthly Plan'));
      await tester.pump(const Duration(milliseconds: 100));
      await tester.tap(find.text('Monthly Plan'));
      await tester.pump(const Duration(milliseconds: 220));
      expect(find.text('Unlock Clipax Pro'), findsOneWidget);

      // Tap Subscribe
      await tester.ensureVisible(find.text('Unlock Clipax Pro'));
      await tester.pump(const Duration(milliseconds: 100));
      await tester.tap(find.text('Unlock Clipax Pro'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 1200));

      expect(fakeService.purchaseCalls, 1);
    });

    /// Lets real async work (the Pro status cache file) finish, then
    /// rebuilds. Never pump inside runAsync: that deadlocks the test.
    Future<void> settleUntil(WidgetTester tester, Finder done) async {
      for (int i = 0; i < 60 && done.evaluate().isEmpty; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 100)),
        );
        await tester.pump(const Duration(milliseconds: 200));
      }
    }

    Future<void> openPaywall(
      WidgetTester tester,
      FakeRevenueCatService fake, {
      Finder? until,
    }) async {
      await tester.pumpWidget(_wrapWithApp(const PremiumScreen(), fake));
      await tester.pump();
      await settleUntil(tester, until ?? find.text(r'$29.99'));
    }

    testWidgets('Eligible user: yearly shows 3-day trial, price after trial and no-payment line', (tester) async {
      final fake = FakeRevenueCatService();
      await openPaywall(tester, fake);

      expect(find.text('3 DAYS FREE'), findsOneWidget);
      expect(find.text(r'3 days free, then $29.99/year'), findsOneWidget);
      expect(find.text('Start Free Trial'), findsOneWidget);
      expect(find.text('No payment due today'), findsOneWidget);
      expect(
        find.textContaining(r'3-day free trial, then $29.99/year'),
        findsOneWidget,
      );
    });

    testWidgets('User who already used the trial sees no trial anywhere', (tester) async {
      final fake = FakeRevenueCatService()
        ..trialStatus = IntroEligibilityStatus.introEligibilityStatusIneligible;
      await openPaywall(tester, fake);

      expect(find.text('3 DAYS FREE'), findsNothing);
      expect(find.textContaining('days free'), findsNothing);
      expect(find.text('Start Free Trial'), findsNothing);
      expect(find.text('No payment due today'), findsNothing);
      expect(find.text('Unlock Clipax Pro'), findsOneWidget);
      expect(find.text('Billed annually · Best creator value'), findsOneWidget);
      expect(
        find.text(r'Auto-renews at $29.99/year. Cancel anytime in App Store Settings.'),
        findsOneWidget,
      );
    });

    testWidgets('Unknown eligibility or a failed check never promises a trial', (tester) async {
      for (final fake in [
        FakeRevenueCatService()
          ..trialStatus = IntroEligibilityStatus.introEligibilityStatusUnknown,
        FakeRevenueCatService()..eligibilityThrows = true,
      ]) {
        await openPaywall(tester, fake);
        expect(find.text('3 DAYS FREE'), findsNothing);
        expect(find.text('Start Free Trial'), findsNothing);
        // Plans still load normally.
        expect(find.text(r'$29.99'), findsOneWidget);
        await tester.pumpWidget(const SizedBox());
      }
    });

    testWidgets('Monthly plan without trial switches CTA and disclosure back to normal', (tester) async {
      final fake = FakeRevenueCatService();
      await openPaywall(tester, fake);
      expect(find.text('Start Free Trial'), findsOneWidget);

      await tester.ensureVisible(find.text('Monthly Plan'));
      await tester.tap(find.text('Monthly Plan'));
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.text('Unlock Clipax Pro'), findsOneWidget);
      expect(find.text('No payment due today'), findsNothing);
      expect(
        find.text(r'Auto-renews at $4.99/month. Cancel anytime in App Store Settings.'),
        findsOneWidget,
      );
      // Yearly card still advertises its trial.
      expect(find.text('3 DAYS FREE'), findsOneWidget);
    });

    testWidgets('Starting the trial shows the trial message and trial end date', (tester) async {
      final fake = FakeRevenueCatService()..purchaseStartsTrial = true;
      await openPaywall(tester, fake);

      await tester.tap(find.text('Start Free Trial'));
      await tester.pump();
      await settleUntil(
        tester,
        find.text('Your free trial has started! All Pro features are unlocked.'),
      );

      expect(fake.purchaseCalls, 1);
      expect(
        find.text('Your free trial has started! All Pro features are unlocked.'),
        findsOneWidget,
      );
      expect(find.textContaining('Free trial active · ends'), findsOneWidget);
      await tester.pump(const Duration(seconds: 2));
    });

    testWidgets('Pro subscriber sees renewal date, cancelled one sees access-until date', (tester) async {
      final renewing = FakeRevenueCatService(initialInfo: _proCustomerInfo());
      await openPaywall(tester, renewing, until: find.textContaining('Renews on'));
      expect(find.textContaining('Renews on'), findsOneWidget);
      expect(find.text('Start Free Trial'), findsNothing);
      await tester.pumpWidget(const SizedBox());

      final cancelled = FakeRevenueCatService(
        initialInfo: _proCustomerInfo(willRenew: false),
      );
      await openPaywall(
        tester,
        cancelled,
        until: find.textContaining('Pro access until'),
      );
      expect(find.textContaining('Pro access until'), findsOneWidget);
    });

    test('Restore that finds no Pro re-checks trial eligibility', () async {
      final fake = FakeRevenueCatService();
      final container = ProviderContainer(
        overrides: [revenueCatServiceProvider.overrideWithValue(fake)],
      );
      addTearDown(container.dispose);
      await container.read(premiumProvider.notifier).initialize();

      final yearly = container.read(premiumProvider).packages.first;
      expect(container.read(premiumProvider).freeTrialFor(yearly), isNotNull);

      fake.trialStatus = IntroEligibilityStatus.introEligibilityStatusIneligible;
      await container.read(premiumProvider.notifier).restorePurchases();
      expect(container.read(premiumProvider).freeTrialFor(yearly), isNull);
    });

    // Real font metrics: the default test font is far wider than the
    // phone's system font and would make every layout look too tall.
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

    // Real phone sizes (logical px) with their safe-area insets.
    const phones = <String, List<double>>{
      'iPhone 15 (393x852)': [393, 852, 59, 34],
      'iPhone 15 Pro Max (430x932)': [430, 932, 59, 34],
      'iPhone SE (375x667)': [375, 667, 20, 0],
      'iPhone 13 mini (375x812)': [375, 812, 50, 34],
      'small Android (360x640)': [360, 640, 24, 0],
    };
    for (final entry in phones.entries) {
      testWidgets('Paywall fits on one screen without scrolling: ${entry.key}', (tester) async {
        final v = entry.value;
        tester.view.devicePixelRatio = 3;
        tester.view.physicalSize = Size(v[0] * 3, v[1] * 3);
        tester.view.padding = FakeViewPadding(top: v[2] * 3, bottom: v[3] * 3);
        addTearDown(tester.view.reset);

        await openPaywall(tester, FakeRevenueCatService());
        expect(tester.takeException(), isNull, reason: 'no overflow');

        final scrollable = tester.state<ScrollableState>(
          find.descendant(
            of: find.byType(PremiumScreen),
            matching: find.byType(Scrollable),
          ),
        );
        final double extra = scrollable.position.maxScrollExtent;

        final cta = tester.getRect(find.text('Start Free Trial'));
        final monthly = tester.getRect(find.text('Monthly Plan'));
        final heroFinder = find.byType(PremiumHeroStage);
        final double hero = heroFinder.evaluate().isEmpty
            ? 0
            : tester.getRect(heroFinder).height;
        // ignore: avoid_print
        print('${entry.key}: scroll=$extra hero=${hero.toStringAsFixed(0)} '
            'monthlyBottom=${monthly.bottom.toStringAsFixed(0)} ctaTop=${cta.top.toStringAsFixed(0)}');

        expect(extra, 0, reason: 'everything fits, nothing to scroll');
        expect(monthly.bottom, lessThan(cta.top), reason: 'both plans fully visible above the button');
        await tester.pumpWidget(const SizedBox());
      });
    }

    testWidgets('Very small phone (320x568) scrolls the plans, button stays visible', (tester) async {
      tester.view.devicePixelRatio = 2;
      tester.view.physicalSize = const Size(320 * 2, 568 * 2);
      tester.view.padding = const FakeViewPadding(top: 20 * 2);
      addTearDown(tester.view.reset);

      await openPaywall(tester, FakeRevenueCatService());
      expect(tester.takeException(), isNull, reason: 'no overflow');
      final scrollable = tester.state<ScrollableState>(find.byType(Scrollable).first);
      expect(scrollable.position.maxScrollExtent, greaterThan(0));
      expect(find.byType(PremiumHeroStage), findsNothing, reason: 'hero hidden first');
      await tester.dragUntilVisible(
        find.text('Monthly Plan'),
        find.byType(CustomScrollView),
        const Offset(0, -150),
      );
      final cta = tester.getRect(find.text('Start Free Trial'));
      expect(cta.bottom, lessThan(568), reason: 'button pinned on screen');
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('Very large text still works: scrolls instead of overflowing', (tester) async {
      tester.view.devicePixelRatio = 3;
      tester.view.physicalSize = const Size(375 * 3, 667 * 3);
      addTearDown(tester.view.reset);
      tester.platformDispatcher.textScaleFactorTestValue = 1.6;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

      await openPaywall(tester, FakeRevenueCatService());
      expect(tester.takeException(), isNull, reason: 'no overflow');
      await tester.dragUntilVisible(
        find.text('Monthly Plan'),
        find.byType(CustomScrollView),
        const Offset(0, -200),
      );
      expect(find.text('Start Free Trial'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('ProjectsScreen Home header renders AnimatedProButton and opens PremiumScreen', (tester) async {
      final fakeService = FakeRevenueCatService();

      await tester.pumpWidget(
        _wrapWithApp(
          ProjectsScreen(repository: ProjectRepository()),
          fakeService,
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));

      expect(find.byType(AnimatedProButton), findsOneWidget);
      await tester.tap(find.byType(AnimatedProButton));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 450));

      expect(find.byType(PremiumScreen), findsOneWidget);
    });

    testWidgets('ProjectsScreen Home header hides the Pro button for Pro users', (tester) async {
      // Like main.dart: the saved Pro status is loaded before the UI starts.
      PremiumCacheService.setMemoryCacheForTest(true);
      final fakeService = FakeRevenueCatService(initialInfo: _proCustomerInfo());

      await tester.pumpWidget(
        _wrapWithApp(
          ProjectsScreen(repository: ProjectRepository()),
          fakeService,
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));

      expect(find.byType(AnimatedProButton), findsNothing);
      await tester.pumpWidget(const SizedBox());
    });

    group('FlipaClip-style paywall extras', () {
      Offerings introOfferings({double introPrice = 9.99}) {
        const ctx = PresentedOfferingContext('default', null, null);
        const monthly = Package(
          r'$rc_monthly',
          PackageType.monthly,
          StoreProduct('clipax_pro_monthly', 'Monthly', 'Clipax Pro Monthly',
              4.99, r'$4.99', 'USD',
              subscriptionPeriod: 'P1M', pricePerYearString: r'$59.88'),
          ctx,
        );
        final yearly = Package(
          r'$rc_annual',
          PackageType.annual,
          StoreProduct('clipax_pro_yearly', 'Yearly', 'Clipax Pro Yearly',
              29.99, r'$29.99', 'USD',
              subscriptionPeriod: 'P1Y',
              pricePerMonthString: r'$2.49',
              introductoryPrice: IntroductoryPrice(introPrice,
                  '\$${introPrice.toStringAsFixed(2)}', 'P1Y', 1,
                  PeriodUnit.year, 1)),
          ctx,
        );
        final o = Offering('default', 'Default', const {}, [monthly, yearly],
            annual: yearly, monthly: monthly);
        return Offerings({'default': o}, current: o);
      }

      testWidgets('Eligible intro discount: banner, sale price, struck full price, honest renewal line', (tester) async {
        final fake = FakeRevenueCatService(initialOfferings: introOfferings());
        await openPaywall(tester, fake, until: find.text(r'$9.99'));

        expect(find.byKey(const Key('paywall_limited_offer')), findsOneWidget);
        expect(find.text('LIMITED-TIME OFFER'), findsOneWidget);
        expect(find.text(r'$9.99'), findsOneWidget);
        final struck = tester.widget<Text>(find.byKey(const Key('plan_full_price_struck')));
        expect(struck.data, r'$29.99');
        expect(struck.style?.decoration, TextDecoration.lineThrough);
        expect(find.text(r'First year, then $29.99/year'), findsOneWidget);
        // 9.99 vs 12 x 4.99 = 59.88 -> 83% (like FlipaClip's sale badge).
        expect(find.text('SAVE 83%'), findsOneWidget);
        // Monthly card shows its yearly cost.
        expect(find.text(r'$59.88/year'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });

      testWidgets('Ineligible or unknown: no banner and normal price', (tester) async {
        for (final status in [
          IntroEligibilityStatus.introEligibilityStatusIneligible,
          IntroEligibilityStatus.introEligibilityStatusUnknown,
        ]) {
          final fake = FakeRevenueCatService(initialOfferings: introOfferings())
            ..trialStatus = status;
          await openPaywall(tester, fake);
          expect(find.byKey(const Key('paywall_limited_offer')), findsNothing);
          expect(find.text(r'$9.99'), findsNothing);
          expect(find.byKey(const Key('plan_full_price_struck')), findsNothing);
          expect(find.text('SAVE 50%'), findsOneWidget);
          await tester.pumpWidget(const SizedBox());
        }
      });

      testWidgets('Sale paywall still fits small phones without overflow', (tester) async {
        tester.view.devicePixelRatio = 3;
        tester.view.physicalSize = const Size(375 * 3, 667 * 3);
        addTearDown(tester.view.reset);
        await openPaywall(tester, FakeRevenueCatService(initialOfferings: introOfferings()),
            until: find.text(r'$9.99'));
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
      });

      testWidgets('Rotating pill cycles through the Pro benefits', (tester) async {
        tester.view.devicePixelRatio = 3;
        tester.view.physicalSize = const Size(393 * 3, 852 * 3);
        addTearDown(tester.view.reset);
        await openPaywall(tester, FakeRevenueCatService());
        expect(find.text('No more ads'), findsOneWidget);
        await tester.pump(RotatingFeaturePill.interval);
        await tester.pump(const Duration(milliseconds: 600));
        expect(find.text('All brushes unlocked'), findsOneWidget);
        expect(find.text('No more ads'), findsNothing);
        await tester.pump(RotatingFeaturePill.interval);
        await tester.pump(const Duration(milliseconds: 600));
        expect(find.text('Use unlimited layers'), findsOneWidget);
        await tester.pumpWidget(const SizedBox());
      });

      testWidgets('Rotating pill never shows two texts at once mid-swap', (tester) async {
        tester.view.devicePixelRatio = 3;
        tester.view.physicalSize = const Size(393 * 3, 852 * 3);
        addTearDown(tester.view.reset);
        await openPaywall(tester, FakeRevenueCatService());
        double opacityOf(String text) {
          final f = find.text(text);
          if (f.evaluate().isEmpty) return 0;
          final fades = tester.widgetList<FadeTransition>(
            find.ancestor(of: f, matching: find.byType(FadeTransition)),
          );
          return fades.fold<double>(1, (v, ft) => v * ft.opacity.value);
        }
        await tester.pump(RotatingFeaturePill.interval);
        for (int ms = 0; ms <= 520; ms += 40) {
          final double a = opacityOf('No more ads');
          final double b = opacityOf('All brushes unlocked');
          expect(a > 0.01 && b > 0.01, isFalse,
              reason: 'both visible at ${ms}ms: old=$a new=$b');
          await tester.pump(const Duration(milliseconds: 40));
        }
        expect(opacityOf('All brushes unlocked'), greaterThan(0.99));
        await tester.pumpWidget(const SizedBox());
      });
    });
  });
}
