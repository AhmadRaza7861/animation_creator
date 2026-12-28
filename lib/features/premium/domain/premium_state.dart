import 'package:purchases_flutter/purchases_flutter.dart';

/// Normalized plan tiers mapped dynamically from RevenueCat [PackageType].
enum SubscriptionPlanType {
  yearly,
  sixMonth,
  threeMonth,
  monthly,
  weekly,
  lifetime,
  custom,
}

extension SubscriptionPlanTypeX on SubscriptionPlanType {
  static SubscriptionPlanType fromPackageType(PackageType type) {
    switch (type) {
      case PackageType.annual:
        return SubscriptionPlanType.yearly;
      case PackageType.sixMonth:
        return SubscriptionPlanType.sixMonth;
      case PackageType.threeMonth:
        return SubscriptionPlanType.threeMonth;
      case PackageType.monthly:
        return SubscriptionPlanType.monthly;
      case PackageType.weekly:
        return SubscriptionPlanType.weekly;
      case PackageType.lifetime:
        return SubscriptionPlanType.lifetime;
      case PackageType.twoMonth:
      case PackageType.custom:
      case PackageType.unknown:
        return SubscriptionPlanType.custom;
    }
  }

  /// Resolves plan tier from [Package.packageType], StoreKit [subscriptionPeriod],
  /// or package/product identifier patterns so custom RevenueCat packages match too.
  static SubscriptionPlanType fromPackage(Package pkg) {
    final direct = fromPackageType(pkg.packageType);
    if (direct != SubscriptionPlanType.custom) {
      return direct;
    }

    final String period = (pkg.storeProduct.subscriptionPeriod ?? '').toUpperCase();
    if (period == 'P1Y' || period == 'P12M') return SubscriptionPlanType.yearly;
    if (period == 'P6M') return SubscriptionPlanType.sixMonth;
    if (period == 'P3M') return SubscriptionPlanType.threeMonth;
    if (period == 'P1M' || period == 'P30D') return SubscriptionPlanType.monthly;
    if (period == 'P1W' || period == 'P7D') return SubscriptionPlanType.weekly;

    final String hint =
        '${pkg.identifier} ${pkg.storeProduct.identifier}'.toLowerCase();
    if (hint.contains('annual') || hint.contains('year')) {
      return SubscriptionPlanType.yearly;
    }
    if (hint.contains('month')) return SubscriptionPlanType.monthly;
    if (hint.contains('week')) return SubscriptionPlanType.weekly;
    if (hint.contains('life')) return SubscriptionPlanType.lifetime;
    return SubscriptionPlanType.custom;
  }

  int get sortOrder {
    switch (this) {
      case SubscriptionPlanType.yearly:
        return 0;
      case SubscriptionPlanType.monthly:
        return 1;
      case SubscriptionPlanType.weekly:
        return 2;
      case SubscriptionPlanType.lifetime:
        return 3;
      case SubscriptionPlanType.sixMonth:
        return 4;
      case SubscriptionPlanType.threeMonth:
        return 5;
      case SubscriptionPlanType.custom:
        return 6;
    }
  }

  double get monthsEquivalent {
    switch (this) {
      case SubscriptionPlanType.yearly:
        return 12.0;
      case SubscriptionPlanType.sixMonth:
        return 6.0;
      case SubscriptionPlanType.threeMonth:
        return 3.0;
      case SubscriptionPlanType.monthly:
        return 1.0;
      case SubscriptionPlanType.weekly:
        return 1.0 / 4.333;
      case SubscriptionPlanType.lifetime:
      case SubscriptionPlanType.custom:
        return 0.0;
    }
  }
}

enum PurchaseOutcomeStatus {
  success,
  cancelled,
  pending,
  nothingToRestore,
  unavailable,
  error,
}

class PurchaseOutcome {
  final PurchaseOutcomeStatus status;
  final bool isPro;
  final String? message;

  /// True when the purchase started a free trial (per the App Store receipt).
  final bool startedTrial;

  const PurchaseOutcome({
    required this.status,
    this.isPro = false,
    this.message,
    this.startedTrial = false,
  });

  bool get isSuccess => status == PurchaseOutcomeStatus.success;
}

class PremiumState {
  final bool isPro;
  final bool isConfigured;
  final bool isLoadingOfferings;
  final bool isPurchasing;
  final bool isRestoring;
  final String? selectedPackageId;
  final List<Package> packages;
  final String? offeringsError;
  final CustomerInfo? customerInfo;

  /// App Store trial / intro-offer eligibility per store product id.
  /// Missing entry = not checked or unknown, so no trial is shown.
  final Map<String, IntroEligibilityStatus> introEligibility;

  const PremiumState({
    required this.isPro,
    required this.isConfigured,
    required this.isLoadingOfferings,
    required this.isPurchasing,
    required this.isRestoring,
    required this.selectedPackageId,
    required this.packages,
    required this.offeringsError,
    required this.customerInfo,
    this.introEligibility = const {},
  });

  factory PremiumState.initial({bool cachedIsPro = false}) {
    return PremiumState(
      isPro: cachedIsPro,
      isConfigured: false,
      isLoadingOfferings: false,
      isPurchasing: false,
      isRestoring: false,
      selectedPackageId: null,
      packages: const [],
      offeringsError: null,
      customerInfo: null,
    );
  }

  bool get isBusy => isPurchasing || isRestoring;

  /// The free trial this user will really get for [pkg], or null.
  ///
  /// Shown only when the product has a free intro offer AND the App Store
  /// confirmed this Apple ID is still eligible. Ineligible, unknown or
  /// not-yet-checked all return null, so the paywall never promises a trial
  /// the user would not receive.
  IntroductoryPrice? freeTrialFor(Package? pkg) {
    if (pkg == null) return null;
    final IntroductoryPrice? intro = pkg.storeProduct.introductoryPrice;
    if (intro == null || intro.price > 0) return null;
    if (intro.periodNumberOfUnits <= 0) return null;
    final status = introEligibility[pkg.storeProduct.identifier];
    if (status != IntroEligibilityStatus.introEligibilityStatusEligible) {
      return null;
    }
    return intro;
  }

  /// A paid introductory discount (e.g. first year at a lower price) this
  /// user will really get for [pkg], or null. Like [freeTrialFor] it needs
  /// App Store-confirmed eligibility, so the paywall never shows a sale
  /// price the user would not be charged. Nothing appears unless such an
  /// offer is set up in App Store Connect.
  IntroductoryPrice? introOfferFor(Package? pkg) {
    if (pkg == null) return null;
    final IntroductoryPrice? intro = pkg.storeProduct.introductoryPrice;
    if (intro == null || intro.price <= 0) return null;
    if (intro.price >= pkg.storeProduct.price) return null;
    final status = introEligibility[pkg.storeProduct.identifier];
    if (status != IntroEligibilityStatus.introEligibilityStatusEligible) {
      return null;
    }
    return intro;
  }

  /// True when at least one plan has a real, eligible intro discount: the
  /// paywall then shows its "limited-time offer" banner.
  bool get hasIntroOffer => packages.any((p) => introOfferFor(p) != null);

  /// Price the user pays for the plan's first full period: the intro price
  /// when an eligible discount covers exactly one plan period (e.g. first
  /// year of a yearly plan), otherwise the normal price.
  double firstPeriodPrice(Package pkg) {
    final intro = introOfferFor(pkg);
    if (intro != null && coversOnePlanPeriod(pkg, intro)) return intro.price;
    return pkg.storeProduct.price;
  }

  /// Whether [intro] lasts exactly one billing period of [pkg].
  static bool coversOnePlanPeriod(Package pkg, IntroductoryPrice intro) {
    final int units = intro.periodNumberOfUnits * (intro.cycles < 1 ? 1 : intro.cycles);
    final type = SubscriptionPlanTypeX.fromPackage(pkg);
    return switch (type) {
      SubscriptionPlanType.yearly =>
        (intro.periodUnit == PeriodUnit.year && units == 1) ||
            (intro.periodUnit == PeriodUnit.month && units == 12),
      SubscriptionPlanType.monthly =>
        intro.periodUnit == PeriodUnit.month && units == 1,
      SubscriptionPlanType.weekly =>
        intro.periodUnit == PeriodUnit.week && units == 1,
      _ => false,
    };
  }

  /// The Pro entitlement currently unlocking the app, if any.
  EntitlementInfo? get activeEntitlement {
    final info = customerInfo;
    if (info == null) return null;
    final EntitlementInfo? pro = info.entitlements.all['pro'];
    if (pro != null && pro.isActive) return pro;
    return info.entitlements.active.isEmpty
        ? null
        : info.entitlements.active.values.first;
  }

  Package? get selectedPackage {
    if (packages.isEmpty) return null;
    if (selectedPackageId != null) {
      for (final pkg in packages) {
        if (pkg.identifier == selectedPackageId) return pkg;
      }
    }
    for (final pkg in packages) {
      if (SubscriptionPlanTypeX.fromPackage(pkg) == SubscriptionPlanType.yearly) {
        return pkg;
      }
    }
    return packages.first;
  }

  Package? get monthlyBaselinePackage {
    for (final pkg in packages) {
      if (SubscriptionPlanTypeX.fromPackage(pkg) == SubscriptionPlanType.monthly) {
        return pkg;
      }
    }
    return null;
  }

  Package? get weeklyBaselinePackage {
    for (final pkg in packages) {
      if (SubscriptionPlanTypeX.fromPackage(pkg) == SubscriptionPlanType.weekly) {
        return pkg;
      }
    }
    return null;
  }

  /// Locale-safe numeric savings percentage computed from RevenueCat [StoreProduct.price].
  int? computeSavingsPercent(Package candidate) {
    final planType = SubscriptionPlanTypeX.fromPackage(candidate);
    if (planType != SubscriptionPlanType.yearly &&
        planType != SubscriptionPlanType.sixMonth &&
        planType != SubscriptionPlanType.threeMonth &&
        planType != SubscriptionPlanType.monthly) {
      return null;
    }

    final double candidatePrice = firstPeriodPrice(candidate);
    if (candidatePrice <= 0) return null;

    double? expectedFullPrice;
    final monthly = monthlyBaselinePackage;
    final weekly = weeklyBaselinePackage;

    if (monthly != null &&
        monthly.identifier != candidate.identifier &&
        monthly.storeProduct.price > 0 &&
        planType.monthsEquivalent > 1.0) {
      expectedFullPrice = monthly.storeProduct.price * planType.monthsEquivalent;
    } else if (weekly != null &&
        weekly.identifier != candidate.identifier &&
        weekly.storeProduct.price > 0) {
      final double weeks = switch (planType) {
        SubscriptionPlanType.yearly => 52.0,
        SubscriptionPlanType.sixMonth => 26.0,
        SubscriptionPlanType.threeMonth => 13.0,
        SubscriptionPlanType.monthly => 4.333,
        _ => 0.0,
      };
      if (weeks > 0) {
        expectedFullPrice = weekly.storeProduct.price * weeks;
      }
    }

    if (expectedFullPrice == null || expectedFullPrice <= candidatePrice) {
      return null;
    }

    final int pct = (((expectedFullPrice - candidatePrice) / expectedFullPrice) * 100).round();
    if (pct < 5 || pct > 95) return null;
    return pct;
  }

  PremiumState copyWith({
    bool? isPro,
    bool? isConfigured,
    bool? isLoadingOfferings,
    bool? isPurchasing,
    bool? isRestoring,
    String? selectedPackageId,
    List<Package>? packages,
    String? offeringsError,
    bool clearOfferingsError = false,
    CustomerInfo? customerInfo,
    Map<String, IntroEligibilityStatus>? introEligibility,
  }) {
    return PremiumState(
      isPro: isPro ?? this.isPro,
      isConfigured: isConfigured ?? this.isConfigured,
      isLoadingOfferings: isLoadingOfferings ?? this.isLoadingOfferings,
      isPurchasing: isPurchasing ?? this.isPurchasing,
      isRestoring: isRestoring ?? this.isRestoring,
      selectedPackageId: selectedPackageId ?? this.selectedPackageId,
      packages: packages ?? this.packages,
      offeringsError:
          clearOfferingsError ? null : (offeringsError ?? this.offeringsError),
      customerInfo: customerInfo ?? this.customerInfo,
      introEligibility: introEligibility ?? this.introEligibility,
    );
  }
}
