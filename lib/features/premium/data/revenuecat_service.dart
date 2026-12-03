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
