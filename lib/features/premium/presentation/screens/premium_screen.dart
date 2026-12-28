import 'dart:async';
import 'dart:io' show Platform;
import 'dart:math' as math;
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:purchases_flutter/purchases_flutter.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../../core/localization/app_localizations.dart';
import '../../../../core/services/analytics_service.dart';
import '../../../settings/presentation/screens/privacy_policy_screen.dart';
import '../../../settings/presentation/screens/terms_of_service_screen.dart';
import '../../domain/premium_state.dart';
import '../providers/premium_provider.dart';
import '../widgets/premium_hero_stage.dart';

/// Flagship animated paywall screen for Clipax Pro powered by RevenueCat.
class PremiumScreen extends ConsumerStatefulWidget {
  const PremiumScreen({super.key});

  static Future<void> show(BuildContext context) {
    return Navigator.of(context).push(
      PageRouteBuilder<void>(
        fullscreenDialog: true,
        transitionDuration: const Duration(milliseconds: 380),
        reverseTransitionDuration: const Duration(milliseconds: 280),
        pageBuilder: (context, animation, secondaryAnimation) =>
            const PremiumScreen(),
        transitionsBuilder: (context, animation, secondaryAnimation, child) {
          final curved = CurvedAnimation(
            parent: animation,
            curve: Curves.easeOutCubic,
          );
          return FadeTransition(
            opacity: curved,
            child: SlideTransition(
              position: Tween<Offset>(
                begin: const Offset(0, 0.06),
                end: Offset.zero,
              ).animate(curved),
              child: child,
            ),
          );
        },
      ),
    );
  }

  @override
  ConsumerState<PremiumScreen> createState() => _PremiumScreenState();
}

class _PremiumScreenState extends ConsumerState<PremiumScreen>
    with TickerProviderStateMixin {
  late final AnimationController _entranceController;
  late final AnimationController _shimmerController;
  bool _justUnlocked = false;

  @override
  void initState() {
    super.initState();
    AnalyticsService.instance.logScreenView(screenName: 'PremiumScreen');

    _entranceController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 800),
    )..forward();

    _shimmerController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2200),
    )..repeat();

    Future.microtask(() {
      if (!mounted) return;
      final notifier = ref.read(premiumProvider.notifier);
      notifier.initialize();
      if (!ref.read(premiumProvider).isLoadingOfferings) {
        notifier.loadOfferings(forceRefresh: true);
      }
    });
  }

  @override
  void dispose() {
    _entranceController.dispose();
    _shimmerController.dispose();
    super.dispose();
  }

  Widget _staggered(int step, Widget child) {
    final double start = (step * 0.11).clamp(0.0, 0.7);
    final double end = (start + 0.4).clamp(0.0, 1.0);
    final anim = CurvedAnimation(
      parent: _entranceController,
      curve: Interval(start, end, curve: Curves.easeOutCubic),
    );
    return AnimatedBuilder(
      animation: anim,
      builder: (context, inner) {
        return Opacity(
          opacity: anim.value,
          child: Transform.translate(
            offset: Offset(0, 18 * (1 - anim.value)),
            child: inner,
          ),
        );
      },
      child: child,
    );
  }

  Future<void> _handleSubscribe() async {
    HapticFeedback.mediumImpact();
    final outcome = await ref
        .read(premiumProvider.notifier)
        .purchaseSelectedPackage();
    if (!mounted) return;

    switch (outcome.status) {
      case PurchaseOutcomeStatus.success:
        setState(() => _justUnlocked = true);
        HapticFeedback.heavyImpact();
        _showToastBanner(
          context.tr(
            outcome.startedTrial
                ? 'proTrialStartedMessage'
                : 'proWelcomeMessage',
          ),
          isSuccess: true,
        );
        await Future<void>.delayed(const Duration(milliseconds: 1150));
        if (mounted) {
          Navigator.of(context).pop();
        }
        break;
      case PurchaseOutcomeStatus.cancelled:
        break;
      case PurchaseOutcomeStatus.pending:
        _showToastBanner(
          outcome.message ?? context.tr('proPurchasePending'),
          isSuccess: false,
        );
        break;
      case PurchaseOutcomeStatus.nothingToRestore:
      case PurchaseOutcomeStatus.unavailable:
      case PurchaseOutcomeStatus.error:
        _showToastBanner(
          outcome.message ?? context.tr('proPurchaseFailed'),
          isSuccess: false,
        );
        break;
    }
  }

  Future<void> _handleRestore() async {
    HapticFeedback.lightImpact();
    final outcome = await ref.read(premiumProvider.notifier).restorePurchases();
    if (!mounted) return;

    switch (outcome.status) {
      case PurchaseOutcomeStatus.success:
        setState(() => _justUnlocked = true);
        _showToastBanner(context.tr('proRestoreSuccess'), isSuccess: true);
        break;
      case PurchaseOutcomeStatus.nothingToRestore:
        _showToastBanner(context.tr('proNothingToRestore'), isSuccess: false);
        break;
      case PurchaseOutcomeStatus.cancelled:
        break;
      case PurchaseOutcomeStatus.pending:
      case PurchaseOutcomeStatus.unavailable:
      case PurchaseOutcomeStatus.error:
        _showToastBanner(
          outcome.message ?? context.tr('proRestoreFailed'),
          isSuccess: false,
        );
        break;
    }
  }

  Future<void> _openPrivacyPolicy() async {
    if (!kIsWeb && Platform.isIOS) {
      final Uri uri = Uri.parse(
        'https://nextgenappsmaker.blogspot.com/p/privacy-policy-nextgen-apps-maker.html',
      );
      try {
        final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
        if (!ok) {
          await launchUrl(uri);
        }
        return;
      } catch (e) {
        debugPrint('[PremiumScreen] Privacy URL launch failed: $e');
      }
    }
    if (!mounted) return;
    Navigator.of(
      context,
    ).push(MaterialPageRoute(builder: (_) => const PrivacyPolicyScreen()));
  }

  Future<void> _openTerms() async {
    if (!mounted) return;
    Navigator.of(
      context,
    ).push(MaterialPageRoute(builder: (_) => const TermsOfServiceScreen()));
  }

  Future<void> _openManageSubscriptions() async {
    final Uri uri = Uri.parse('https://apps.apple.com/account/subscriptions');
    try {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (e) {
      debugPrint('[PremiumScreen] Manage subscriptions URL failed: $e');
    }
  }

  void _showToastBanner(String message, {required bool isSuccess}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          backgroundColor: isSuccess
              ? const Color(0xFF059669)
              : const Color(0xFF1E293B),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
          content: Text(
            message,
            style: const TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(premiumProvider);
    final selectedPkg = state.selectedPackage;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: const Color(0xFF0B0F1A),
        body: Container(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              colors: [Color(0xFF0B0F1A), Color(0xFF14182B), Color(0xFF1D1128)],
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
            ),
          ),
          child: SafeArea(
            child: Column(
              children: [
                // Top bar: Close button only
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 4, 12, 0),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      IconButton(
                        onPressed: state.isBusy
                            ? null
                            : () => Navigator.of(context).maybePop(),
                        tooltip: MaterialLocalizations.of(
                          context,
                        ).closeButtonTooltip,
                        icon: Container(
                          width: 34,
                          height: 34,
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.10),
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: Colors.white.withValues(alpha: 0.14),
                            ),
                          ),
                          child: const Icon(
                            Icons.close_rounded,
                            color: Colors.white70,
                            size: 19,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),

                // Main body: fits the whole paywall on one screen. The hero
                // takes only the space left over (and hides when there is
                // too little); it scrolls only if even that cannot fit
                // (tiny phones or very large accessibility text).
                Expanded(
                  child: CustomScrollView(
                    physics: const ClampingScrollPhysics(),
                    slivers: [
                      SliverFillRemaining(
                        hasScrollBody: false,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 20),
                          child: Column(
                            children: [
                              // 1. Live Motion Hero Stage (flexible height)
                              Expanded(
                                child: _FlexibleHero(
                                  isCelebrating: _justUnlocked || state.isPro,
                                ),
                              ),

                              // 2. Bold Headline & Subtitle
                              _staggered(
                                0,
                                Column(
                                  children: [
                                    ShaderMask(
                                      shaderCallback: (bounds) {
                                        return const LinearGradient(
                                          colors: [
                                            Colors.white,
                                            Color(0xFFFDE68A),
                                            Color(0xFFFF9318),
                                          ],
                                        ).createShader(bounds);
                                      },
                                      child: Text(
                                        state.isPro
                                            ? context.tr('proActiveTitle')
                                            : context.tr('proScreenTitle'),
                                        textAlign: TextAlign.center,
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontSize: 26,
                                          fontWeight: FontWeight.w900,
                                          letterSpacing: -0.6,
                                          height: 1.15,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(height: 8),
                                    Text(
                                      state.isPro
                                          ? context.tr('proActiveSubtitle')
                                          : context.tr('proScreenSubtitle'),
                                      textAlign: TextAlign.center,
                                      style: TextStyle(
                                        color: Colors.white.withValues(
                                          alpha: 0.76,
                                        ),
                                        fontSize: 13.5,
                                        fontWeight: FontWeight.w500,
                                        height: 1.35,
                                      ),
                                    ),
                                    // Short phones (e.g. iPhone SE) skip the pill so the whole
                                    // paywall still fits without scrolling.
                                    if (!state.isPro &&
                                        MediaQuery.sizeOf(context).height >=
                                            RotatingFeaturePill.minScreenHeight) ...[
                                      const SizedBox(height: 10),
                                      const RotatingFeaturePill(),
                                    ],
                                  ],
                                ),
                              ),
                              const SizedBox(height: 14),

                              // 3. Benefits 2x2 Glass Grid
                              _staggered(1, _buildBenefitsGrid()),
                              const SizedBox(height: 18),

                              // 4. Subscription Plans or Active Status
                              _staggered(
                                2,
                                state.isPro
                                    ? _buildActiveProCard(state)
                                    : _buildPlansSection(state),
                              ),
                              const SizedBox(height: 8),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),

                // 5. Sticky CTA: always visible, whatever the screen height.
                if (!state.isPro)
                  _staggered(3, _buildCtaArea(state, selectedPkg)),

                // App Store Required Footer: Terms | Restore | Privacy
                _buildLegalFooter(state),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildBenefitsGrid() {
    return Column(
      children: [
        Row(
          children: [
            Expanded(
              child: _BenefitGlassTile(
                icon: Icons.block_rounded,
                accentColor: const Color(0xFFEC4899),
                title: context.tr('proBenefitNoAds'),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _BenefitGlassTile(
                icon: Icons.layers_rounded,
                accentColor: const Color(0xFFFF9318),
                title: context.tr('proBenefitUnlimited'),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: _BenefitGlassTile(
                icon: Icons.hd_rounded,
                accentColor: const Color(0xFF38BDF8),
                title: context.tr('proBenefitExport'),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _BenefitGlassTile(
                icon: Icons.auto_awesome_rounded,
                accentColor: const Color(0xFF10B981),
                title: context.tr('proBenefitAcademy'),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildCtaArea(PremiumState state, Package? selectedPkg) {
    final IntroductoryPrice? trial = state.freeTrialFor(selectedPkg);
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 4),
      decoration: BoxDecoration(
        border: Border(
          top: BorderSide(color: Colors.white.withValues(alpha: 0.07)),
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          _BeastCtaButton(
            shimmer: _shimmerController,
            label: _ctaLabel(context, state, selectedPkg),
            isLoading: state.isPurchasing,
            isEnabled: selectedPkg != null && !state.isBusy,
            onTap: _handleSubscribe,
          ),
          AnimatedSize(
            duration: const Duration(milliseconds: 200),
            curve: Curves.easeOutCubic,
            child: trial == null
                ? const SizedBox(width: double.infinity)
                : Padding(
                    padding: const EdgeInsets.only(top: 9),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Icon(
                          Icons.check_circle_rounded,
                          size: 15,
                          color: Color(0xFF34D399),
                        ),
                        const SizedBox(width: 6),
                        Flexible(
                          child: Text(
                            context.tr('proNoPaymentNow'),
                            style: const TextStyle(
                              color: Color(0xFF6EE7B7),
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
          ),
          const SizedBox(height: 7),
          Text(
            _billingDisclosure(context, state, selectedPkg),
            textAlign: TextAlign.center,
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.54),
              fontSize: 11.5,
              height: 1.35,
            ),
          ),
        ],
      ),
    );
  }

  /// Active-plan details: trial end, renewal or expiry date. Lifetime and
  /// unknown dates show nothing extra.
  String? _activePlanStatus(PremiumState state) {
    final EntitlementInfo? ent = state.activeEntitlement;
    final String? raw = ent?.expirationDate;
    if (ent == null || raw == null) return null;
    final DateTime? date = DateTime.tryParse(raw)?.toLocal();
    if (date == null) return null;
    final String formatted = MaterialLocalizations.of(
      context,
    ).formatMediumDate(date);
    if (ent.periodType == PeriodType.trial) {
      return context.tr('proTrialActiveNote', {'date': formatted});
    }
    return context.tr(ent.willRenew ? 'proRenewsOn' : 'proExpiresOn', {
      'date': formatted,
    });
  }

  Widget _buildActiveProCard(PremiumState state) {
    final String? status = _activePlanStatus(state);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            const Color(0xFF10B981).withValues(alpha: 0.20),
            const Color(0xFF0F172A).withValues(alpha: 0.85),
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(
          color: const Color(0xFF10B981).withValues(alpha: 0.55),
          width: 1.5,
        ),
      ),
      child: Column(
        children: [
          const Icon(
            Icons.verified_user_rounded,
            color: Color(0xFF34D399),
            size: 36,
          ),
          const SizedBox(height: 10),
          Text(
            context.tr('proActiveTitle'),
            style: const TextStyle(
              color: Colors.white,
              fontSize: 18,
              fontWeight: FontWeight.w800,
            ),
          ),
          if (status != null) ...[
            const SizedBox(height: 6),
            Text(
              status,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: Colors.white.withValues(alpha: 0.72),
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
          const SizedBox(height: 14),
          OutlinedButton.icon(
            onPressed: _openManageSubscriptions,
            style: OutlinedButton.styleFrom(
              foregroundColor: const Color(0xFFFDE68A),
              side: BorderSide(
                color: const Color(0xFFFBBF24).withValues(alpha: 0.6),
              ),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 11),
            ),
            icon: const Icon(Icons.open_in_new_rounded, size: 17),
            label: Text(
              context.tr('proManageSubscription'),
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPlansSection(PremiumState state) {
    if (state.isLoadingOfferings && state.packages.isEmpty) {
      return Column(
        children: [
          _buildPlanSkeleton(),
          const SizedBox(height: 12),
          _buildPlanSkeleton(),
        ],
      );
    }

    if (state.packages.isEmpty) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.06),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: Colors.white.withValues(alpha: 0.14)),
        ),
        child: Column(
          children: [
            Icon(
              Icons.cloud_off_rounded,
              color: Colors.white.withValues(alpha: 0.7),
              size: 30,
            ),
            const SizedBox(height: 10),
            Text(
              context.tr('proPlansUnavailable'),
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w700,
                fontSize: 14.5,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              context.tr('proPlansUnavailableHint'),
              textAlign: TextAlign.center,
              style: TextStyle(
                color: Colors.white.withValues(alpha: 0.64),
                fontSize: 12,
              ),
            ),
            const SizedBox(height: 14),
            ElevatedButton.icon(
              onPressed: () {
                ref
                    .read(premiumProvider.notifier)
                    .loadOfferings(forceRefresh: true);
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFFFF9318),
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              icon: const Icon(Icons.refresh_rounded, size: 18),
              label: Text(
                context.tr('proRetryLoad'),
                style: const TextStyle(fontWeight: FontWeight.w800),
              ),
            ),
          ],
        ),
      );
    }

    final selected = state.selectedPackage;
    return Column(
      children: [
        if (state.hasIntroOffer) ...[
          const _LimitedOfferBanner(),
          const SizedBox(height: 14),
        ],
        for (int idx = 0; idx < state.packages.length; idx++) ...[
          if (idx > 0) const SizedBox(height: 14),
          _AnimatedPlanCard(
            package: state.packages[idx],
            isSelected: selected?.identifier == state.packages[idx].identifier,
            savingsPercent: state.computeSavingsPercent(state.packages[idx]),
            freeTrial: state.freeTrialFor(state.packages[idx]),
            introOffer: state.introOfferFor(state.packages[idx]),
            shimmerAnimation: _shimmerController,
            onTap: () {
              HapticFeedback.selectionClick();
              ref
                  .read(premiumProvider.notifier)
                  .selectPackage(state.packages[idx].identifier);
            },
          ),
        ],
      ],
    );
  }

  Widget _buildPlanSkeleton() {
    return AnimatedBuilder(
      animation: _shimmerController,
      builder: (context, _) {
        final double shift = _shimmerController.value;
        return Container(
          height: 76,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            gradient: LinearGradient(
              colors: [
                Colors.white.withValues(alpha: 0.05),
                Colors.white.withValues(alpha: 0.12),
                Colors.white.withValues(alpha: 0.05),
              ],
              stops: [
                (shift - 0.3).clamp(0.0, 1.0),
                shift.clamp(0.0, 1.0),
                (shift + 0.3).clamp(0.0, 1.0),
              ],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            border: Border.all(color: Colors.white.withValues(alpha: 0.10)),
          ),
        );
      },
    );
  }

  Widget _buildLegalFooter(PremiumState state) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
        children: [
          Expanded(
            child: InkWell(
              onTap: _openTerms,
              borderRadius: BorderRadius.circular(8),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Text(
                  context.tr('termsOfService'),
                  textAlign: TextAlign.center,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.62),
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
          ),
          Text(
            '|',
            style: TextStyle(color: Colors.white.withValues(alpha: 0.25)),
          ),
          Expanded(
            child: InkWell(
              onTap: state.isBusy ? null : _handleRestore,
              borderRadius: BorderRadius.circular(8),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: state.isRestoring
                    ? const Center(
                        child: SizedBox(
                          width: 14,
                          height: 14,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Color(0xFFFBBF24),
                          ),
                        ),
                      )
                    : Text(
                        context.tr('proRestorePurchases'),
                        textAlign: TextAlign.center,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Color(0xFFFDE68A),
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
              ),
            ),
          ),
          Text(
            '|',
            style: TextStyle(color: Colors.white.withValues(alpha: 0.25)),
          ),
          Expanded(
            child: InkWell(
              onTap: _openPrivacyPolicy,
              borderRadius: BorderRadius.circular(8),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Text(
                  context.tr('privacyPolicy'),
                  textAlign: TextAlign.center,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.62),
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  String _ctaLabel(BuildContext context, PremiumState state, Package? pkg) {
    return state.freeTrialFor(pkg) != null
        ? context.tr('proStartFreeTrial')
        : context.tr('proContinueButton');
  }

  /// App Store disclosure under the button. With a trial it states the trial
  /// length, the price charged afterwards and how to avoid the charge.
  String _billingDisclosure(
    BuildContext context,
    PremiumState state,
    Package? pkg,
  ) {
    if (pkg == null) return context.tr('proCancelAnytime');
    final planType = SubscriptionPlanTypeX.fromPackage(pkg);
    if (planType == SubscriptionPlanType.lifetime) {
      return context.tr('proLifetimeNote', {
        'price': pkg.storeProduct.priceString,
      });
    }
    final String price = priceWithPeriod(context, planType, pkg.storeProduct);
    final IntroductoryPrice? trial = state.freeTrialFor(pkg);
    if (trial != null) {
      final int? days = trialDays(trial);
      return days != null
          ? context.tr('proTrialRenewNote', {'count': '$days', 'price': price})
          : context.tr('proTrialRenewNoteGeneric', {'price': price});
    }
    return context.tr('proAutoRenewNote', {'price': price});
  }
}

/// Trial length in days for day/week trials; null for month/year trials,
/// which are described without a day count.
int? trialDays(IntroductoryPrice trial) {
  final int n = trial.periodNumberOfUnits;
  switch (trial.periodUnit) {
    case PeriodUnit.day:
      return n;
    case PeriodUnit.week:
      return n * 7;
    case PeriodUnit.month:
    case PeriodUnit.year:
    case PeriodUnit.unknown:
      return null;
  }
}

/// "$29.99/year", "$4.99/month"... Plans without a simple period keep the
/// bare store price.
String priceWithPeriod(
  BuildContext context,
  SubscriptionPlanType type,
  StoreProduct product,
) {
  final String? periodKey = switch (type) {
    SubscriptionPlanType.yearly => 'proPeriodYear',
    SubscriptionPlanType.monthly => 'proPeriodMonth',
    SubscriptionPlanType.weekly => 'proPeriodWeek',
    _ => null,
  };
  return periodKey == null
      ? product.priceString
      : '${product.priceString}/${context.tr(periodKey)}';
}

/// Hero animation that uses only the height left over by the rest of the
/// paywall: scales down to fit, and hides when the space is too small to
/// look good. Reports zero intrinsic height so the paywall measures itself
/// without the hero (the hero never forces scrolling).
class _FlexibleHero extends StatelessWidget {
  final bool isCelebrating;

  const _FlexibleHero({required this.isCelebrating});

  static const double _designWidth = 360;
  static const double _designHeight = 176;
  static const double _minVisibleHeight = 80;

  @override
  Widget build(BuildContext context) {
    return _ZeroIntrinsicHeight(
      child: LayoutBuilder(
        builder: (context, constraints) {
          if (constraints.maxHeight < _minVisibleHeight) {
            return const SizedBox.shrink();
          }
          return Center(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: SizedBox(
                width: _designWidth,
                height: _designHeight,
                child: PremiumHeroStage(isCelebrating: isCelebrating),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _ZeroIntrinsicHeight extends SingleChildRenderObjectWidget {
  const _ZeroIntrinsicHeight({required super.child});

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderZeroIntrinsicHeight();
}

class _RenderZeroIntrinsicHeight extends RenderProxyBox {
  @override
  double computeMinIntrinsicHeight(double width) => 0;

  @override
  double computeMaxIntrinsicHeight(double width) => 0;

  @override
  double computeMinIntrinsicWidth(double height) => 0;

  @override
  double computeMaxIntrinsicWidth(double height) => 0;
}

class _BenefitGlassTile extends StatelessWidget {
  final IconData icon;
  final Color accentColor;
  final String title;

  const _BenefitGlassTile({
    required this.icon,
    required this.accentColor,
    required this.title,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: accentColor.withValues(alpha: 0.30),
          width: 1.1,
        ),
      ),
      child: Row(
        children: [
          Container(
            width: 30,
            height: 30,
            decoration: BoxDecoration(
              color: accentColor.withValues(alpha: 0.18),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, color: accentColor, size: 17),
          ),
          const SizedBox(width: 9),
          Expanded(
            child: Text(
              title,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 12,
                fontWeight: FontWeight.w700,
                height: 1.2,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _AnimatedPlanCard extends StatelessWidget {
  final Package package;
  final bool isSelected;
  final int? savingsPercent;

  /// Eligible paid intro discount (e.g. first year cheaper), or null.
  final IntroductoryPrice? introOffer;
  final IntroductoryPrice? freeTrial;
  final Animation<double> shimmerAnimation;
  final VoidCallback onTap;

  const _AnimatedPlanCard({
    required this.package,
    required this.isSelected,
    required this.savingsPercent,
    this.introOffer,
    required this.freeTrial,
    required this.shimmerAnimation,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final planType = SubscriptionPlanTypeX.fromPackage(package);
    final StoreProduct product = package.storeProduct;
    final String planTitle = _localizedPlanTitle(context, planType, product);
    final String? trialLabel = _trialBadgeLabel(context, freeTrial);
    final int? trialLength = freeTrial == null ? null : trialDays(freeTrial!);
    // With a trial, say plainly what happens after it ends.
    final IntroductoryPrice? intro = trialLength == null ? introOffer : null;
    final bool introIsFirstYear = intro != null &&
        PremiumState.coversOnePlanPeriod(package, intro) &&
        planType == SubscriptionPlanType.yearly;
    final String planSubtitle = trialLength != null
        ? context.tr('proTrialThenPrice', {
            'count': '$trialLength',
            'price': priceWithPeriod(context, planType, product),
          })
        : intro != null
        ? context.tr(introIsFirstYear ? 'proIntroFirstYear' : 'proIntroThen', {
            'price': priceWithPeriod(context, planType, product),
          })
        : _planSubtitle(context, planType, product);

    return GestureDetector(
      onTap: onTap,
      child: AnimatedScale(
        scale: isSelected ? 1.015 : 1.0,
        duration: const Duration(milliseconds: 180),
        curve: Curves.easeOutCubic,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            AnimatedBuilder(
              animation: shimmerAnimation,
              builder: (context, child) {
                return Container(
                  padding: EdgeInsets.all(isSelected ? 2.0 : 1.1),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(20),
                    gradient: isSelected
                        ? SweepGradient(
                            center: Alignment.center,
                            transform: GradientRotation(
                              shimmerAnimation.value * 2 * math.pi,
                            ),
                            colors: const [
                              Color(0xFFFFB038),
                              Color(0xFFFF5E28),
                              Color(0xFFEC4899),
                              Color(0xFFFFB038),
                            ],
                          )
                        : null,
                    color: isSelected
                        ? null
                        : Colors.white.withValues(alpha: 0.14),
                    boxShadow: isSelected
                        ? [
                            BoxShadow(
                              color: const Color(
                                0xFFFF7A1A,
                              ).withValues(alpha: 0.28),
                              blurRadius: 18,
                              offset: const Offset(0, 6),
                            ),
                          ]
                        : null,
                  ),
                  child: child,
                );
              },
              child: Container(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 13),
                decoration: BoxDecoration(
                  color: isSelected
                      ? const Color(0xFF1B1930)
                      : const Color(0xFF131829),
                  borderRadius: BorderRadius.circular(18.5),
                ),
                child: Row(
                  children: [
                    // Animated radio indicator
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 180),
                      width: 22,
                      height: 22,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: isSelected
                            ? const LinearGradient(
                                colors: [Color(0xFFFF9318), Color(0xFFFF5E28)],
                              )
                            : null,
                        border: isSelected
                            ? null
                            : Border.all(
                                color: Colors.white.withValues(alpha: 0.35),
                                width: 1.6,
                              ),
                      ),
                      child: isSelected
                          ? const Icon(
                              Icons.check_rounded,
                              color: Colors.white,
                              size: 14,
                            )
                          : null,
                    ),
                    const SizedBox(width: 12),

                    // Plan name + subtitle
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            planTitle,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 16,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            planSubtitle,
                            style: TextStyle(
                              color: trialLength != null || intro != null
                                  ? const Color(0xFF6EE7B7)
                                  : Colors.white.withValues(alpha: 0.66),
                              fontSize: 12,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ],
                      ),
                    ),

                    // Store Price
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        if (intro != null)
                          Text(
                            product.priceString,
                            key: const Key('plan_full_price_struck'),
                            style: TextStyle(
                              color: Colors.white.withValues(alpha: 0.5),
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              decoration: TextDecoration.lineThrough,
                              decorationColor: Colors.white70,
                            ),
                          ),
                        Text(
                          intro?.priceString ?? product.priceString,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 18,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                        if (product.pricePerYearString != null &&
                            planType == SubscriptionPlanType.monthly)
                          Text(
                            '${product.pricePerYearString}/${context.tr('proPeriodYear')}',
                            style: TextStyle(
                              color: Colors.white.withValues(alpha: 0.55),
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        if (intro == null &&
                            product.pricePerMonthString != null &&
                            planType == SubscriptionPlanType.yearly)
                          Text(
                            '${product.pricePerMonthString}/${context.tr('proPeriodMonth')}',
                            style: const TextStyle(
                              color: Color(0xFFFDE68A),
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ),

            // Top-Left Dynamic Savings Pill
            if (savingsPercent != null && savingsPercent! > 0)
              Positioned(
                top: -10,
                left: 16,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [Color(0xFFFBBF24), Color(0xFFFF9318)],
                    ),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    context.tr('proSavePercent', {'pct': '$savingsPercent'}),
                    style: const TextStyle(
                      color: Color(0xFF0F172A),
                      fontSize: 10.5,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 0.4,
                    ),
                  ),
                ),
              ),

            // Top-Right Introductory Free Trial Pill
            if (trialLabel != null)
              Positioned(
                top: -10,
                right: 16,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [Color(0xFF10B981), Color(0xFF06B6D4)],
                    ),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    trialLabel,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 10.5,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  String _localizedPlanTitle(
    BuildContext context,
    SubscriptionPlanType type,
    StoreProduct product,
  ) {
    switch (type) {
      case SubscriptionPlanType.yearly:
        return context.tr('proPlanYearly');
      case SubscriptionPlanType.monthly:
        return context.tr('proPlanMonthly');
      case SubscriptionPlanType.weekly:
        return context.tr('proPlanWeekly');
      case SubscriptionPlanType.lifetime:
        return context.tr('proPlanLifetime');
      case SubscriptionPlanType.sixMonth:
      case SubscriptionPlanType.threeMonth:
      case SubscriptionPlanType.custom:
        return product.title;
    }
  }

  String _planSubtitle(
    BuildContext context,
    SubscriptionPlanType type,
    StoreProduct product,
  ) {
    switch (type) {
      case SubscriptionPlanType.yearly:
        return context.tr('proBilledYearly');
      case SubscriptionPlanType.monthly:
        return context.tr('proBilledMonthly');
      case SubscriptionPlanType.weekly:
        return context.tr('proBilledWeekly');
      case SubscriptionPlanType.lifetime:
        return context.tr('proBilledOnce');
      case SubscriptionPlanType.sixMonth:
      case SubscriptionPlanType.threeMonth:
      case SubscriptionPlanType.custom:
        return product.description;
    }
  }

  /// [intro] is already filtered by eligibility (see [PremiumState.freeTrialFor]).
  String? _trialBadgeLabel(BuildContext context, IntroductoryPrice? intro) {
    if (intro == null) return null;
    final int? days = trialDays(intro);
    return days != null
        ? context.tr('proFreeTrialDays', {'count': '$days'})
        : context.tr('proFreeTrialBadge');
  }
}

class _BeastCtaButton extends StatefulWidget {
  final Animation<double> shimmer;
  final String label;
  final bool isLoading;
  final bool isEnabled;
  final VoidCallback onTap;

  const _BeastCtaButton({
    required this.shimmer,
    required this.label,
    required this.isLoading,
    required this.isEnabled,
    required this.onTap,
  });

  @override
  State<_BeastCtaButton> createState() => _BeastCtaButtonState();
}

class _BeastCtaButtonState extends State<_BeastCtaButton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulseController;

  @override
  void initState() {
    super.initState();
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 950),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _pulseController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: widget.isEnabled && !widget.isLoading ? widget.onTap : null,
      child: AnimatedBuilder(
        animation: Listenable.merge([_pulseController, widget.shimmer]),
        builder: (context, child) {
          final double scale = widget.isEnabled
              ? 1.0 + 0.018 * Curves.easeInOut.transform(_pulseController.value)
              : 1.0;

          return Transform.scale(
            scale: scale,
            child: Opacity(
              opacity: widget.isEnabled ? 1.0 : 0.55,
              child: Container(
                width: double.infinity,
                height: 56,
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [
                      Color(0xFFFF9318),
                      Color(0xFFFF5E28),
                      Color(0xFFEC4899),
                    ],
                    begin: Alignment.centerLeft,
                    end: Alignment.centerRight,
                  ),
                  borderRadius: BorderRadius.circular(18),
                  boxShadow: [
                    BoxShadow(
                      color: const Color(
                        0xFFFF6B00,
                      ).withValues(alpha: 0.35 + 0.15 * _pulseController.value),
                      blurRadius: 20,
                      offset: const Offset(0, 6),
                    ),
                  ],
                ),
                clipBehavior: Clip.antiAlias,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    // Moving gloss light streak
                    Positioned.fill(
                      child: CustomPaint(
                        painter: _CtaSheenPainter(widget.shimmer.value),
                      ),
                    ),
                    if (widget.isLoading)
                      const SizedBox(
                        width: 24,
                        height: 24,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.5,
                          color: Colors.white,
                        ),
                      )
                    else
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(
                            widget.label,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 17,
                              fontWeight: FontWeight.w900,
                              letterSpacing: 0.2,
                            ),
                          ),
                          const SizedBox(width: 8),
                          const Icon(
                            Icons.arrow_forward_rounded,
                            color: Colors.white,
                            size: 20,
                          ),
                        ],
                      ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _CtaSheenPainter extends CustomPainter {
  final double progress;
  const _CtaSheenPainter(this.progress);

  @override
  void paint(Canvas canvas, Size size) {
    final double x = -size.width * 0.4 + (size.width * 1.8) * progress;
    final Rect rect = Rect.fromLTWH(
      x,
      -size.height,
      size.width * 0.32,
      size.height * 3,
    );
    final Paint paint = Paint()
      ..shader = LinearGradient(
        colors: [
          Colors.white.withValues(alpha: 0.0),
          Colors.white.withValues(alpha: 0.34),
          Colors.white.withValues(alpha: 0.0),
        ],
      ).createShader(rect);

    canvas.save();
    canvas.translate(size.width / 2, size.height / 2);
    canvas.rotate(0.32);
    canvas.translate(-size.width / 2, -size.height / 2);
    canvas.drawRect(rect, paint);
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _CtaSheenPainter oldDelegate) =>
      oldDelegate.progress != progress;
}


/// "LIMITED-TIME OFFER" banner above the plans. Shown only when a plan has
/// a real, eligible App Store intro discount ([PremiumState.hasIntroOffer]).
class _LimitedOfferBanner extends StatelessWidget {
  const _LimitedOfferBanner();

  @override
  Widget build(BuildContext context) {
    return Container(
      key: const Key('paywall_limited_offer'),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFFEF4444), Color(0xFFFF9318)],
        ),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(
            Icons.local_fire_department_rounded,
            color: Colors.white,
            size: 16,
          ),
          const SizedBox(width: 6),
          Text(
            context.tr('proLimitedOffer'),
            style: const TextStyle(
              color: Colors.white,
              fontSize: 12,
              fontWeight: FontWeight.w900,
              letterSpacing: 0.6,
            ),
          ),
        ],
      ),
    );
  }
}

/// Pill under the paywall headline that cycles through the main Pro
/// benefits, like FlipaClip's rotating feature line.
class RotatingFeaturePill extends StatefulWidget {
  const RotatingFeaturePill({super.key});

  static const List<(IconData, String)> items = [
    (Icons.block_rounded, 'proPillNoAds'),
    (Icons.brush_rounded, 'proPillBrushes'),
    (Icons.layers_rounded, 'proPillLayers'),
    (Icons.school_rounded, 'proPillLessons'),
    (Icons.auto_fix_high_rounded, 'proPillTools'),
  ];

  static const Duration interval = Duration(milliseconds: 2400);

  /// Screens shorter than this (logical px) don't show the pill.
  static const double minScreenHeight = 700;

  @override
  State<RotatingFeaturePill> createState() => _RotatingFeaturePillState();
}

class _RotatingFeaturePillState extends State<RotatingFeaturePill> {
  Timer? _timer;
  int _index = 0;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(RotatingFeaturePill.interval, (_) {
      if (!mounted) return;
      setState(() {
        _index = (_index + 1) % RotatingFeaturePill.items.length;
      });
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final (IconData icon, String key) = RotatingFeaturePill.items[_index];
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 520),
      // Old pill leaves in the first half, new one arrives in the second,
      // so two texts never overlap mid-swap.
      switchInCurve: const Interval(0.5, 1.0, curve: Curves.easeOut),
      switchOutCurve: const Interval(0.5, 1.0, curve: Curves.easeIn),
      transitionBuilder: (child, anim) => FadeTransition(
        opacity: anim,
        child: SlideTransition(
          position: Tween<Offset>(
            begin: const Offset(0, 0.35),
            end: Offset.zero,
          ).animate(anim),
          child: child,
        ),
      ),
      child: Container(
        key: ValueKey<String>(key),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
        decoration: BoxDecoration(
          color: const Color(0xFFFF9318).withValues(alpha: 0.14),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: const Color(0xFFFF9318).withValues(alpha: 0.45),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, color: const Color(0xFFFDE68A), size: 15),
            const SizedBox(width: 6),
            Text(
              context.tr(key),
              style: const TextStyle(
                color: Color(0xFFFDE68A),
                fontSize: 12.5,
                fontWeight: FontWeight.w800,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
