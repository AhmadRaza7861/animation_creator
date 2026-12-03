import 'package:dummy/core/localization/app_localizations.dart';
import 'package:dummy/core/localization/translations/en_translations.dart';
import 'package:dummy/core/localization/translations/translations.dart';
import 'package:dummy/features/premium/data/premium_cache_service.dart';
import 'package:dummy/features/premium/data/revenuecat_service.dart';
import 'package:dummy/features/premium/domain/premium_state.dart';
import 'package:dummy/features/premium/presentation/providers/premium_provider.dart';
import 'package:dummy/features/premium/presentation/screens/premium_screen.dart';
import 'package:dummy/features/premium/presentation/widgets/animated_pro_button.dart';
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
    currentCustomerInfo = _proCustomerInfo();
    return currentCustomerInfo;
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

CustomerInfo _proCustomerInfo({String entitlementKey = 'pro'}) {
  const entitlement = EntitlementInfo(
    'pro',
    true,
    true,
    '2026-12-01T00:00:00Z',
    '2026-12-01T00:00:00Z',
    'clipax_pro_yearly',
    true,
    store: Store.appStore,
    periodType: PeriodType.normal,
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
  });
}
