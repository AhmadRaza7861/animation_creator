import 'dart:convert';
import 'dart:ui';

import 'package:dummy/package_code/paint_contents.dart';
import 'package:dummy/package_code/src/draw_path/draw_path.dart';
import 'package:dummy/package_code/src/drawing_controller.dart';
import 'package:dummy/package_code/src/paint_contents/clipped.dart';
import 'package:dummy/package_code/src/paint_contents/shape_sticker.dart';
import 'package:flutter_test/flutter_test.dart';

/// Regression for the `_Map.addAll ← PaintContent.toJson ← ClippedHistoryContent`
/// ANR: a frame with many strokes and repeatedly-lassoed (nested) stickers was
/// serialised in one blocking run. getLayersConfig must now yield, and its
/// output must stay exactly the same.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  void drawStroke(DrawingController c, int n) {
    final double y = 10.0 + (n % 500);
    c.startDraw(Offset(10, y));
    for (int p = 1; p < 30; p++) {
      c.drawing(Offset(10.0 + p * 3, y + (p % 3)));
    }
    c.endDraw();
  }

  /// Mimics lasso → stamp repeated [depth] times over the same area: each new
  /// sticker copies the current history, including the previous sticker.
  void addNestedLassoStickers(DrawingController c, int depth) {
    for (int d = 0; d < depth; d++) {
      final List<PaintContent> copy =
          c.getHistory.take(c.currentIndex).map((e) => e.copy()).toList();
      final ClippedHistoryContent clipped = ClippedHistoryContent(
        copy,
        DrawPath(),
        const Rect.fromLTWH(0, 0, 200, 200),
        canvasSize: const Size(1080, 1920),
      );
      c.addContent(ShapeStickerContent(
        child: clipped,
        offset: const Offset(100, 100),
        scale: 1,
        rotation: 0,
        size: const Size(200, 200),
      ));
    }
  }

  /// The old, fully synchronous serialisation (reference output).
  List<Map<String, dynamic>> referenceConfig(DrawingController c) => [
        for (final layer in c.layers)
          {
            'id': layer.id,
            'name': layer.name,
            'isVisible': layer.isVisible,
            'isLocked': layer.isLocked,
            'isGuide': layer.isGuide,
            'opacity': layer.opacity,
            'blendMode': layer.blendMode.index,
            'currentIndex': layer.currentIndex.clamp(0, layer.history.length),
            'history': [
              for (final h in layer.history.take(layer.currentIndex)) h.toJson(),
            ],
          },
      ];

  test('heavy frame with nested lasso stickers: same output, UI isolate keeps running', () async {
    final DrawingController c = DrawingController();
    c.setPaintContent(FreehandLine());
    for (int i = 0; i < 400; i++) {
      drawStroke(c, i);
    }
    addNestedLassoStickers(c, 6);
    for (int i = 400; i < 600; i++) {
      drawStroke(c, i);
    }

    final String expected = jsonEncode(referenceConfig(c));

    int ticks = 0;
    bool done = false;
    final Future<List<Map<String, dynamic>>> job = c.getLayersConfig();
    job.whenComplete(() => done = true);
    final Stopwatch sw = Stopwatch()..start();
    while (!done) {
      await Future<void>.delayed(Duration.zero);
      ticks++;
    }
    sw.stop();
    final String actual = jsonEncode(await job);

    expect(actual, expected, reason: 'serialised data must be unchanged');
    // Only meaningful when the work took longer than one 8 ms slice.
    if (sw.elapsedMilliseconds > 30) {
      expect(ticks, greaterThan(1), reason: 'must yield to the event loop');
    }
    // ignore: avoid_print
    print('getLayersConfig: ${sw.elapsedMilliseconds} ms, $ticks event-loop turns, '
        '${(actual.length / 1024 / 1024).toStringAsFixed(1)} MB');
    c.dispose();
  });
}
