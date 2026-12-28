import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_remote_config/firebase_remote_config.dart';
import 'package:flutter/foundation.dart';

/// Service managing Firebase Remote Config flags for ads and feature toggles.
class RemoteConfigService {
  RemoteConfigService._();

  static final RemoteConfigService instance = RemoteConfigService._();

  /// Remote Config parameter keys (must match Firebase Console names exactly).
  static const String keyIsShowAds = 'Is_show_ads';
  static const String keyIsShowOpenAppAd = 'is_show_open_app_ad';
  static const String keyIsShowTutorialAd = 'is_show_tutorial_ad';
  static const String keyIsShowCreateProjectBtn = 'is_show_create_project_btn';
  static const String keyIsShowHistoryAd = 'is_show_history_ad';
  static const String keyIsShowExportAd = 'is_show_export_ad';
  static const String keyProjectSttingAd = 'project_stting_ad';
  static const String keyIsShowAdOnImport = 'is_show_ad_on_import';
  static const String keyIsShowAplyBrushAd = 'is_show_aply_brush_ad';

  /// When true, Yandex ads are shown instead of AdMob (Russian users).
  static const String keyIsRussian = 'is_russian';

  /// iOS only: locks Medium/Master tutorials for free users (Pro or a
  /// rewarded ad unlocks them). Set false in Firebase to unlock everything.
  static const String keyTutorialLockEnabled = 'tutorial_lock_enabled';

  /// iOS only: Auto Between "Generate" needs Pro (or one rewarded ad per
  /// use) for free users. Set false in Firebase to make it free again.
  static const String keyAutoBetweenLockEnabled = 'auto_between_lock_enabled';

  /// iOS only: the editor's Select tool needs Pro for free users (never
  /// locked for Russian users). Set false to make it free again.
  static const String keySelectToolLockEnabled = 'select_tool_lock_enabled';

  /// iOS only: "Apply Brush" (Brush Studio) and "Apply Tip Shape" (Customize
  /// Tip) need Pro for free users (never locked for Russian users).
  static const String keyBrushStudioLockEnabled = 'brush_studio_lock_enabled';

  /// iOS only: open the Pro screen once per app launch, right after the
  /// splash (or after onboarding). Never for Pro or Russian users.
  static const String keyLaunchPaywallEnabled = 'launch_paywall_enabled';

  /// iOS only, with `brush_studio_lock_enabled`: FlipaClip-style brush tiers
  /// (everyday brushes free, some unlock with a rewarded ad, the rest Pro).
  /// Set false to go back to "every brush needs Pro".
  static const String keyBrushTiersEnabled = 'brush_tiers_enabled';

  /// iOS only: free users get [keyFreeLayerLimit] layers per frame; more
  /// need Pro or a rewarded ad (24 h). Never locked for Russian users.
  static const String keyLayerLockEnabled = 'layer_lock_enabled';

  /// Layers per frame a free user may have (default 3, like FlipaClip).
  static const String keyFreeLayerLimit = 'free_layer_limit';

  /// iOS only: diamond Pro button in the editor top bar (like FlipaClip).
  static const String keyEditorProButtonEnabled = 'editor_pro_button_enabled';

  /// "What's new" pages after an update (all platforms).
  static const String keyWhatsNewEnabled = 'whats_new_enabled';

  /// iOS only: onion skin settings (colour, loop, frames before/after,
  /// opacity, skip) need Pro, like FlipaClip. The on/off toggle stays free.
  /// Never locked for Russian users.
  static const String keyOnionLockEnabled = 'onion_lock_enabled';

  /// iOS only: grid settings (line opacity, spacing) need Pro, like
  /// FlipaClip. The on/off toggle stays free. Never locked for Russian users.
  static const String keyGridLockEnabled = 'grid_lock_enabled';

  FirebaseRemoteConfig? _remoteConfig;
  Future<void>? _initFuture;
  bool _defaultsApplied = false;
  bool? _testIsShowAds;
  bool? _testIsShowOpenAppAd;
  bool? _testIsShowTutorialAd;
  bool? _testIsShowCreateProjectBtn;
  bool? _testIsShowHistoryAd;
  bool? _testIsShowExportAd;
  bool? _testProjectSttingAd;
  bool? _testIsShowAdOnImport;
  bool? _testIsShowAplyBrushAd;
  bool? _testIsRussian;
  bool? _testTutorialLockEnabled;
  bool? _testAutoBetweenLockEnabled;
  bool? _testSelectToolLockEnabled;
  bool? _testBrushStudioLockEnabled;
  bool? _testLaunchPaywallEnabled;
  bool? _testBrushTiersEnabled;
  bool? _testLayerLockEnabled;
  int? _testFreeLayerLimit;
  bool? _testEditorProButtonEnabled;
  bool? _testOnionLockEnabled;
  bool? _testGridLockEnabled;
  bool? _testWhatsNewEnabled;

  @visibleForTesting
  void setTestValues({
    bool? isShowAds,
    bool? isShowOpenAppAd,
    bool? isShowTutorialAd,
    bool? isShowCreateProjectBtn,
    bool? isShowHistoryAd,
    bool? isShowExportAd,
    bool? projectSttingAd,
    bool? isShowAdOnImport,
    bool? isShowAplyBrushAd,
    bool? isRussian,
    bool? tutorialLockEnabled,
    bool? autoBetweenLockEnabled,
    bool? selectToolLockEnabled,
    bool? brushStudioLockEnabled,
    bool? launchPaywallEnabled,
    bool? brushTiersEnabled,
    bool? layerLockEnabled,
    int? freeLayerLimit,
    bool? editorProButtonEnabled,
    bool? onionLockEnabled,
    bool? gridLockEnabled,
    bool? whatsNewEnabled,
  }) {
    _testIsShowAds = isShowAds;
    _testIsShowOpenAppAd = isShowOpenAppAd;
    _testIsShowTutorialAd = isShowTutorialAd;
    _testIsShowCreateProjectBtn = isShowCreateProjectBtn;
    _testIsShowHistoryAd = isShowHistoryAd;
    _testIsShowExportAd = isShowExportAd;
    _testProjectSttingAd = projectSttingAd;
    _testIsShowAdOnImport = isShowAdOnImport;
    _testIsShowAplyBrushAd = isShowAplyBrushAd;
    _testIsRussian = isRussian;
    _testTutorialLockEnabled = tutorialLockEnabled;
    _testAutoBetweenLockEnabled = autoBetweenLockEnabled;
    _testSelectToolLockEnabled = selectToolLockEnabled;
    _testBrushStudioLockEnabled = brushStudioLockEnabled;
    _testLaunchPaywallEnabled = launchPaywallEnabled;
    _testBrushTiersEnabled = brushTiersEnabled;
    _testLayerLockEnabled = layerLockEnabled;
    _testFreeLayerLimit = freeLayerLimit;
    _testEditorProButtonEnabled = editorProButtonEnabled;
    _testOnionLockEnabled = onionLockEnabled;
    _testGridLockEnabled = gridLockEnabled;
    _testWhatsNewEnabled = whatsNewEnabled;
  }

  @visibleForTesting
  void resetTestValues() {
    _testIsShowAds = null;
    _testIsShowOpenAppAd = null;
    _testIsShowTutorialAd = null;
    _testIsShowCreateProjectBtn = null;
    _testIsShowHistoryAd = null;
    _testIsShowExportAd = null;
    _testProjectSttingAd = null;
    _testIsShowAdOnImport = null;
    _testIsShowAplyBrushAd = null;
    _testIsRussian = null;
    _testBrushTiersEnabled = null;
    _testLayerLockEnabled = null;
    _testFreeLayerLimit = null;
    _testEditorProButtonEnabled = null;
    _testOnionLockEnabled = null;
    _testGridLockEnabled = null;
    _testWhatsNewEnabled = null;
    _testTutorialLockEnabled = null;
    _testAutoBetweenLockEnabled = null;
    _testSelectToolLockEnabled = null;
    _testBrushStudioLockEnabled = null;
    _testLaunchPaywallEnabled = null;
  }

  FirebaseRemoteConfig? get _rc {
    if (_remoteConfig != null) return _remoteConfig;
    if (Firebase.apps.isNotEmpty) {
      try {
        _remoteConfig = FirebaseRemoteConfig.instance;
      } catch (e) {
        debugPrint('[RemoteConfig] Initialization error: $e');
      }
    }
    return _remoteConfig;
  }

  /// Initializes Remote Config, sets defaults, and fetches + activates values.
  /// Safe to call multiple times; concurrent callers share the same future.
  Future<void> init() {
    return _initFuture ??= _initInternal();
  }

  /// Awaits the initial Remote Config fetch, bounded by [timeout].
  Future<void> ensureFetched({
    Duration timeout = const Duration(seconds: 3),
  }) async {
    try {
      await init().timeout(timeout);
    } catch (e) {
      debugPrint('[RemoteConfig] Fetch wait timed out or failed: $e');
    }
  }

  Future<void> _initInternal() async {
    final rc = _rc;
    if (rc == null) return;

    try {
      if (!_defaultsApplied) {
        await rc.setDefaults(const <String, dynamic>{
          keyIsShowAds: true,
          keyIsShowOpenAppAd: true,
          keyIsShowTutorialAd: true,
          keyIsShowCreateProjectBtn: true,
          keyIsShowHistoryAd: true,
          keyIsShowExportAd: true,
          keyProjectSttingAd: true,
          keyIsShowAdOnImport: true,
          keyIsShowAplyBrushAd: true,
          // Default to AdMob if Remote Config can't be fetched.
          keyIsRussian: false,
          keyTutorialLockEnabled: true,
          keyAutoBetweenLockEnabled: true,
          keySelectToolLockEnabled: true,
          keyBrushStudioLockEnabled: true,
          keyLaunchPaywallEnabled: true,
          keyBrushTiersEnabled: true,
          keyLayerLockEnabled: true,
          keyFreeLayerLimit: 3,
          keyEditorProButtonEnabled: true,
          keyWhatsNewEnabled: true,
          keyOnionLockEnabled: true,
          keyGridLockEnabled: true,
        });
        _defaultsApplied = true;
      }

      await rc.setConfigSettings(
        RemoteConfigSettings(
          fetchTimeout: const Duration(seconds: 5),
          minimumFetchInterval: Duration.zero,
        ),
      );

      final updated = await rc.fetchAndActivate();
      debugPrint(
        '[RemoteConfig] Fetched (updated=$updated) | '
        '$keyIsShowAds=$isShowAds | $keyIsShowOpenAppAd=$isShowOpenAppAd | '
        '$keyIsShowTutorialAd=$isShowTutorialAd | '
        '$keyIsShowCreateProjectBtn=$isShowCreateProjectBtn | '
        '$keyIsShowHistoryAd=$isShowHistoryAd | '
        '$keyIsShowExportAd=$isShowExportAd | '
        '$keyProjectSttingAd=$isShowProjectSettingAd | '
        '$keyIsShowAdOnImport=$isShowAdOnImport | '
        '$keyIsShowAplyBrushAd=$isShowApplyBrushAd | '
        '$keyIsRussian=$isRussian',
      );
    } catch (e) {
      debugPrint('[RemoteConfig] fetchAndActivate error: $e');
    }
  }

  /// iOS tutorial lock switch. Defaults to ON when Firebase is unavailable,
  /// so the lock only turns off when Remote Config explicitly says false.
  bool get isTutorialLockEnabled {
    if (_testTutorialLockEnabled != null) return _testTutorialLockEnabled!;
    final rc = _rc;
    if (rc == null) return true;
    return rc.getBool(keyTutorialLockEnabled);
  }

  /// iOS Auto Between lock switch. Defaults to ON when Firebase is
  /// unavailable; turns off only when Remote Config explicitly says false.
  bool get isAutoBetweenLockEnabled {
    if (_testAutoBetweenLockEnabled != null) return _testAutoBetweenLockEnabled!;
    final rc = _rc;
    if (rc == null) return true;
    return rc.getBool(keyAutoBetweenLockEnabled);
  }

  /// iOS Select tool lock switch. Defaults to ON when Firebase is
  /// unavailable; turns off only when Remote Config explicitly says false.
  bool get isSelectToolLockEnabled {
    if (_testSelectToolLockEnabled != null) return _testSelectToolLockEnabled!;
    final rc = _rc;
    if (rc == null) return true;
    return rc.getBool(keySelectToolLockEnabled);
  }

  /// iOS Brush Studio / Customize Tip lock switch. Defaults to ON when
  /// Firebase is unavailable; turns off only when Remote Config says false.
  bool get isBrushStudioLockEnabled {
    if (_testBrushStudioLockEnabled != null) return _testBrushStudioLockEnabled!;
    final rc = _rc;
    if (rc == null) return true;
    return rc.getBool(keyBrushStudioLockEnabled);
  }

  /// iOS launch Pro screen switch. Defaults to ON when Firebase is
  /// unavailable; turns off only when Remote Config says false.
  bool get isLaunchPaywallEnabled {
    if (_testLaunchPaywallEnabled != null) return _testLaunchPaywallEnabled!;
    final rc = _rc;
    if (rc == null) return true;
    return rc.getBool(keyLaunchPaywallEnabled);
  }

  /// Brush tiers switch. Defaults to ON when Firebase is unavailable.
  bool get isBrushTiersEnabled {
    if (_testBrushTiersEnabled != null) return _testBrushTiersEnabled!;
    final rc = _rc;
    if (rc == null) return true;
    return rc.getBool(keyBrushTiersEnabled);
  }

  /// "What's new" switch. Defaults to ON.
  bool get isWhatsNewEnabled {
    if (_testWhatsNewEnabled != null) return _testWhatsNewEnabled!;
    final rc = _rc;
    if (rc == null) return true;
    return rc.getBool(keyWhatsNewEnabled);
  }

  /// Editor diamond Pro button switch. Defaults to ON.
  bool get isEditorProButtonEnabled {
    if (_testEditorProButtonEnabled != null) {
      return _testEditorProButtonEnabled!;
    }
    final rc = _rc;
    if (rc == null) return true;
    return rc.getBool(keyEditorProButtonEnabled);
  }

  /// iOS onion settings lock switch. Defaults to ON.
  bool get isOnionLockEnabled {
    if (_testOnionLockEnabled != null) return _testOnionLockEnabled!;
    final rc = _rc;
    if (rc == null) return true;
    return rc.getBool(keyOnionLockEnabled);
  }

  /// iOS grid settings lock switch. Defaults to ON.
  bool get isGridLockEnabled {
    if (_testGridLockEnabled != null) return _testGridLockEnabled!;
    final rc = _rc;
    if (rc == null) return true;
    return rc.getBool(keyGridLockEnabled);
  }

  /// iOS layer limit switch. Defaults to ON when Firebase is unavailable.
  bool get isLayerLockEnabled {
    if (_testLayerLockEnabled != null) return _testLayerLockEnabled!;
    final rc = _rc;
    if (rc == null) return true;
    return rc.getBool(keyLayerLockEnabled);
  }

  /// Free layers per frame (at least 1; default 3).
  int get freeLayerLimit {
    if (_testFreeLayerLimit != null) return _testFreeLayerLimit!;
    final rc = _rc;
    final int v = rc == null ? 3 : rc.getInt(keyFreeLayerLimit);
    return v < 1 ? 3 : v;
  }

  /// Controls whether ads are shown anywhere in the app.
  bool get isShowAds {
    if (_testIsShowAds != null) return _testIsShowAds!;
    final rc = _rc;
    if (rc == null) return false;
    return rc.getBool(keyIsShowAds);
  }

  /// Controls whether the open app ad is shown on splash.
  bool get isShowOpenAppAd {
    if (_testIsShowOpenAppAd != null) return _testIsShowOpenAppAd!;
    final rc = _rc;
    if (rc == null) return false;
    return rc.getBool(keyIsShowOpenAppAd);
  }

  /// Controls whether the interstitial ad is shown on tutorials/templates.
  bool get isShowTutorialAd {
    if (_testIsShowTutorialAd != null) return _testIsShowTutorialAd!;
    final rc = _rc;
    if (rc == null) return false;
    return rc.getBool(keyIsShowTutorialAd);
  }

  /// Controls whether the interstitial ad is shown on the Create Project button.
  bool get isShowCreateProjectBtn {
    if (_testIsShowCreateProjectBtn != null) {
      return _testIsShowCreateProjectBtn!;
    }
    final rc = _rc;
    if (rc == null) return false;
    return rc.getBool(keyIsShowCreateProjectBtn);
  }

  /// Controls whether the interstitial ad is shown when opening existing projects.
  bool get isShowHistoryAd {
    if (_testIsShowHistoryAd != null) return _testIsShowHistoryAd!;
    final rc = _rc;
    if (rc == null) return false;
    return rc.getBool(keyIsShowHistoryAd);
  }

  /// Controls whether the interstitial ad is shown when clicking Export.
  bool get isShowExportAd {
    if (_testIsShowExportAd != null) return _testIsShowExportAd!;
    final rc = _rc;
    if (rc == null) return false;
    return rc.getBool(keyIsShowExportAd);
  }

  /// Controls whether the interstitial ad is shown on Project settings.
  bool get isShowProjectSettingAd {
    if (_testProjectSttingAd != null) return _testProjectSttingAd!;
    final rc = _rc;
    if (rc == null) return false;
    return rc.getBool(keyProjectSttingAd);
  }

  /// Controls whether the interstitial ad is shown when importing media.
  bool get isShowAdOnImport {
    if (_testIsShowAdOnImport != null) return _testIsShowAdOnImport!;
    final rc = _rc;
    if (rc == null) return false;
    return rc.getBool(keyIsShowAdOnImport);
  }

  /// Controls whether the interstitial ad is shown on Apply Brush.
  bool get isShowApplyBrushAd {
    if (_testIsShowAplyBrushAd != null) return _testIsShowAplyBrushAd!;
    final rc = _rc;
    if (rc == null) return false;
    return rc.getBool(keyIsShowAplyBrushAd);
  }

  /// `is_russian`: when true, ads are served by Yandex instead of AdMob.
  /// All other ad flags (`Is_show_ads`, per-screen flags) apply to both.
  bool get isRussian {
    if (_testIsRussian != null) return _testIsRussian!;
    final rc = _rc;
    if (rc == null) return false;
    return rc.getBool(keyIsRussian);
  }

  /// 1st checks if `Is_show_ads` is true, then checks if `is_show_open_app_ad` is true.
  bool get shouldShowOpenAppAd {
    if (isShowAds) {
      if (isShowOpenAppAd) {
        return true;
      }
    }
    return false;
  }

  /// 1st checks if `Is_show_ads` is true, then checks if `is_show_tutorial_ad` is true.
  bool get shouldShowTutorialAd {
    if (isShowAds) {
      if (isShowTutorialAd) {
        return true;
      }
    }
    return false;
  }

  /// 1st checks if `Is_show_ads` is true, then checks if `is_show_create_project_btn` is true.
  bool get shouldShowCreateProjectBtnAd {
    if (isShowAds) {
      if (isShowCreateProjectBtn) {
        return true;
      }
    }
    return false;
  }

  /// 1st checks if `Is_show_ads` is true, then checks if `is_show_history_ad` is true.
  bool get shouldShowHistoryAd {
    if (isShowAds) {
      if (isShowHistoryAd) {
        return true;
      }
    }
    return false;
  }

  /// 1st checks if `Is_show_ads` is true, then checks if `is_show_export_ad` is true.
  bool get shouldShowExportAd {
    if (isShowAds) {
      if (isShowExportAd) {
        return true;
      }
    }
    return false;
  }

  /// 1st checks if `Is_show_ads` is true, then checks if `project_stting_ad` is true.
  bool get shouldShowProjectSettingAd {
    if (isShowAds) {
      if (isShowProjectSettingAd) {
        return true;
      }
    }
    return false;
  }

  /// 1st checks if `Is_show_ads` is true, then checks if `is_show_ad_on_import` is true.
  bool get shouldShowAdOnImport {
    if (isShowAds) {
      if (isShowAdOnImport) {
        return true;
      }
    }
    return false;
  }

  /// 1st checks if `Is_show_ads` is true, then checks if `is_show_aply_brush_ad` is true.
  bool get shouldShowApplyBrushAd {
    if (isShowAds) {
      if (isShowApplyBrushAd) {
        return true;
      }
    }
    return false;
  }
}

