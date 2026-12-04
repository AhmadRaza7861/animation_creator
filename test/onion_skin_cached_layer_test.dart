import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:dummy/package_code/paint_contents.dart';
import 'package:dummy/package_code/src/drawing_controller.dart';

/// The onion skin now draws neighbour frames with [DrawingController.drawLayerCached]
/// (one cached image) instead of replaying every stroke with drawHistory —
/// replaying made drawing lag on frame 2+. The picture must stay the same.
void main() {
  const Size size = Size(300, 300);

  Future<Uint8List> render(void Function(Canvas c) draw) async {
    final rec = ui.PictureRecorder();
    final canvas = Canvas(rec, Offset.zero & size);
    canvas.drawRect(Offset.zero & size, Paint()..color = Colors.white);
    // Same wrapping as the onion skin: faded saveLayer around the layer.
    canvas.saveLayer(Offset.zero & size, Paint()..color = Colors.white.withValues(alpha: 0.4));
    canvas.saveLayer(Offset.zero & size, Paint());
    draw(canvas);
    canvas.restore();
    canvas.restore();
    final img = await rec.endRecording().toImage(300, 300);
    final data = await img.toByteData(format: ui.ImageByteFormat.rawRgba);
    img.dispose();
    return data!.buffer.asUint8List();
  }

  DrawingController buildFrame() {
    final c = DrawingController();
    c.setStyle(color: Colors.black, strokeWidth: 8);
    c.setPaintContent(SimpleLine());
    for (int i = 0; i < 12; i++) {
      c.startDraw(Offset(20, 20.0 + i * 20));
      for (int p = 1; p <= 25; p++) {
        c.drawing(Offset(20.0 + p * 10, 20.0 + i * 20 + (p % 4) * 3));
      }
      c.endDraw();
    }
    // An eraser stroke too, so the cached path must keep holes.
    c.setPaintContent(Eraser());
    c.setStyle(strokeWidth: 20);
    c.startDraw(const Offset(150, 0));
    for (int p = 1; p <= 30; p++) {
      c.drawing(Offset(150, p * 10.0));
    }
    c.endDraw();
    return c;
  }

  testWidgets('cached neighbour layer looks the same as replaying its strokes', (tester) async {
    await tester.runAsync(() async {
      final frame = buildFrame();
      final layer = frame.layers.first;
      expect(layer.currentIndex, 13);

      final Uint8List replayed = await render((c) => layer.drawHistory(c, size, true));

      // First call has no cache yet: draws strokes and starts baking one.
      frame.drawLayerCached(Canvas(ui.PictureRecorder()), size, layer, true);
      await Future<void>.delayed(const Duration(milliseconds: 500));

      final Uint8List cached = await render((c) => frame.drawLayerCached(c, size, layer, true));

      // Compare 10x10-pixel block averages: the cache is a raster, so only
      // anti-aliased edges and stroke-chunk seams may differ, not content.
      double blockMean(Uint8List px, int bx, int by) {
        int sum = 0;
        for (int y = by * 10; y < by * 10 + 10; y++) {
          for (int x = bx * 10; x < bx * 10 + 10; x++) {
            sum += px[(y * 300 + x) * 4]; // red channel (grey ink)
          }
        }
        return sum / 100;
      }

      double worst = 0;
      for (int by = 0; by < 30; by++) {
        for (int bx = 0; bx < 30; bx++) {
          final double d = (blockMean(replayed, bx, by) - blockMean(cached, bx, by)).abs();
          if (d > worst) worst = d;
        }
      }
      expect(worst, lessThan(20), reason: 'cached onion skin must look the same (worst block diff $worst)');

      // Holes from the eraser are preserved (column x=150 is white-ish).
      int idx(int x, int y) => (y * 300 + x) * 4;
      expect(cached[idx(150, 100)], greaterThan(240));
      // And ink is still there next to it (faded to 40%: ~153).
      expect(cached[idx(60, 100)], lessThan(200));
      frame.dispose();
    });
  });
}
