import 'dart:io' show Platform;
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:purchases_flutter/purchases_flutter.dart';

final revenueCatServiceProvider = Provider<RevenueCatService>((ref) {
  return RevenueCatService();
});

/// Thin, testable facade over RevenueCat's [Purchases] SDK configured for iOS.
class RevenueCatService {
  static const String iosApiKey = 'appl_qJqeGFNOVIlnLCGvzVsQcSWAOgw';
  static const String proEntitlementId = 'pro';

  bool get isSupportedPlatform => !kIsWeb && Platform.isIOS;

  bool hasActiveProEntitlement(CustomerInfo info) {
    final specific = info.entitlements.all[proEntitlementId]?.isActive ?? false;
    return specific || info.entitlements.active.isNotEmpty;
  }

  Future<bool> configure() async {
    if (!isSupportedPlatform || iosApiKey.isEmpty) {
      return false;
    }
    try {
      await Purchases.setLogLevel(kDebugMode ? LogLevel.debug : LogLevel.warn);
      final alreadyConfigured = await Purchases.isConfigured;
      if (!alreadyConfigured) {
        final config = PurchasesConfiguration(iosApiKey);
        await Purchases.configure(config);
      }
      return true;
    } on MissingPluginException {
      return false;
    } catch (e, stack) {
      debugPrint('[RevenueCat] configure failed: $e\n$stack');
      return false;
    }
  }

  Future<Offerings> getOfferings() => Purchases.getOfferings();

  Future<CustomerInfo> getCustomerInfo() => Purchases.getCustomerInfo();

  Future<CustomerInfo> purchasePackage(Package package) async {
    final result = await Purchases.purchase(PurchaseParams.package(package));
    return result.customerInfo;
  }

  Future<CustomerInfo> restorePurchases() => Purchases.restorePurchases();

  /// App Store country of the signed-in Apple ID (e.g. "RUS", "USA"), read
  /// from the device by StoreKit, so it works offline. Configures RevenueCat
  /// first (required before any Purchases call). Never throws: returns null
  /// when unsupported (Android/tests) or when the device cannot answer.
  ///
  /// Pass [assumeConfigured] when RevenueCat was just configured, to skip the
  /// extra configure check.
  Future<String?> getStoreCountry({bool assumeConfigured = false}) async {
    if (!isSupportedPlatform) return null;
    try {
      if (!assumeConfigured && !await configure()) return null;
      final Storefront? storefront = await Purchases.storefront;
      return storefront?.countryCode;
    } on MissingPluginException {
      return null;
    } catch (e) {
      debugPrint('[RevenueCat] storefront lookup failed: $e');
      return null;
    }
  }

  /// Asks the App Store whether this Apple ID can still get each product's
  /// free trial / intro offer. A product's `introductoryPrice` is the same for
  /// everyone, so without this check people who already used the trial would
  /// see "3 days free" and then be charged immediately.
  ///
  /// Never throws: returns an empty map when the check is not possible, and
  /// callers then treat the trial as not available (safe default).
  Future<Map<String, IntroEligibilityStatus>> checkTrialEligibility(
    List<String> productIds,
  ) async {
    if (!isSupportedPlatform || productIds.isEmpty) return const {};
    try {
      final result =
          await Purchases.checkTrialOrIntroductoryPriceEligibility(productIds);
      return result.map((id, eligibility) => MapEntry(id, eligibility.status));
    } on MissingPluginException {
      return const {};
    } catch (e) {
      debugPrint('[RevenueCat] trial eligibility check failed: $e');
      return const {};
    }
  }

  void addCustomerInfoUpdateListener(CustomerInfoUpdateListener listener) {
    if (!isSupportedPlatform) return;
    try {
      Purchases.addCustomerInfoUpdateListener(listener);
    } on MissingPluginException {
      // Ignore in widget tests without platform channels.
    } catch (e) {
      debugPrint('[RevenueCat] addListener failed: $e');
    }
  }

  void removeCustomerInfoUpdateListener(CustomerInfoUpdateListener listener) {
    if (!isSupportedPlatform) return;
    try {
      Purchases.removeCustomerInfoUpdateListener(listener);
    } on MissingPluginException {
      // Ignore in widget tests.
    } catch (_) {}
  }
}
