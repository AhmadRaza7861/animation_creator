import 'package:flutter/material.dart';

import '../../../premium/data/pro_feature_gate.dart';
import '../../../premium/presentation/widgets/pro_paywall.dart';

/// Pro lock for the editor's Select tool (iOS free users, not Russian).
///
/// - Not locked (Pro, Android, Russian user, Remote Config off): allowed.
/// - Locked: the Pro screen opens directly; the tool opens only if the user
///   bought or restored Pro there.
class SelectToolLock {
  SelectToolLock._();

  /// Returns true when the Select tool may be used now.
  static Future<bool> requestAccess(BuildContext context) => ProPaywall.request(
        context,
        feature: 'select_tool',
        isLocked: () => ProFeatureGate.isSelectToolLocked,
      );
}
