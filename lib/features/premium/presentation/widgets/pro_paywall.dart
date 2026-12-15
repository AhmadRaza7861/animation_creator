import 'package:flutter/material.dart';

import '../../../../core/services/analytics_service.dart';
import '../../../templates/data/tutorial_access_service.dart';
import '../../data/premium_cache_service.dart';
import '../screens/premium_screen.dart';

/// Opens the Pro screen for a locked feature (no ad option).
class ProPaywall {
  ProPaywall._();

  /// Returns true when the feature may be used now: it was not locked, or
  /// the user bought / restored Pro on the Pro screen.
  ///
  /// [feature] is the analytics name, e.g. `select_tool` logs
  /// `select_tool_locked_tap {flow: paywall}`.
  static Future<bool> request(
    BuildContext context, {
    required String feature,
    required bool Function() isLocked,
  }) async {
    if (!isLocked()) return true;
    AnalyticsService.instance.logEvent(
      name: '${feature}_locked_tap',
      parameters: {'flow': 'paywall'},
    );
    await PremiumScreen.show(context);
    if (PremiumCacheService.cachedIsPro) {
      TutorialAccessService.instance.setPro(true);
    }
    return !isLocked();
  }
}
