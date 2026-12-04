import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';

/// Waits until Flutter's raster (GPU) thread has finished the work that was
/// queued before this call. Call it right before showing a full-screen ad.
///
/// Why: a full-screen ad opens its own Activity, so ours is stopped and
/// Android destroys the Flutter surface on the main thread. That call
/// (`Shell::OnPlatformViewDestroyed`) blocks the main thread until the
/// raster thread is free. On low-end MediaTek/Unisoc GPUs a heavy canvas can
/// keep the raster thread busy for seconds, and the blocked main thread was
/// reported as an ANR ("Input dispatching timed out", Play Console v1.0.7).
///
/// How: a 1x1 `toImage` is queued on the same raster thread, after any frame
/// or bake already waiting there, so it completes only when they are done.
///
/// Never blocks ads: returns false if the GPU is still busy after [timeout]
/// (callers then show the ad anyway) and true on any unexpected error.
Future<bool> waitForRasterIdle({
  Duration timeout = const Duration(seconds: 2),
}) async {
  try {
    await (debugRasterFenceOverride ?? _rasterFence)().timeout(timeout);
    return true;
  } on TimeoutException {
    debugPrint('[Ads] GPU still busy after ${timeout.inMilliseconds} ms: showing full-screen ad anyway');
    return false;
  } catch (e) {
    debugPrint('[Ads] raster fence error (showing ad anyway): $e');
    return true;
  }
}

/// Tests only: replaces the real GPU fence (e.g. to simulate a busy GPU).
@visibleForTesting
Future<void> Function()? debugRasterFenceOverride;

Future<void> _rasterFence() async {
  final WidgetsBinding binding = WidgetsBinding.instance;
  // Let a frame that is being built reach the raster thread first. Only when
  // visible: frames are not produced in the background.
  if (binding.lifecycleState == AppLifecycleState.resumed) {
    await binding.endOfFrame;
  }
  final ui.PictureRecorder recorder = ui.PictureRecorder();
  Canvas(recorder).drawRect(const Rect.fromLTWH(0, 0, 1, 1), Paint());
  final ui.Picture picture = recorder.endRecording();
  try {
    final ui.Image image = await picture.toImage(1, 1);
    image.dispose();
  } finally {
    picture.dispose();
  }
}
