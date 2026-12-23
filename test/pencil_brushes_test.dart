import 'dart:ui' as ui;

import 'package:dummy/package_code/paint_contents.dart';
import 'package:dummy/package_code/src/drawing_bar/brush_presets.dart';
import 'package:dummy/package_code/src/paint_contents/paint_content_decoder.dart';
import 'package:dummy/package_code/src/paint_contents/paper_tooth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Pencils & Sketch brushes: paper-tooth pencils, strand sketch, and
/// backward compatibility for strokes saved by older app versions.
PaintContent decodePaintContentForTest(Map<String, dynamic> json) =>
    decodePaintContent(json['type'] as String, json)!;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  BrushPreset preset(String id) =>
      kDefaultBrushPresets.firstWhere((p) => p.id == id);

  PaintContent stroke(PaintContent b, {double w = 10}) {
    b.paint = Paint()
      ..color = const Color(0xFF222222)
      ..strokeWidth = w
      ..style = PaintingStyle.stroke;
    b.startDraw(const Offset(10, 50));
    for (int i = 1; i <= 40; i++) {
      b.drawing(Offset(10 + i * 7.0, 50 + (i.isEven ? 6 : -6)));
    }
    return b;
  }

  Future<int> inkedPixels(PaintContent b) async {
    final rec = ui.PictureRecorder();
    b.draw(Canvas(rec), const Size(320, 100), false);
    final pic = rec.endRecording();
    final img = await pic.toImage(320, 100);
    final bd = await img.toByteData();
    pic.dispose();
    img.dispose();
    int n = 0;
    final bytes = bd!.buffer.asUint8List();
    for (int i = 3; i < bytes.length; i += 4) {
      if (bytes[i] > 8) n++;
    }
    return n;
  }

  setUpAll(PaperTooth.warmUp);

  group('Category', () {
    test('Pencils & Sketch holds only drawing tools', () {
      final ids = kBrushPresetCategories.entries
          .where((e) => e.value == 'Pencils & Sketch')
          .map((e) => e.key)
          .toSet();
      expect(ids, {'sketch', 'crayon', 'pencil', 'pencilH', 'pencilHB', 'pencil6B', 'grain'});
      expect(kBrushPresetCategories['sand'], 'Nature & Elements');
      expect(kBrushPresetCategories['scratches'], 'Patterns & 3D');
    });

    test('pencil grades get darker from H to 6B', () {
      double opacityOf(String id) => (preset(id).create() as PencilLine).opacity;
      expect(opacityOf('pencilH'), lessThan(opacityOf('pencilHB')));
      expect(opacityOf('pencilHB'), lessThan(opacityOf('pencil')));
      expect(opacityOf('pencil'), lessThan(opacityOf('pencil6B')));
      // Softer lead = smoother: less paper texture.
      double tooth(String id) => (preset(id).create() as PencilLine).paperTooth;
      expect(tooth('pencil6B'), lessThan(tooth('pencilH')));
    });
  });

  group('Saved strokes', () {
    test('old PencilLine JSON (no paperTooth) keeps the legacy grain look', () {
      final json = PencilLine(density: 14, opacity: 0.85, spread: 1.05, speck: 0.1, core: 0.45)
          .copy()
          .toJson();
      expect(json.containsKey('paperTooth'), isFalse);
      final back = PencilLine.fromJson(json);
      expect(back.paperTooth, 0);
      expect(back.supportsActiveRangeBaking, isTrue);
    });

    test('new paper-tooth pencil round-trips through JSON', () {
      final p = stroke(preset('pencil6B').create()) as PencilLine;
      final back = decodePaintContentForTest(p.toJson()) as PencilLine;
      expect(back.paperTooth, p.paperTooth);
      expect(back.toothScale, p.toothScale);
      expect(back.edgeRough, p.edgeRough);
      expect(back.taperMin, p.taperMin);
      expect(back.points.length, p.points.length);
      expect(back.copy().paperTooth, p.paperTooth);
    });

    test('old SketchLine JSON (no style) keeps the original look', () {
      final legacy = SketchLine.data(points: const [Offset(0, 0)], paint: Paint(), style: 1);
      final json = legacy.toJson();
      final back = SketchLine.fromJson(json);
      expect(back.style, 1);
      expect(SketchLine().style, 2);
      final fresh = decodePaintContentForTest(stroke(SketchLine()).toJson()) as SketchLine;
      expect(fresh.style, 2);
    });
  });

  group('Paper texture', () {
    test('is ready after warm-up and gives a repeating shader', () {
      expect(PaperTooth.isReady, isTrue);
      expect(PaperTooth.shader(1.0, 0.5), isNotNull);
      expect(identical(PaperTooth.shader(1.0, 0.5), PaperTooth.shader(1.0, 0.45)), isTrue);
      expect(PaperTooth.shader(1.0, 0.97), isNull); // invisible texture → plain fill
    });

    testWidgets('tile wraps seamlessly: no transparent seam at tile edges', (tester) async {
      await tester.runAsync(() async {
        // A big pencil fill across several tile repeats: every pixel inside
        // must carry ink (the iPhone showed white seam lines at tile edges).
        final b = PencilLine(opacity: 1, paperTooth: 0.6, toothScale: 1.0, taperMin: 1)
          ..paint = (Paint()
            ..color = Colors.black
            ..strokeWidth = 120);
        b.startDraw(const Offset(0, 300));
        for (int x = 4; x <= 800; x += 4) {
          b.drawing(Offset(x.toDouble(), 300));
        }
        final rec = ui.PictureRecorder();
        b.draw(Canvas(rec), const Size(800, 600), false);
        final pic = rec.endRecording();
        final img = await pic.toImage(800, 600);
        final bytes = (await img.toByteData())!.buffer.asUint8List();
        pic.dispose();
        img.dispose();
        int minAlpha = 255;
        for (int y = 260; y < 340; y++) {
          for (int x = 60; x < 740; x++) {
            final int a = bytes[(y * 800 + x) * 4 + 3];
            if (a < minAlpha) minAlpha = a;
          }
        }
        expect(minAlpha, greaterThan(60));
      });
    });
  });

  group('Rendering', () {
    testWidgets('every Pencils & Sketch brush draws visibly at 2px, 10px and 30px', (tester) async {
      await tester.runAsync(() async {
        for (final id in ['sketch', 'crayon', 'pencil', 'pencilH', 'pencilHB', 'pencil6B', 'grain', 'sand']) {
          for (final w in [2.0, 10.0, 30.0]) {
            final n = await inkedPixels(stroke(preset(id).create(), w: w));
            expect(n, greaterThan(150), reason: '$id at ${w}px drew only $n pixels');
          }
        }
      });
    });

    testWidgets('6B covers more ink than H at the same size', (tester) async {
      await tester.runAsync(() async {
        Future<int> dark(String id) async {
          final b = stroke(preset(id).create(), w: 16);
          final rec = ui.PictureRecorder();
          b.draw(Canvas(rec), const Size(320, 100), false);
          final pic = rec.endRecording();
          final img = await pic.toImage(320, 100);
          final bytes = (await img.toByteData())!.buffer.asUint8List();
          pic.dispose();
          img.dispose();
          int sum = 0;
          for (int i = 3; i < bytes.length; i += 4) {
            sum += bytes[i];
          }
          return sum;
        }

        expect(await dark('pencil6B'), greaterThan((await dark('pencilH')) * 1.6));
      });
    });

    testWidgets('a single tap draws a dot', (tester) async {
      await tester.runAsync(() async {
        final b = preset('pencil').create()
          ..paint = (Paint()
            ..color = Colors.black
            ..strokeWidth = 12);
        b.startDraw(const Offset(50, 50));
        expect(await inkedPixels(b), greaterThan(20));
      });
    });

    testWidgets('custom shader paints fall back to a plain fill (no crash)', (tester) async {
      await tester.runAsync(() async {
        final b = stroke(preset('pencil').create(), w: 12);
        b.paint.shader = const LinearGradient(colors: [Colors.red, Colors.blue])
            .createShader(const Rect.fromLTWH(0, 0, 320, 100));
        expect(await inkedPixels(b), greaterThan(150));
      });
    });
  });
}
