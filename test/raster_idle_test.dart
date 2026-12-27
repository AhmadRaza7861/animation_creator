import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:dummy/services/addHelper/raster_idle.dart';

/// Full-screen ads now wait for the GPU (raster) thread to be idle before
/// opening, to avoid the `Shell::OnPlatformViewDestroyed` ANR.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('resolves true once queued GPU work is done', () async {
    final Stopwatch sw = Stopwatch()..start();
    expect(await waitForRasterIdle(), isTrue);
    expect(sw.elapsedMilliseconds, lessThan(3000));
  });

  test('gives up after the timeout when the GPU stays busy (ad is shown anyway)', () async {
    debugRasterFenceOverride = () => Completer<void>().future; // never idle
    addTearDown(() => debugRasterFenceOverride = null);
    expect(await waitForRasterIdle(timeout: const Duration(milliseconds: 100)), isFalse);
  });

  test('returns true on unexpected errors so ads keep working', () async {
    debugRasterFenceOverride = () async => throw StateError('boom');
    addTearDown(() => debugRasterFenceOverride = null);
    expect(await waitForRasterIdle(), isTrue);
  });
}
