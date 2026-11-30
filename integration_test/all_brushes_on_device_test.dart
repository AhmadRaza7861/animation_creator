import 'dart:math';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:dummy/package_code/paint_contents.dart';
import 'package:dummy/package_code/src/drawing_bar/brush_presets.dart';
import 'package:dummy/package_code/src/drawing_controller.dart';
import 'package:dummy/package_code/src/paint_contents/paint_content_decoder.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

/// Runs ON THE DEVICE (real GPU, real engine):
///   flutter test integration_test/all_brushes_on_device_test.dart -d <id>
///
/// For every brush preset and every tip shape: draw a stroke through the real
/// DrawingController, render it, and check it produced visible pixels; check
/// undo/redo; check it survives save → load; and time it on the device.
const Size _size = Size(400, 300);

List<Offset> _wave() => <Offset>[
      for (int i = 0; i <= 60; i++)
        Offset(30 + i * 5.6, 150 + 70 * sin(i / 6)),
    ];

Future<int> _inkPixels(List<PaintContent> contents) async {
  final ui.PictureRecorder rec = ui.PictureRecorder();
  final Canvas c = Canvas(rec, Offset.zero & _size);
  c.drawRect(Offset.zero & _size, Paint()..color = Colors.white);
  for (final PaintContent p in contents) {
    p.draw(c, _size, false);
  }
  final ui.Image img = await rec.endRecording().toImage(_size.width.toInt(), _size.height.toInt());
  final ByteData data = (await img.toByteData(format: ui.ImageByteFormat.rawRgba))!;
  img.dispose();
  int ink = 0;
  for (int i = 0; i < data.lengthInBytes; i += 4) {
    final int r = data.getUint8(i), g = data.getUint8(i + 1), b = data.getUint8(i + 2);
    if ((255 - r) + (255 - g) + (255 - b) > 60) ink++;
  }
  return ink;
}

class _Result {
  _Result(this.name, this.ink, this.ms, this.problem);
  final String name;
  final int ink;
  final int ms;
  final String? problem;
}

Future<_Result> _exercise(String name, PaintContent Function() create) async {
  try {
    final DrawingController c = DrawingController();
    c.setPaintContent(create());
    c.setStyle(strokeWidth: 14, color: Colors.black);
    final List<Offset> pts = _wave();
    final Stopwatch sw = Stopwatch()..start();
    c.startDraw(pts.first);
    for (final Offset p in pts.skip(1)) {
      c.drawing(p);
    }
    c.endDraw();
    final List<PaintContent> history = List<PaintContent>.from(c.getHistory);
    final int ink = await _inkPixels(history);
    sw.stop();

    if (history.length != 1) {
      return _Result(name, ink, sw.elapsedMilliseconds, 'history has ${history.length} items, expected 1');
    }
    if (ink < 40) {
      return _Result(name, ink, sw.elapsedMilliseconds, 'drew almost nothing ($ink px)');
    }
    // Undo / redo
    c.undo();
    if (c.activeLayer.value!.currentIndex != 0) {
      return _Result(name, ink, sw.elapsedMilliseconds, 'undo did not remove the stroke');
    }
    c.redo();
    if (c.activeLayer.value!.currentIndex != 1) {
      return _Result(name, ink, sw.elapsedMilliseconds, 'redo did not restore the stroke');
    }
    // Save → load
    final Map<String, dynamic> json = history.first.toJson();
    final PaintContent? restored = decodePaintContent(json['type'] as String, json);
    if (restored == null) {
      return _Result(name, ink, sw.elapsedMilliseconds, 'could not be loaded back after saving');
    }
    final int reInk = await _inkPixels(<PaintContent>[restored]);
    if (reInk < ink * 0.5) {
      return _Result(name, ink, sw.elapsedMilliseconds,
          'after save+load draws much less ($reInk vs $ink px)');
    }
    c.dispose();
    return _Result(name, ink, sw.elapsedMilliseconds, null);
  } catch (e, st) {
    return _Result(name, 0, 0, 'THREW: $e\n$st');
  }
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  void report(String title, List<_Result> results) {
    final List<_Result> bad = results.where((_Result r) => r.problem != null).toList();
    final List<_Result> slow = List<_Result>.from(results)..sort((a, b) => b.ms.compareTo(a.ms));
    // ignore: avoid_print
    print('[$title] ${results.length} tested, ${bad.length} problems. '
        'Slowest: ${slow.take(5).map((r) => '${r.name}=${r.ms}ms').join(', ')}');
    for (final _Result r in bad) {
      // ignore: avoid_print
      print('[$title] PROBLEM ${r.name}: ${r.problem}');
    }
    expect(bad.map((r) => '${r.name}: ${r.problem}').toList(), isEmpty);
  }

  testWidgets('every brush preset draws, undoes, redoes and survives save/load', (WidgetTester t) async {
    final List<_Result> results = <_Result>[];
    await t.runAsync(() async {
      for (final BrushPreset p in kDefaultBrushPresets) {
        results.add(await _exercise('${p.id} (${p.name})', p.create));
      }
    });
    report('presets', results);
  });

  testWidgets('every tip shape draws, undoes, redoes and survives save/load', (WidgetTester t) async {
    final List<_Result> results = <_Result>[];
    await t.runAsync(() async {
      for (final BrushTipKind k in BrushTipKind.values) {
        for (final double hardness in <double>[1.0, 0.5]) {
          results.add(await _exercise('tip ${k.name} h=$hardness',
              () => TipBrush(kind: k, hardness: hardness, spacing: 0.3)));
        }
      }
    });
    report('tips', results);
  });

  testWidgets('150 strokes on one layer: the first is never deleted', (WidgetTester t) async {
    await t.runAsync(() async {
      final DrawingController c = DrawingController();
      c.setPaintContent(FreehandLine());
      for (int i = 0; i < 150; i++) {
        c.startDraw(Offset(10, 10.0 + i));
        c.drawing(Offset(40, 10.0 + i));
        c.drawing(Offset(80, 10.0 + i));
        c.endDraw();
      }
      expect(c.activeLayer.value!.history.length, 150);
      c.dispose();
    });
  });
}
