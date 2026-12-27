import 'dart:ui' as ui;

import 'package:dummy/package_code/src/paint_contents/fill.dart';
import 'package:dummy/package_code/src/paint_contents/layer_data.dart';
import 'package:dummy/package_code/src/paint_contents/simple_line.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Draws a horizontal line through the middle of a 100x100 canvas.
SimpleLine _line(Color color, double width, double x0, double x1,
    {bool alphaLocked = false}) {
  final line = SimpleLine()
    ..paint = (Paint()
      ..color = color
      ..strokeWidth = width
      ..style = PaintingStyle.stroke
      ..blendMode = alphaLocked ? BlendMode.srcATop : BlendMode.srcOver);
  line.startDraw(Offset(x0, 50));
  line.drawing(Offset(x1, 50));
  return line;
}

Future<List<int>> _render(LayerData layer, {Color? below}) async {
  const size = Size(100, 100);
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder, Offset.zero & size);
  if (below != null) {
    canvas.drawRect(Offset.zero & size, Paint()..color = below);
  }
  canvas.saveLayer(Offset.zero & size, Paint());
  layer.drawHistory(canvas, size, false);
  canvas.restore();
  final img = await recorder.endRecording().toImage(100, 100);
  final data = await img.toByteData(format: ui.ImageByteFormat.rawRgba);
  return data!.buffer.asUint8List();
}

List<int> _px(List<int> rgba, int x, int y) {
  final i = (y * 100 + x) * 4;
  return rgba.sublist(i, i + 4);
}

void main() {
  test('alpha-locked stroke only paints over existing pixels', () async {
    final layer = LayerData(id: 'l', history: [
      // Base: red line from x=10..50, 20px thick.
      _line(const Color(0xFFFF0000), 20, 10, 50),
      // Alpha-locked blue line across the whole canvas.
      _line(const Color(0xFF0000FF), 30, 0, 100, alphaLocked: true),
    ], currentIndex: 2);

    final rgba = await _render(layer);
    // Over the red base: blue, fully opaque.
    expect(_px(rgba, 30, 50), [0, 0, 255, 255]);
    // Outside the base: still transparent (lock kept transparency).
    expect(_px(rgba, 80, 50)[3], 0);
  });

  test('alpha lock is relative to its own layer, not layers below', () async {
    final layer = LayerData(id: 'l', history: [
      _line(const Color(0xFFFF0000), 20, 10, 50),
      _line(const Color(0xFF0000FF), 30, 0, 100, alphaLocked: true),
    ], currentIndex: 2);

    // A green background below must not be painted on.
    final rgba = await _render(layer, below: const Color(0xFF00FF00));
    expect(_px(rgba, 80, 50), [0, 255, 0, 255]);
    expect(_px(rgba, 30, 50), [0, 0, 255, 255]);
  });

  test('normal strokes are unchanged', () async {
    final layer = LayerData(id: 'l', history: [
      _line(const Color(0xFF0000FF), 30, 0, 100),
    ], currentIndex: 1);
    final rgba = await _render(layer);
    expect(_px(rgba, 80, 50), [0, 0, 255, 255]);
  });

  test('locked paint marker is restored after drawing', () async {
    final locked = _line(const Color(0xFF0000FF), 30, 0, 100, alphaLocked: true);
    final layer = LayerData(id: 'l', history: [locked], currentIndex: 1);
    await _render(layer);
    expect(locked.paint.blendMode, BlendMode.srcATop);
    expect(isAlphaLockedContent(locked), isTrue);
  });

  test('alpha-locked overlay fill only recolours existing pixels', () async {
    // Fill image covering the whole canvas (as a flood region spanning
    // pixels that belong to other layers would).
    final rec = ui.PictureRecorder();
    Canvas(rec, const Rect.fromLTWH(0, 0, 100, 100))
        .drawRect(const Rect.fromLTWH(0, 0, 100, 100), Paint()..color = const Color(0xFF0000FF));
    final fillImage = await rec.endRecording().toImage(100, 100);

    final fill = FillContent.data(
      image: fillImage,
      paint: Paint()
        ..color = const Color(0xFF0000FF)
        ..blendMode = BlendMode.srcATop,
      isUnderneath: false,
    );
    final layer = LayerData(id: 'l', history: [
      _line(const Color(0xFFFF0000), 20, 10, 50),
      fill,
    ], currentIndex: 2);

    final rgba = await _render(layer, below: const Color(0xFF00FF00));
    expect(_px(rgba, 30, 50), [0, 0, 255, 255]); // recoloured
    expect(_px(rgba, 80, 50), [0, 255, 0, 255]); // background untouched
    expect(_px(rgba, 30, 10), [0, 255, 0, 255]); // background untouched
  });
}
