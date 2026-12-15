import 'dart:io';

import 'package:dummy/core/localization/app_localizations.dart';
import 'package:dummy/core/services/remote_config_service.dart';
import 'package:dummy/core/utils/app_path_provider.dart';
import 'package:dummy/features/premium/data/premium_cache_service.dart';
import 'package:dummy/features/premium/data/pro_feature_gate.dart';
import 'package:dummy/features/premium/data/revenuecat_service.dart';
import 'package:dummy/features/premium/data/store_region_service.dart';
import 'package:dummy/features/premium/domain/premium_state.dart';
import 'package:dummy/features/premium/presentation/providers/premium_provider.dart';
import 'package:dummy/features/premium/presentation/screens/premium_screen.dart';
import 'package:dummy/features/templates/data/tutorial_access_service.dart';
import 'package:dummy/services/addHelper/ad_maniget.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:purchases_flutter/purchases_flutter.dart';

/// Subscription life-cycle scenarios that can't be forced on a real phone on
/// demand: offline launches, auto-renewal, expiry, refund, billing grace
/// period, offline purchase, and app restarts in between.
///
/// RevenueCat is replaced by [_Store], which can go offline and can push
/// customer-info updates the way the real SDK does when Apple renews or
/// expires a subscription.

PlatformException _rcError(PurchasesErrorCode code) =>
    PlatformException(code: '${code.index}', message: code.name);

class _Store extends RevenueCatService {
  bool online = true;
  CustomerInfo info = _free();
  CustomerInfoUpdateListener? listener;
  int purchaseCalls = 0;

  @override
  bool get isSupportedPlatform => true;

  @override
  Future<bool> configure() async => true;

  @override
  Future<CustomerInfo> getCustomerInfo() async {
    if (!online) throw _rcError(PurchasesErrorCode.networkError);
    return info;
  }

  @override
  Future<Offerings> getOfferings() async {
    if (!online) throw _rcError(PurchasesErrorCode.offlineConnectionError);
    return _offerings();
  }

  @override
  Future<Map<String, IntroEligibilityStatus>> checkTrialEligibility(
    List<String> productIds,
  ) async =>
      {
        for (final id in productIds)
          id: IntroEligibilityStatus.introEligibilityStatusEligible,
      };

  @override
  Future<CustomerInfo> purchasePackage(Package package) async {
    purchaseCalls++;
    if (!online) throw _rcError(PurchasesErrorCode.networkError);
    info = _pro(expires: '2027-12-13T00:00:00Z');
    return info;
  }

  @override
  Future<CustomerInfo> restorePurchases() async {
    if (!online) throw _rcError(PurchasesErrorCode.networkError);
    return info;
  }

  @override
  Future<String?> getStoreCountry({bool assumeConfigured = false}) async =>
      null;

  @override
  void addCustomerInfoUpdateListener(CustomerInfoUpdateListener l) =>
      listener = l;

  @override
  void removeCustomerInfoUpdateListener(CustomerInfoUpdateListener l) =>
      listener = null;

  /// What RevenueCat does when Apple reports a renewal / expiry / refund.
  Future<void> push(CustomerInfo next) async {
    info = next;
    listener?.call(next);
    await Future<void>.delayed(Duration.zero);
  }
}

CustomerInfo _free() => const CustomerInfo(
      EntitlementInfos({}, {}),
      {},
      [],
      [],
      [],
      '2026-01-01T00:00:00Z',
      'user',
      {},
      '2026-12-13T00:00:00Z',
    );

/// [active] false = the entitlement exists but has lapsed (expired/refunded).
CustomerInfo _pro({
  required String expires,
  bool active = true,
  bool willRenew = true,
  String? billingIssue,
  String? unsubscribed,
}) {
  final e = EntitlementInfo(
    'pro',
    active,
    willRenew,
    '2026-12-13T00:00:00Z',
    '2026-12-13T00:00:00Z',
    'clipax_pro_monthly',
    false,
    store: Store.appStore,
    periodType: PeriodType.normal,
    expirationDate: expires,
    billingIssueDetectedAt: billingIssue,
    unsubscribeDetectedAt: unsubscribed,
  );
  return CustomerInfo(
    EntitlementInfos({'pro': e}, active ? {'pro': e} : {}),
    const {},
    active ? const ['clipax_pro_monthly'] : const [],
    const ['clipax_pro_monthly'],
    const [],
    '2026-01-01T00:00:00Z',
    'user',
    const {},
    '2026-12-13T00:00:00Z',
  );
}

Offerings _offerings() {
  const ctx = PresentedOfferingContext('default', null, null);
  const monthly = Package(
    r'$rc_monthly',
    PackageType.monthly,
    StoreProduct('clipax_pro_monthly', 'Monthly', 'Pro Monthly', 4.99,
        r'$4.99', 'USD',
        subscriptionPeriod: 'P1M'),
    ctx,
  );
  const yearly = Package(
    r'$rc_annual',
    PackageType.annual,
    StoreProduct('clipax_pro_yearly', 'Yearly', 'Pro Yearly', 29.99,
        r'$29.99', 'USD',
        subscriptionPeriod: 'P1Y'),
    ctx,
  );
  const o = Offering('default', 'Default', {}, [monthly, yearly],
      annual: yearly, monthly: monthly);
  return const Offerings({'default': o}, current: o);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory docs;
  late _Store store;
  late ProviderContainer container;

  /// Starts the app's premium layer like main.dart does: cached status first
  /// (ads + locks), then RevenueCat sync, with the same isPro → AdManager /
  /// tutorial-access link MyApp.build keeps.
  Future<void> launch() async {
    await PremiumCacheService.loadCachedIsPro();
    AdManager.isProUser = PremiumCacheService.cachedIsPro;
    TutorialAccessService.instance.setPro(PremiumCacheService.cachedIsPro);
    container = ProviderContainer(
      overrides: [revenueCatServiceProvider.overrideWithValue(store)],
    );
    container.listen<bool>(premiumProvider.select((s) => s.isPro), (_, v) {
      AdManager.isProUser = v;
      TutorialAccessService.instance.setPro(v);
    }, fireImmediately: true);
    await container.read(premiumProvider.notifier).initialize();
  }

  /// Kills the app; the cache file on disk survives, memory does not.
  void quit() {
    container.dispose();
    PremiumCacheService.setMemoryCacheForTest(false);
    AdManager.isProUser = false;
    TutorialAccessService.instance.resetForTest();
  }

  bool isPro() => container.read(premiumProvider).isPro;
  bool everythingUnlocked() =>
      AdManager.isProUser &&
      !AdManager.shouldShowAds &&
      !ProFeatureGate.isSelectToolLocked &&
      !ProFeatureGate.isBrushStudioLocked &&
      !ProFeatureGate.isAutoBetweenLocked;
  bool everythingLocked() =>
      !AdManager.isProUser &&
      AdManager.shouldShowAds &&
      ProFeatureGate.isSelectToolLocked &&
      ProFeatureGate.isBrushStudioLocked &&
      ProFeatureGate.isAutoBetweenLocked;

  setUp(() async {
    docs = await Directory.systemTemp.createTemp('premium_scenarios');
    AppPathProvider.overrideDocumentsDirectory = docs;
    TutorialAccessService.debugPlatformLocksOverride = true; // act as iOS
    TutorialAccessService.instance.resetForTest();
    StoreRegionService.instance.resetForTest(storeCountry: 'USA');
    PremiumCacheService.setMemoryCacheForTest(false);
    AdManager.isProUser = false;
    RemoteConfigService.instance.setTestValues(
      isShowAds: true,
      selectToolLockEnabled: true,
      brushStudioLockEnabled: true,
    );
    store = _Store();
  });

  tearDown(() async {
    container.dispose();
    AppPathProvider.overrideDocumentsDirectory = null;
    TutorialAccessService.debugPlatformLocksOverride = null;
    TutorialAccessService.instance.resetForTest();
    StoreRegionService.instance.resetForTest();
    PremiumCacheService.setMemoryCacheForTest(false);
    AdManager.isProUser = false;
    RemoteConfigService.instance.resetTestValues();
    await docs.delete(recursive: true);
  });

  group('Pro user offline', () {
    test('stays Pro with no internet after an app restart (cache)', () async {
      store.info = _pro(expires: '2027-01-13T00:00:00Z');
      await launch();
      expect(isPro(), isTrue);
      quit();

      store.online = false; // airplane mode, then reopen the app
      await launch();
      expect(isPro(), isTrue, reason: 'offline must not drop Pro');
      expect(everythingUnlocked(), isTrue, reason: 'no ads, no locks');
      expect(container.read(premiumProvider).offeringsError, isNotNull);
    });

    test('Pro from the very first frame, before RevenueCat answers', () async {
      await PremiumCacheService.saveIsPro(true);
      PremiumCacheService.setMemoryCacheForTest(false);
      store.online = false;
      await PremiumCacheService.loadCachedIsPro();
      AdManager.isProUser = PremiumCacheService.cachedIsPro;
      expect(AdManager.shouldShowAds, isFalse,
          reason: 'startup ads must never flash for a Pro user');
      await launch();
      expect(everythingUnlocked(), isTrue);
    });

    test('free user offline stays free (cache cannot be faked to Pro)',
        () async {
      store.online = false;
      await launch();
      expect(isPro(), isFalse);
      expect(everythingLocked(), isTrue);
    });
  });

  group('Renewal and expiry', () {
    test('auto-renewal keeps Pro with no interruption', () async {
      store.info = _pro(expires: '2027-01-13T00:00:00Z');
      await launch();
      final changes = <bool>[];
      container.listen<bool>(
          premiumProvider.select((s) => s.isPro), (_, v) => changes.add(v));

      // Apple renews: same entitlement, next period.
      await store.push(_pro(expires: '2027-02-13T00:00:00Z'));
      expect(isPro(), isTrue);
      expect(changes, isEmpty, reason: 'never flips to free during renewal');
      expect(container.read(premiumProvider).activeEntitlement?.expirationDate,
          '2027-02-13T00:00:00Z');
      expect(everythingUnlocked(), isTrue);

      quit();
      await launch();
      expect(isPro(), isTrue, reason: 'renewal survives restart');
    });

    test('cancelled auto-renew: Pro until the period ends, then free',
        () async {
      store.info = _pro(expires: '2027-01-13T00:00:00Z');
      await launch();

      await store.push(_pro(
          expires: '2027-01-13T00:00:00Z',
          willRenew: false,
          unsubscribed: '2026-12-20T00:00:00Z'));
      expect(isPro(), isTrue, reason: 'paid period still running');
      expect(everythingUnlocked(), isTrue);

      await store.push(_pro(
          expires: '2027-01-13T00:00:00Z', active: false, willRenew: false));
      expect(isPro(), isFalse);
      expect(everythingLocked(), isTrue, reason: 'ads + locks come back');

      quit();
      await launch();
      expect(isPro(), isFalse, reason: 'expired status saved to disk');
      expect(PremiumCacheService.cachedIsPro, isFalse);
    });

    test('expired while the app was closed: next launch is free', () async {
      store.info = _pro(expires: '2027-01-13T00:00:00Z');
      await launch();
      quit();

      store.info = _pro(expires: '2027-01-13T00:00:00Z', active: false);
      await launch();
      expect(isPro(), isFalse);
      expect(everythingLocked(), isTrue);
    });

    test('billing problem (grace period) keeps Pro while Apple retries',
        () async {
      store.info = _pro(expires: '2027-01-13T00:00:00Z');
      await launch();
      await store.push(_pro(
          expires: '2027-01-19T00:00:00Z',
          billingIssue: '2027-01-13T00:00:00Z'));
      expect(isPro(), isTrue);
    });

    test('refund / revoke removes Pro immediately', () async {
      store.info = _pro(expires: '2027-01-13T00:00:00Z');
      await launch();
      await store.push(_free());
      expect(isPro(), isFalse);
      expect(everythingLocked(), isTrue);
    });

    test('re-subscribing after expiry unlocks again', () async {
      store.info = _pro(expires: '2027-01-13T00:00:00Z', active: false);
      await launch();
      expect(isPro(), isFalse);
      final out =
          await container.read(premiumProvider.notifier).purchaseSelectedPackage();
      expect(out.status, PurchaseOutcomeStatus.success);
      expect(everythingUnlocked(), isTrue);
    });
  });

  group('Buying and restoring with no internet', () {
    test('purchase offline: clear network error, user stays free',
        () async {
      await launch(); // online: plans loaded
      store.online = false;
      final out =
          await container.read(premiumProvider.notifier).purchaseSelectedPackage();
      expect(out.status, PurchaseOutcomeStatus.error);
      expect(out.message, contains('Network'));
      expect(isPro(), isFalse);
      expect(container.read(premiumProvider).isPurchasing, isFalse,
          reason: 'button must not stay spinning');
    });

    test('restore offline: error, Pro user keeps Pro', () async {
      store.info = _pro(expires: '2027-01-13T00:00:00Z');
      await launch();
      store.online = false;
      final out =
          await container.read(premiumProvider.notifier).restorePurchases();
      expect(out.status, PurchaseOutcomeStatus.error);
      expect(isPro(), isTrue);
      expect(container.read(premiumProvider).isRestoring, isFalse);
    });

    test('plans fail offline, load after internet returns', () async {
      store.online = false;
      await launch();
      final n = container.read(premiumProvider.notifier);
      expect(container.read(premiumProvider).packages, isEmpty);
      expect((await n.purchaseSelectedPackage()).status,
          PurchaseOutcomeStatus.unavailable);
      expect(store.purchaseCalls, 0);

      store.online = true;
      await n.loadOfferings(forceRefresh: true);
      expect(container.read(premiumProvider).packages, hasLength(2));
      expect(container.read(premiumProvider).offeringsError, isNull);
    });
  });

  group('Russian users through the subscription life-cycle', () {
    test('expired Russian user gets the ad flow back, never the hard locks',
        () async {
      StoreRegionService.instance.resetForTest(storeCountry: 'RUS');
      store.info = _pro(expires: '2027-01-13T00:00:00Z');
      await launch();
      expect(everythingUnlocked(), isTrue);

      await store.push(_pro(expires: '2027-01-13T00:00:00Z', active: false));
      expect(isPro(), isFalse);
      expect(ProFeatureGate.isSelectToolLocked, isFalse);
      expect(ProFeatureGate.isBrushStudioLocked, isFalse);
      expect(ProFeatureGate.isAutoBetweenLocked, isTrue,
          reason: 'Auto Between keeps the rewarded-ad option for Russia');
      expect(AdManager.shouldShowAds, isTrue);
    });
  });

  testWidgets('Pro screen offline shows Retry, then loads plans',
      (tester) async {
    store.online = false;
    final c = ProviderContainer(
      overrides: [revenueCatServiceProvider.overrideWithValue(store)],
    );
    container = c;
    await tester.pumpWidget(UncontrolledProviderScope(
      container: c,
      child: MaterialApp(
        localizationsDelegates: const [
          AppLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        supportedLocales: AppLocalizations.supportedLocales,
        home: const PremiumScreen(),
      ),
    ));
    await tester.runAsync(() => Future<void>.delayed(
        const Duration(milliseconds: 50)));
    await tester.pump(const Duration(milliseconds: 500));
    final retry = find.text(
        AppLocalizations(const Locale('en')).translate('proRetryLoad'));
    expect(retry, findsOneWidget);
    expect(tester.takeException(), isNull);

    store.online = true;
    await tester.tap(retry);
    await tester.runAsync(() => Future<void>.delayed(
        const Duration(milliseconds: 50)));
    await tester.pump(const Duration(milliseconds: 500));
    expect(retry, findsNothing);
    expect(c.read(premiumProvider).packages, hasLength(2));
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 5));
  });
}
