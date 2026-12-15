import '../../../core/services/remote_config_service.dart';
import '../../templates/data/tutorial_access_service.dart';
import 'store_region_service.dart';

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
}
