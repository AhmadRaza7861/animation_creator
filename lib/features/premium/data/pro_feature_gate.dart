import '../../../core/services/remote_config_service.dart';
import '../../templates/data/tutorial_access_service.dart';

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
}
