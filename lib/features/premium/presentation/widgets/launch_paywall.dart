import 'package:flutter/widgets.dart';

import '../../../../core/services/analytics_service.dart';
import '../../../../core/services/remote_config_service.dart';
import '../../../templates/data/tutorial_access_service.dart';
import '../../data/premium_cache_service.dart';
import '../../data/store_region_service.dart';
import '../screens/premium_screen.dart';

/// Opens the Pro screen once per app launch, when the user first reaches the
/// home screen: right after the splash, or right after onboarding for new
/// users.
///
/// Same audience rules as the Pro locks: iOS only, never for Pro users, never
/// for Russian users (App Store country Russia or Remote Config
/// `is_russian`), and switchable with Remote Config `launch_paywall_enabled`.
class LaunchPaywall {
  LaunchPaywall._();

  static bool _shownThisLaunch = false;

  /// Delay so the home screen's own fade-in finishes first.
  static const Duration openDelay = Duration(milliseconds: 500);

  static bool get shouldShow {
    if (_shownThisLaunch) return false;
    final access = TutorialAccessService.instance;
    return access.platformLocks &&
        !access.isPro &&
        !PremiumCacheService.cachedIsPro &&
        !StoreRegionService.instance.isRussianUser &&
        RemoteConfigService.instance.isLaunchPaywallEnabled;
  }

  /// Shows the Pro screen if [shouldShow]. Never shows twice in one launch,
  /// even if the home screen is rebuilt or opened again.
  static Future<void> maybeShow(BuildContext context) async {
    if (!shouldShow) return;
    _shownThisLaunch = true;
    // ignore: discarded_futures
    AnalyticsService.instance.logEvent(
      name: 'launch_paywall_shown',
      parameters: const {'flow': 'paywall'},
    );
    await PremiumScreen.show(context);
  }

  @visibleForTesting
  static void resetForTest() => _shownThisLaunch = false;
}
