import '../../../core/services/remote_config_service.dart';
import '../../templates/data/tutorial_access_service.dart';
import 'brush_access.dart';
import 'store_region_service.dart';
import 'timed_unlock_service.dart';

/// Which editor tools need Clipax Pro. Same rules as the tutorial lock:
/// iOS only, never for Pro users, and each lock has a Remote Config switch.
class ProFeatureGate {
  ProFeatureGate._();

  /// Auto Between "Generate": free users need Pro or one rewarded ad per use.
  /// Opening the tool and previewing stays free so users see what it does.
  static bool get isAutoBetweenLocked {
    final access = TutorialAccessService.instance;
    return access.platformLocks &&
        !access.isPro &&
        RemoteConfigService.instance.isAutoBetweenLockEnabled;
  }

  /// Editor Select tool: free iOS users need Pro. Never locked for Russian
  /// users (App Store country Russia or Remote Config `is_russian`).
  static bool get isSelectToolLocked {
    final access = TutorialAccessService.instance;
    return access.platformLocks &&
        !access.isPro &&
        !StoreRegionService.instance.isRussianUser &&
        RemoteConfigService.instance.isSelectToolLockEnabled;
  }

  /// "Apply Brush" in Brush Studio and "Apply Tip Shape" in Customize Tip:
  /// free iOS users need Pro. Browsing and test-drawing stay free. Never
  /// locked for Russian users.
  static bool get isBrushStudioLocked {
    final access = TutorialAccessService.instance;
    return access.platformLocks &&
        !access.isPro &&
        !StoreRegionService.instance.isRussianUser &&
        RemoteConfigService.instance.isBrushStudioLockEnabled;
  }

  /// What a free user must do before applying brush [presetId] in Brush
  /// Studio (FlipaClip-style tiers):
  /// - everyday brushes: free;
  /// - "AD" brushes: Pro, or one rewarded ad unlocks all of them for 24 h;
  /// - the rest: Pro.
  /// Never locked for Pro or Russian users, or off iOS. With Remote Config
  /// `brush_tiers_enabled` false every brush needs Pro (the old rule).
  static BrushLock brushLock(String? presetId) {
    if (!isBrushStudioLocked) return BrushLock.none;
    if (presetId == null) return BrushLock.none;
    if (!RemoteConfigService.instance.isBrushTiersEnabled) return BrushLock.pro;
    switch (BrushAccess.tierOf(presetId)) {
      case BrushTier.free:
        return BrushLock.none;
      case BrushTier.ad:
        return TimedUnlockService.instance.isActive(TimedUnlock.adBrushes)
            ? BrushLock.none
            : BrushLock.ad;
      case BrushTier.pro:
        return BrushLock.pro;
    }
  }

  /// Diamond Pro button in the editor top bar: free iOS users only. Hidden
  /// for Pro and Russian users (no upsell, same as the launch paywall).
  static bool get showEditorProButton {
    final access = TutorialAccessService.instance;
    return access.platformLocks &&
        !access.isPro &&
        !StoreRegionService.instance.isRussianUser &&
        RemoteConfigService.instance.isEditorProButtonEnabled;
  }

  /// Onion skin settings (FlipaClip-style): the on/off toggle is free, every
  /// other onion control (colour, loop, frames before/after, opacity, skip)
  /// opens the Pro screen for free iOS users. Never locked for Pro or
  /// Russian users.
  static bool get isOnionSettingsLocked {
    final access = TutorialAccessService.instance;
    return access.platformLocks &&
        !access.isPro &&
        !StoreRegionService.instance.isRussianUser &&
        RemoteConfigService.instance.isOnionLockEnabled;
  }

  /// Grid settings (FlipaClip-style): the on/off toggle is free; line
  /// opacity and spacing open the Pro screen for free iOS users. Never
  /// locked for Pro or Russian users.
  static bool get isGridSettingsLocked {
    final access = TutorialAccessService.instance;
    return access.platformLocks &&
        !access.isPro &&
        !StoreRegionService.instance.isRussianUser &&
        RemoteConfigService.instance.isGridLockEnabled;
  }

  /// Free layers per frame.
  static int get freeLayerLimit => RemoteConfigService.instance.freeLayerLimit;

  /// Adding a layer when the frame already has [layerCount]: free iOS users
  /// get [freeLayerLimit] layers; more need Pro or a rewarded ad (24 h).
  /// Never locked for Pro or Russian users.
  static bool isLayerLocked(int layerCount) {
    final access = TutorialAccessService.instance;
    return access.platformLocks &&
        !access.isPro &&
        !StoreRegionService.instance.isRussianUser &&
        RemoteConfigService.instance.isLayerLockEnabled &&
        layerCount >= freeLayerLimit &&
        !TimedUnlockService.instance.isActive(TimedUnlock.extraLayers);
  }
}
