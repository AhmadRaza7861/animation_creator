import 'dart:ui' as ui;

import 'package:dummy/package_code/src/helper/layer_compositor.dart';
import 'package:dummy/package_code/src/paint_contents/layer_data.dart';
import 'package:dummy/package_code/src/paint_contents/simple_line.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Horizontal line across y=50 from x0 to x1 on a 100x100 canvas.
SimpleLine _line(Color color, double width, double x0, double x1) {
  final line = SimpleLine()
    ..paint = (Paint()
      ..color = color
      ..strokeWidth = width
      ..style = PaintingStyle.stroke);
  line.startDraw(Offset(x0, 50));
  line.drawing(Offset(x1, 50));
  return line;
}

LayerData _layer(String id, List<SimpleLine> items,
        {bool clip = false,
        bool visible = true,
        BlendMode blend = BlendMode.srcOver,
        double opacity = 1.0}) =>
    LayerData(
      id: id,
      history: items,
      currentIndex: items.length,
      clipToBelow: clip,
      isVisible: visible,
      blendMode: blend,
      opacity: opacity,
    );

Future<List<int>> _render(List<LayerData> layers) async {
  const size = Size(100, 100);
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder, Offset.zero & size);
  compositeLayers(
    canvas,
    Offset.zero & size,
    layers,
    drawContent: (c, l) => l.drawHistory(c, size, false),
  );
  final img = await recorder.endRecording().toImage(100, 100);
  final data = await img.toByteData(format: ui.ImageByteFormat.rawRgba);
  return data!.buffer.asUint8List();
}

List<int> _px(List<int> rgba, int x, int y) {
  final i = (y * 100 + x) * 4;
  return rgba.sublist(i, i + 4);
}

const red = Color(0xFFFF0000);
const blue = Color(0xFF0000FF);
const green = Color(0xFF00FF00);

void main() {
  test('clipped layer only shows over its base', () async {
    // Top-first: clipped blue line across, base red line x 10..50.
    final rgba = await _render([
      _layer('clip', [_line(blue, 30, 0, 100)], clip: true),
      _layer('base', [_line(red, 20, 10, 50)]),
    ]);
    expect(_px(rgba, 30, 50), [0, 0, 255, 255]); // over base: blue
    expect(_px(rgba, 80, 50)[3], 0); // outside base: nothing
  });

  test('layers below the base are not affected', () async {
    final rgba = await _render([
      _layer('clip', [_line(blue, 30, 0, 100)], clip: true),
      _layer('base', [_line(red, 20, 10, 50)]),
      _layer('bg', [_line(green, 100, 0, 100)]),
    ]);
    expect(_px(rgba, 80, 50), [0, 255, 0, 255]);
    expect(_px(rgba, 30, 50), [0, 0, 255, 255]);
  });

  test('without clipping the same stack spills', () async {
    final rgba = await _render([
      _layer('top', [_line(blue, 30, 0, 100)]),
      _layer('base', [_line(red, 20, 10, 50)]),
    ]);
    expect(_px(rgba, 80, 50), [0, 0, 255, 255]);
  });

  test('hidden base hides its clipped layers', () async {
    final rgba = await _render([
      _layer('clip', [_line(blue, 30, 0, 100)], clip: true),
      _layer('base', [_line(red, 20, 10, 50)], visible: false),
    ]);
    expect(_px(rgba, 30, 50)[3], 0);
  });

  test('clipped layer with no base draws normally', () async {
    final rgba = await _render([
      _layer('clip', [_line(blue, 30, 0, 100)], clip: true),
    ]);
    expect(_px(rgba, 80, 50), [0, 0, 255, 255]);
  });

  test('two clipped layers share one base, top one wins', () async {
    final rgba = await _render([
      _layer('c2', [_line(green, 10, 20, 100)], clip: true),
      _layer('c1', [_line(blue, 30, 0, 100)], clip: true),
      _layer('base', [_line(red, 20, 10, 50)]),
    ]);
    expect(_px(rgba, 30, 50), [0, 255, 0, 255]);
    expect(_px(rgba, 15, 50), [0, 0, 255, 255]);
    expect(_px(rgba, 80, 50)[3], 0);
  });

  test('multiply clipped layer blends with the base', () async {
    // Base white, clipped multiply red -> red over base, nothing outside.
    const white = Color(0xFFFFFFFF);
    final rgba = await _render([
      _layer('clip', [_line(red, 30, 0, 100)],
          clip: true, blend: BlendMode.multiply),
      _layer('base', [_line(white, 20, 10, 50)]),
    ]);
    expect(_px(rgba, 30, 50), [255, 0, 0, 255]);
    expect(_px(rgba, 80, 50)[3], 0);
  });

  test('clip group range and base lookup', () {
    final layers = [
      _layer('top', []),
      _layer('c2', [], clip: true),
      _layer('c1', [], clip: true),
      _layer('base', []),
      _layer('bottom', []),
    ];
    expect(clipBaseIndex(layers, 1), 3);
    expect(clipBaseIndex(layers, 2), 3);
    expect(clipBaseIndex(layers, 0), isNull);
    expect(clipGroupRange(layers, 1), (top: 1, base: 3));
    expect(clipGroupRange(layers, 3), (top: 1, base: 3));
    expect(clipGroupRange(layers, 0), isNull);
    expect(clipGroupRange(layers, 4), isNull);
  });
}
