import 'dart:async';
import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:yandex_mobileads/mobile_ads.dart';
import 'raster_idle.dart';

/// Yandex Mobile Ads, used instead of AdMob when Remote Config `is_russian`
/// is true. Do not call this directly from screens: go through `AdManager`,
/// which checks `is_russian` and the other ad flags, then picks the network.
///
/// Kept in its own file because Yandex and Google Mobile Ads both define
/// `InterstitialAd`, `AppOpenAd` and `AdRequest`.
class YandexAdManager {
  YandexAdManager._();

  // Each platform has its own Yandex app, so its own ad units.
  // Android app units: R-M-20328915-*; iOS app (ID 20627334): R-M-20627334-*.
  static String get openAppAdUnitId =>
      Platform.isIOS ? 'R-M-20627334-1' : 'R-M-20328915-1';
  static String get interstitialAdUnitId =>
      Platform.isIOS ? 'R-M-20627334-2' : 'R-M-20328915-2';

  /// Rewarded unit (used to unlock Pro tutorials; iOS only for now, Android
  /// has no Yandex rewarded unit yet).
  static String? get rewardedAdUnitId =>
      Platform.isIOS ? 'R-M-20627334-3' : null;

  static Future<void>? _initFuture;

  /// Initializes the Yandex SDK once. Safe to call repeatedly.
  static Future<void> initialize() {
    return _initFuture ??= YandexAds.initialize().catchError((Object e) {
      debugPrint('[YandexAds] initialize error: $e');
      _initFuture = null;
    });
  }

  // ================= OPEN APP AD =================

  static AppOpenAd? _openAd;
  static bool _isShowingOpenAd = false;

  /// Loads the open app ad and shows it as soon as it is loaded
  /// (same behaviour as the AdMob splash ad).
  static Future<void> loadOpenAppAd({
    VoidCallback? onAdLoaded,
    void Function(String error)? onAdFailedToLoad,
    VoidCallback? onAdDismissed,
  }) async {
    try {
      await initialize();
      final AppOpenAd ad = await AppOpenAdLoader().loadAd(
        adRequest: AdRequest(adUnitId: openAppAdUnitId),
      );
      debugPrint('[YandexAds] Open app ad loaded');
      _openAd = ad;
      onAdLoaded?.call();
      await _showOpenAd(onAdDismissed);
    } catch (e) {
      debugPrint('[YandexAds] Open app ad failed to load: $e');
      onAdFailedToLoad?.call(e is AdRequestError ? e.description : e.toString());
    }
  }

  static Future<void> _showOpenAd(VoidCallback? onAdDismissed) async {
    final AppOpenAd? ad = _openAd;
    if (ad == null || _isShowingOpenAd) return;
    _isShowingOpenAd = true;

    bool finished = false;
    void finish() {
      if (finished) return;
      finished = true;
      _clearOpenAd();
      onAdDismissed?.call();
    }

    await ad.setAdEventListener(
      eventListener: AppOpenAdEventListener(
        onAdShown: () => debugPrint('[YandexAds] Open app ad shown'),
        onAdFailedToShow: (AdError error) {
          debugPrint('[YandexAds] Open app ad failed to show: ${error.description}');
          finish();
        },
        onAdDismissed: finish,
        onAdClicked: () {},
        onAdImpression: (_) {},
      ),
    );
    // Let the GPU finish first (max 2 s), then always show the ad.
    await waitForRasterIdle();
    try {
      await ad.show();
      await ad.waitForDismiss();
    } catch (e) {
      debugPrint('[YandexAds] Open app ad show error: $e');
      finish();
    }
  }

  static void _clearOpenAd() {
    _openAd?.destroy();
    _openAd = null;
    _isShowingOpenAd = false;
  }

  // ================= REWARDED AD =================

  /// Loads and shows a rewarded ad. Returns true when the reward was earned,
  /// false when the user closed it early, and null when no ad was available
  /// (no unit, no fill, offline, show error). Never throws or hangs.
  static Future<bool?> showRewardedForUnlock({
    Duration loadTimeout = const Duration(seconds: 10),
  }) async {
    final String? unitId = rewardedAdUnitId;
    if (unitId == null) return null;
    RewardedAd? ad;
    try {
      await initialize();
      ad = await RewardedAdLoader()
          .loadAd(adRequest: AdRequest(adUnitId: unitId))
          .timeout(loadTimeout);
    } catch (e) {
      debugPrint('[YandexAds] Rewarded failed to load: $e');
      return null;
    }

    bool earned = false;
    bool failed = false;
    try {
      await ad.setAdEventListener(
        eventListener: RewardedAdEventListener(
          onAdShown: () => debugPrint('[YandexAds] Rewarded shown'),
          onAdFailedToShow: (AdError error) {
            debugPrint('[YandexAds] Rewarded failed to show: ${error.description}');
            failed = true;
          },
          onAdDismissed: () {},
          onAdClicked: () {},
          onAdImpression: (_) {},
          onRewarded: (_) => earned = true,
        ),
      );
      await ad.show();
      final reward = await ad.waitForDismiss();
      if (reward != null) earned = true;
    } catch (e) {
      debugPrint('[YandexAds] Rewarded show error: $e');
      failed = true;
    } finally {
      ad.destroy();
    }
    if (earned) return true;
    return failed ? null : false;
  }

  // ================= INTERSTITIAL AD =================

  static InterstitialAd? _interstitialAd;
  static bool _isLoadingInterstitial = false;
  static bool _isShowingInterstitial = false;
  static int _numLoadAttempts = 0;
  static const int _maxFailedLoadAttempts = 3;

  /// Preloads an interstitial so it is ready when [showInterstitialAd] runs.
  static Future<void> createInterstitialAd() async {
    if (_interstitialAd != null || _isLoadingInterstitial) return;
    _isLoadingInterstitial = true;
    try {
      await initialize();
      final InterstitialAd ad = await InterstitialAdLoader().loadAd(
        adRequest: AdRequest(adUnitId: interstitialAdUnitId),
      );
      debugPrint('[YandexAds] Interstitial loaded');
      _interstitialAd = ad;
      _numLoadAttempts = 0;
      _isLoadingInterstitial = false;
    } catch (e) {
      debugPrint('[YandexAds] Interstitial failed to load: $e');
      _interstitialAd = null;
      _isLoadingInterstitial = false;
      _numLoadAttempts++;
      if (_numLoadAttempts < _maxFailedLoadAttempts) {
        unawaited(createInterstitialAd());
      }
    }
  }

  /// Shows the preloaded interstitial. If none is ready, [onAdDismissed] is
  /// called immediately (so the app continues) and a new one starts loading.
  static Future<void> showInterstitialAd({
    VoidCallback? onAdShowed,
    VoidCallback? onAdDismissed,
    void Function(String error)? onAdFailed,
  }) async {
    if (_interstitialAd != null && !_isShowingInterstitial) {
      // Let the GPU finish first (max 2 s), then always show the ad.
      await waitForRasterIdle();
    }
    final InterstitialAd? ad = _interstitialAd;
    if (ad == null || _isShowingInterstitial) {
      _numLoadAttempts = 0;
      unawaited(createInterstitialAd());
      onAdDismissed?.call();
      return;
    }
    _interstitialAd = null;
    _isShowingInterstitial = true;

    bool finished = false;
    void finish(VoidCallback done) {
      if (finished) return;
      finished = true;
      ad.destroy();
      _isShowingInterstitial = false;
      _numLoadAttempts = 0;
      unawaited(createInterstitialAd());
      done();
    }

    await ad.setAdEventListener(
      eventListener: InterstitialAdEventListener(
        onAdShown: () => onAdShowed?.call(),
        onAdFailedToShow: (AdError error) {
          debugPrint('[YandexAds] Interstitial failed to show: ${error.description}');
          finish(() => onAdFailed?.call(error.description));
        },
        onAdDismissed: () => finish(() => onAdDismissed?.call()),
        onAdClicked: () {},
        onAdImpression: (_) {},
      ),
    );
    try {
      await ad.show();
      await ad.waitForDismiss();
    } catch (e) {
      debugPrint('[YandexAds] Interstitial show error: $e');
      finish(() => onAdFailed?.call(e.toString()));
    }
  }
}
