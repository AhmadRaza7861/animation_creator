import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:purchases_flutter/purchases_flutter.dart';
import '../../../../core/services/analytics_service.dart';
import '../../data/premium_cache_service.dart';
import '../../data/revenuecat_service.dart';
import '../../domain/premium_state.dart';

/// Separate Riverpod provider managing Clipax Pro subscriptions via RevenueCat.
final premiumProvider =
    NotifierProvider<PremiumNotifier, PremiumState>(PremiumNotifier.new);

class PremiumNotifier extends Notifier<PremiumState> {
  Future<void>? _initFuture;
  CustomerInfoUpdateListener? _customerInfoListener;
  bool _isDisposed = false;
  late RevenueCatService _service;

  @override
  PremiumState build() {
    _isDisposed = false;
    _service = ref.read(revenueCatServiceProvider);
    final RevenueCatService serviceForDispose = _service;
    ref.onDispose(() {
      _isDisposed = true;
      final listener = _customerInfoListener;
      if (listener != null) {
        serviceForDispose.removeCustomerInfoUpdateListener(listener);
        _customerInfoListener = null;
      }
    });

    // Defer async setup safely until after provider build completes.
    Future.microtask(initialize);
    return PremiumState.initial(cachedIsPro: PremiumCacheService.cachedIsPro);
  }

  /// Idempotent initialization safe to call at launch or when opening paywall.
  Future<void> initialize() {
    return _initFuture ??= _initializeInternal();
  }

  Future<void> _initializeInternal() async {
    final cached = await PremiumCacheService.loadCachedIsPro();
    if (!_isDisposed && cached != state.isPro) {
      state = state.copyWith(isPro: cached);
    }

    if (!_service.isSupportedPlatform) {
      return;
    }

    try {
      final configured = await _service.configure();
      if (_isDisposed) return;

      if (!configured) {
        _initFuture = null;
        return;
      }

      state = state.copyWith(isConfigured: true);

      _customerInfoListener ??= _onCustomerInfoUpdated;
      _service.addCustomerInfoUpdateListener(_customerInfoListener!);

      await Future.wait([
        refreshCustomerInfo(),
        loadOfferings(),
      ]);
    } catch (e, stack) {
      debugPrint('[PremiumNotifier] initialize error: $e\n$stack');
      _initFuture = null;
    }
  }

  void _onCustomerInfoUpdated(CustomerInfo info) {
    if (_isDisposed) return;
    _applyCustomerInfo(info);
  }

  Future<void> _applyCustomerInfo(CustomerInfo info) async {
    final bool active = _service.hasActiveProEntitlement(info);
    if (!_isDisposed) {
      state = state.copyWith(
        isPro: active,
        customerInfo: info,
      );
    }
    await PremiumCacheService.saveIsPro(active);
    unawaited(
      AnalyticsService.instance.setUserProperty(
        name: 'subscription_status',
        value: active ? 'pro' : 'free',
      ),
    );
  }

  Future<void> refreshCustomerInfo() async {
    if (!state.isConfigured && !await _service.configure()) return;
    try {
      final info = await _service.getCustomerInfo();
      await _applyCustomerInfo(info);
    } catch (e) {
      debugPrint('[PremiumNotifier] refreshCustomerInfo error: $e');
    }
  }

  /// Fetches live App Store offerings from RevenueCat cleanly sorted by tier.
  Future<void> loadOfferings({bool forceRefresh = false}) async {
    if (_isDisposed) return;
    if (state.isLoadingOfferings) return;
    if (state.packages.isNotEmpty && !forceRefresh) return;

    if (!_service.isSupportedPlatform) {
      return;
    }

    state = state.copyWith(
      isLoadingOfferings: true,
      clearOfferingsError: true,
    );

    try {
      if (!state.isConfigured) {
        final configured = await _service.configure();
        if (_isDisposed) return;
        if (!configured) {
          state = state.copyWith(
            isLoadingOfferings: false,
            offeringsError: 'store_unavailable',
          );
          return;
        }
        state = state.copyWith(isConfigured: true);
      }

      final offerings = await _service.getOfferings();
      if (_isDisposed) return;

      List<Package> raw = offerings.current?.availablePackages ?? const [];
      if (raw.isEmpty && offerings.all.isNotEmpty) {
        for (final offering in offerings.all.values) {
          if (offering.availablePackages.isNotEmpty) {
            raw = offering.availablePackages;
            break;
          }
        }
      }

      final sorted = List<Package>.from(raw)
        ..sort((a, b) {
          final orderA = SubscriptionPlanTypeX.fromPackage(a).sortOrder;
          final orderB = SubscriptionPlanTypeX.fromPackage(b).sortOrder;
          return orderA.compareTo(orderB);
        });

      debugPrint(
        '[RevenueCat] currentOffering="${offerings.current?.identifier}" '
        'packages=${sorted.map((p) => '${p.identifier}:${p.storeProduct.identifier}:${p.storeProduct.priceString}').toList()}',
      );

      String? nextSelected = state.selectedPackageId;
      final bool hasExisting = sorted.any((p) => p.identifier == nextSelected);
      if (!hasExisting && sorted.isNotEmpty) {
        final annual = sorted.where(
          (p) => SubscriptionPlanTypeX.fromPackage(p) == SubscriptionPlanType.yearly,
        );
        nextSelected =
            (annual.isNotEmpty ? annual.first : sorted.first).identifier;
      }

      state = state.copyWith(
        packages: sorted,
        selectedPackageId: nextSelected,
        isLoadingOfferings: false,
        offeringsError: sorted.isEmpty ? 'no_packages' : null,
      );
    } catch (e, stack) {
      debugPrint('[PremiumNotifier] loadOfferings error: $e\n$stack');
      if (_isDisposed) return;
      state = state.copyWith(
        isLoadingOfferings: false,
        offeringsError: e.toString(),
      );
    }
  }

  void selectPackage(String packageId) {
    if (_isDisposed) return;
    state = state.copyWith(selectedPackageId: packageId);
  }

  /// Initiates an App Store purchase for the currently selected [Package].
  Future<PurchaseOutcome> purchaseSelectedPackage() async {
    final pkg = state.selectedPackage;
    if (pkg == null) {
      return const PurchaseOutcome(
        status: PurchaseOutcomeStatus.unavailable,
        message: 'Subscription plans are not loaded yet.',
      );
    }
    if (state.isBusy) {
      return const PurchaseOutcome(status: PurchaseOutcomeStatus.cancelled);
    }

    state = state.copyWith(isPurchasing: true);
    try {
      final info = await _service.purchasePackage(pkg);
      await _applyCustomerInfo(info);

      final bool active = _service.hasActiveProEntitlement(info);
      if (active) {
        unawaited(
          AnalyticsService.instance.logEvent(
            name: 'pro_purchase_success',
            parameters: {
              'product_id': pkg.storeProduct.identifier,
              'package_id': pkg.identifier,
              'price': pkg.storeProduct.price,
              'currency': pkg.storeProduct.currencyCode,
            },
          ),
        );
      }

      return PurchaseOutcome(
        status: active ? PurchaseOutcomeStatus.success : PurchaseOutcomeStatus.pending,
        isPro: active,
      );
    } on PurchasesError catch (e) {
      return _mapErrorCode(e.code, fallbackMessage: e.message);
    } on PlatformException catch (e) {
      final code = PurchasesErrorHelper.getErrorCode(e);
      return _mapErrorCode(code, fallbackMessage: e.message ?? 'Purchase failed');
    } catch (e) {
      return PurchaseOutcome(
        status: PurchaseOutcomeStatus.error,
        isPro: state.isPro,
        message: e.toString(),
      );
    } finally {
      if (!_isDisposed) {
        state = state.copyWith(isPurchasing: false);
      }
    }
  }

  /// Restores prior App Store transactions ONLY upon explicit user action.
  Future<PurchaseOutcome> restorePurchases() async {
    if (state.isBusy) {
      return const PurchaseOutcome(status: PurchaseOutcomeStatus.cancelled);
    }
    if (!_service.isSupportedPlatform) {
      return const PurchaseOutcome(
        status: PurchaseOutcomeStatus.unavailable,
        message: 'In-App Purchases are available on iOS App Store builds.',
      );
    }

    state = state.copyWith(isRestoring: true);
    try {
      if (!state.isConfigured) {
        final configured = await _service.configure();
        if (!configured) {
          return const PurchaseOutcome(
            status: PurchaseOutcomeStatus.unavailable,
            message: 'Unable to connect to App Store.',
          );
        }
        state = state.copyWith(isConfigured: true);
      }

      final info = await _service.restorePurchases();
      await _applyCustomerInfo(info);

      final bool active = _service.hasActiveProEntitlement(info);
      unawaited(
        AnalyticsService.instance.logEvent(
          name: 'pro_restore_attempt',
          parameters: {'restored': active ? 1 : 0},
        ),
      );

      return PurchaseOutcome(
        status: active
            ? PurchaseOutcomeStatus.success
            : PurchaseOutcomeStatus.nothingToRestore,
        isPro: active,
      );
    } on PlatformException catch (e) {
      final code = PurchasesErrorHelper.getErrorCode(e);
      return _mapErrorCode(code, fallbackMessage: e.message ?? 'Restore failed');
    } catch (e) {
      return PurchaseOutcome(
        status: PurchaseOutcomeStatus.error,
        isPro: state.isPro,
        message: e.toString(),
      );
    } finally {
      if (!_isDisposed) {
        state = state.copyWith(isRestoring: false);
      }
    }
  }

  PurchaseOutcome _mapErrorCode(
    PurchasesErrorCode code, {
    required String fallbackMessage,
  }) {
    if (code == PurchasesErrorCode.purchaseCancelledError) {
      return PurchaseOutcome(
        status: PurchaseOutcomeStatus.cancelled,
        isPro: state.isPro,
      );
    }
    if (code == PurchasesErrorCode.paymentPendingError) {
      return PurchaseOutcome(
        status: PurchaseOutcomeStatus.pending,
        isPro: state.isPro,
        message: 'Payment is pending confirmation.',
      );
    }
    if (code == PurchasesErrorCode.networkError ||
        code == PurchasesErrorCode.offlineConnectionError) {
      return PurchaseOutcome(
        status: PurchaseOutcomeStatus.error,
        isPro: state.isPro,
        message: 'Network error. Please check your internet connection.',
      );
    }
    return PurchaseOutcome(
      status: PurchaseOutcomeStatus.error,
      isPro: state.isPro,
      message: fallbackMessage,
    );
  }
}
