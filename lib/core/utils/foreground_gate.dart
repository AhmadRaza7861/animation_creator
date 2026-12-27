import 'dart:async';

import 'package:flutter/widgets.dart';

/// Holds heavy GPU work (picture.toImage / readbacks) while the app is not
/// in the foreground.
///
/// Why: when the app goes to the background (Home button, a full-screen ad
/// opening its own Activity, ...) Android destroys the Flutter surface on the
/// main thread, and `Shell::OnPlatformViewDestroyed` blocks the main thread
/// until the raster thread has finished its queued work. On low-end phones a
/// big offscreen render (export frame, project thumbnail) kept the raster
/// thread busy long enough to trigger "Input dispatching timed out" ANRs
/// (Play Console, v1.0.10). Waiting here means no NEW heavy job is queued
/// while the app is leaving or away; the work continues on return.
class ForegroundGate {
  ForegroundGate._();

  /// Tests only: replaces the real lifecycle state.
  @visibleForTesting
  static AppLifecycleState? Function()? debugStateOverride;

  static AppLifecycleState? get _state =>
      (debugStateOverride ?? () => WidgetsBinding.instance.lifecycleState)();

  /// True when heavy GPU work may run now. Unknown state (e.g. before the
  /// first frame) counts as foreground so nothing ever stalls at startup.
  static bool get isForeground {
    final AppLifecycleState? s = _state;
    return s == null || s == AppLifecycleState.resumed;
  }

  /// Completes as soon as the app is in the foreground. Polls cheaply
  /// (no listeners to leak) and stops early when [isCancelled] returns true.
  static Future<void> waitUntilForeground({
    bool Function()? isCancelled,
    Duration pollInterval = const Duration(milliseconds: 250),
  }) async {
    while (!isForeground) {
      if (isCancelled != null && isCancelled()) return;
      await Future<void>.delayed(pollInterval);
    }
  }
}
