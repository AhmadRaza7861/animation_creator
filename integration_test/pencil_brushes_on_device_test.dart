import 'dart:math';
import 'dart:ui' as ui;

import 'package:dummy/package_code/paint_contents.dart';
import 'package:dummy/package_code/src/drawing_bar/brush_presets.dart';
import 'package:dummy/package_code/src/drawing_board.dart';
import 'package:dummy/package_code/src/drawing_controller.dart';
import 'package:dummy/package_code/src/paint_contents/paper_tooth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

/// Runs ON THE iPhone with real touch gestures through the real DrawingBoard
/// (Impeller GPU). Saves a screenshot per brush and measures GPU frame times
/// for old vs new pencils on the identical gesture.
///   flutter drive --profile -d <id> \
///     --driver=test_driver/screenshot_driver.dart \
///     --target=integration_test/pencil_brushes_on_device_test.dart
const List<String> _ids = <String>[
  'sketch', 'crayon', 'pencilH', 'pencilHB', 'pencil', 'pencil6B', 'grain', 'sand', 'scratches',
];

final List<FrameTiming> _timings = <FrameTiming>[];

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  binding.framePolicy = LiveTestWidgetsFlutterBindingFramePolicy.fullyLive;

  late DrawingController controller;

  // Same as the app: main() warms the paper texture up while idle.
  setUpAll(PaperTooth.warmUp);

  Future<void> pumpBoard(WidgetTester t) async {
    controller = DrawingController();
    await t.pumpWidget(MaterialApp(
      debugShowCheckedModeBanner: false,
      home: Scaffold(
        backgroundColor: const Color(0xFFFAF8F3),
        body: SafeArea(
          child: Align(
            alignment: Alignment.topLeft,
            child: DrawingBoard(
              controller: controller,
              boardPanEnabled: false,
              boardScaleEnabled: false,
              boardRotateEnabled: false,
              background: Container(
                key: const ValueKey<String>('paper'),
                width: 380,
                height: 640,
                color: const Color(0xFFFAF8F3),
              ),
            ),
          ),
        ),
      ),
    ));
    await t.pumpAndSettle();
  }

  /// Draws one stroke with a real finger gesture, one frame per move.
  Future<void> drag(WidgetTester t, List<Offset> pts) async {
    // The board centres the paper; touches outside the paper never draw.
    final Offset origin = t.getTopLeft(find.byKey(const ValueKey<String>('paper')));
    final TestGesture g = await t.startGesture(origin + pts.first);
    await t.pump();
    for (final Offset p in pts.skip(1)) {
      await g.moveTo(origin + p);
      await t.pump();
    }
    await g.up();
    await t.pump();
  }

  List<Offset> line(Offset a, Offset b, int n) =>
      List<Offset>.generate(n + 1, (int i) => Offset.lerp(a, b, i / n)!);

  Future<void> drawSheet(WidgetTester t, PaintContent Function() create) async {
    controller.setPaintContent(create());
    // Three wavy lines: thin, medium, wide.
    final List<double> sizes = <double>[3, 10, 24];
    for (int s = 0; s < 3; s++) {
      controller.setStyle(strokeWidth: sizes[s], color: const Color(0xFF222222));
      final double y = 50.0 + s * 60;
      await drag(t, <Offset>[
        for (int i = 0; i <= 60; i++) Offset(20 + i * 5.6, y + sin(i / 60 * 2 * pi) * 16),
      ]);
    }
    // Hatching (thin).
    controller.setStyle(strokeWidth: 3, color: const Color(0xFF222222));
    for (int k = 0; k < 14; k++) {
      await drag(t, line(Offset(25 + k * 9.0, 400), Offset(60 + k * 9.0, 240), 16));
    }
    // Cross-hatching over it.
    for (int k = 0; k < 10; k++) {
      await drag(t, line(Offset(20, 260 + k * 14.0), Offset(170, 300 + k * 14.0), 16));
    }
    // Shading scribble (wide).
    controller.setStyle(strokeWidth: 24, color: const Color(0xFF222222));
    final List<Offset> zig = <Offset>[];
    for (int k = 0; k <= 7; k++) {
      final Offset a = Offset(205 + k * 20.0, 250), b = Offset(215 + k * 20.0, 400);
      zig.addAll(line(k.isEven ? a : b, k.isEven ? b : a, 10));
    }
    await drag(t, zig);
    // A long continuous stroke (live-drawing cost on long strokes).
    controller.setStyle(strokeWidth: 8, color: const Color(0xFF222222));
    await drag(t, <Offset>[
      for (int i = 0; i <= 240; i++)
        Offset(190 + cos(i / 18) * (40 + i * 0.5), 530 + sin(i / 18) * (30 + i * 0.25)),
    ]);
    await t.pumpAndSettle();
  }

  String stats(List<FrameTiming> f) {
    if (f.isEmpty) return 'no frames';
    final List<double> r = f.map((x) => x.rasterDuration.inMicroseconds / 1000).toList()..sort();
    final List<double> b = f.map((x) => x.buildDuration.inMicroseconds / 1000).toList()..sort();
    double pct(List<double> v, double p) => v[min(v.length - 1, (v.length * p).floor())];
    final int janky = f.where((x) => x.totalSpan.inMicroseconds > 16667).length;
    return 'frames=${f.length} raster avg=${(r.reduce((a, c) => a + c) / r.length).toStringAsFixed(2)}ms '
        'p90=${pct(r, .9).toStringAsFixed(2)} max=${r.last.toStringAsFixed(2)} | '
        'build avg=${(b.reduce((a, c) => a + c) / b.length).toStringAsFixed(2)}ms '
        'max=${b.last.toStringAsFixed(2)} | over16ms=$janky';
  }

  Future<String> measured(WidgetTester t, String label, PaintContent Function() create) async {
    await pumpBoard(t);
    _timings.clear();
    void cb(List<FrameTiming> f) => _timings.addAll(f);
    SchedulerBinding.instance.addTimingsCallback(cb);
    await drawSheet(t, create);
    await Future<void>.delayed(const Duration(milliseconds: 600)); // flush timings
    await t.pump();
    SchedulerBinding.instance.removeTimingsCallback(cb);
    final String s = '$label: ${stats(_timings)}';
    // ignore: avoid_print
    print('[PERF] $s');
    return s;
  }

  testWidgets('every Pencils & Sketch brush drawn with real gestures + screenshots', (t) async {
    for (final String id in _ids) {
      final BrushPreset p = kDefaultBrushPresets.firstWhere((x) => x.id == id);
      await measured(t, 'NEW ${id.padRight(9)}', p.create);
      await binding.takeScreenshot('pencils_$id');
      expect(controller.getHistory.length, 3 + 14 + 10 + 1 + 1, reason: id);
      controller.dispose();
    }
  });

  testWidgets('no seam lines in the paper texture on the device GPU', (t) async {
    await t.runAsync(() async {
      for (final String id in <String>['pencilH', 'pencilHB', 'pencil', 'pencil6B', 'crayon']) {
        final PaintContent b = kDefaultBrushPresets.firstWhere((x) => x.id == id).create()
          ..paint = (Paint()
            ..color = Colors.black
            ..strokeWidth = 400);
        b.startDraw(const Offset(-50, 300));
        for (int x = -40; x <= 650; x += 10) {
          b.drawing(Offset(x.toDouble(), 300));
        }
        final ui.PictureRecorder rec = ui.PictureRecorder();
        b.draw(Canvas(rec), const Size(600, 600), false);
        final ui.Picture pic = rec.endRecording();
        final ui.Image img = await pic.toImage(600, 600);
        final List<int> bytes = (await img.toByteData())!.buffer.asUint8List();
        pic.dispose();
        img.dispose();
        // Any full column / row of near-empty pixels inside the fill = seam.
        final List<int> badCols = <int>[], badRows = <int>[];
        for (int x = 0; x < 600; x++) {
          int empty = 0;
          for (int y = 200; y < 400; y += 2) {
            if (bytes[(y * 600 + x) * 4 + 3] < 25) empty++;
          }
          if (empty > 80) badCols.add(x);
        }
        for (int y = 200; y < 400; y++) {
          int empty = 0;
          for (int x = 0; x < 600; x += 2) {
            if (bytes[(y * 600 + x) * 4 + 3] < 25) empty++;
          }
          if (empty > 250) badRows.add(y);
        }
        // ignore: avoid_print
        print('[SEAM] $id badColumns=$badCols badRows=$badRows');
        expect(badCols, isEmpty, reason: '$id vertical seams');
        expect(badRows, isEmpty, reason: '$id horizontal seams');
      }
    });
  });

  testWidgets('old vs new pencils: GPU frame time on the identical gesture', (t) async {
    final Map<String, PaintContent Function()> pairs = <String, PaintContent Function()>{
      'OLD pencil  ': () => PencilLine(density: 14, opacity: 0.85, spread: 1.05, speck: 0.10, core: 0.45),
      'NEW pencil  ': kDefaultBrushPresets.firstWhere((x) => x.id == 'pencil').create,
      'OLD 6B      ': () => PencilLine(density: 16, opacity: 0.95, spread: 1.15, speck: 0.11),
      'NEW 6B      ': kDefaultBrushPresets.firstWhere((x) => x.id == 'pencil6B').create,
      'OLD crayon  ': () => PencilLine(density: 14, opacity: 0.85, spread: 1.1, speck: 0.16),
      'NEW crayon  ': kDefaultBrushPresets.firstWhere((x) => x.id == 'crayon').create,
      'OLD sketch  ': () => SketchLine.data(points: const <Offset>[], paint: Paint(), style: 1),
      'NEW sketch  ': kDefaultBrushPresets.firstWhere((x) => x.id == 'sketch').create,
      'Smooth pen  ': () => SmoothLine(),
    };
    for (final MapEntry<String, PaintContent Function()> e in pairs.entries) {
      await measured(t, e.key, e.value);
      if (e.key.startsWith('OLD 6B') || e.key.startsWith('OLD sketch')) {
        await binding.takeScreenshot('old_${e.key.trim().split(' ').last}');
      }
      controller.dispose();
    }
  });
}
