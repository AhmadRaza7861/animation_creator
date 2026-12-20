import 'dart:io';
import 'dart:math' as math;

import 'package:dummy/core/services/stabilizer_prefs.dart';
import 'package:dummy/core/utils/app_path_provider.dart';
import 'package:dummy/features/editor/presentation/widgets/stabilizer_control.dart';
import 'package:dummy/package_code/paint_contents.dart';
import 'package:dummy/package_code/src/drawing_controller.dart';
import 'package:dummy/package_code/src/helper/stroke_stabilizer.dart';
import 'package:dummy/package_code/src/paint_contents/highlighter_line.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Shaky horizontal "finger" path: y jitters ±6px around 100.
List<Offset> shakyPath({int n = 120, double step = 3}) {
  final math.Random rnd = math.Random(42);
  return List<Offset>.generate(
    n,
    (int i) => Offset(20 + i * step, 100 + (rnd.nextDouble() - 0.5) * 12),
  );
}

/// Mean absolute change in direction between consecutive segments — higher
/// means more wobble.
double wobble(List<Offset> pts) {
  double sum = 0;
  int count = 0;
  for (int i = 2; i < pts.length; i++) {
    final Offset a = pts[i - 1] - pts[i - 2];
    final Offset b = pts[i] - pts[i - 1];
    if (a.distance < 1e-6 || b.distance < 1e-6) continue;
    double d = (b.direction - a.direction).abs();
    if (d > math.pi) d = 2 * math.pi - d;
    sum += d;
    count++;
  }
  return count == 0 ? 0 : sum / count;
}

List<Offset> drawWith(
  DrawingController c,
  List<Offset> path, {
  int stepMicros = 8000,
}) {
  c.startDraw(path.first, 1.0, Duration.zero);
  for (int i = 1; i < path.length; i++) {
    c.drawing(path[i], 1.0, Duration(microseconds: i * stepMicros));
  }
  c.endDraw();
  final PaintContent last = c.getHistory.last;
  return List<Offset>.of((last as FreehandLine).points!);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  tearDown(() => DrawingController.stabilizerStrength = 0.0);

  group('StrokeStabilizer filter', () {
    test('strength 0 has no time constant (pass-through)', () {
      expect(StrokeStabilizer.timeConstantFor(0), 0);
      final StrokeStabilizer s = StrokeStabilizer()
        ..begin(Offset.zero, 0, 0);
      expect(s.filter(const Offset(50, 50), 8000), const Offset(50, 50));
    });

    test('time constant grows with strength', () {
      final double a = StrokeStabilizer.timeConstantFor(0.2);
      final double b = StrokeStabilizer.timeConstantFor(0.5);
      final double c = StrokeStabilizer.timeConstantFor(1.0);
      expect(a < b && b < c, isTrue);
      expect(c, StrokeStabilizer.maxTimeConstantMs);
    });

    test('point moves toward the finger but lags behind it', () {
      final StrokeStabilizer s = StrokeStabilizer()
        ..begin(Offset.zero, 0.6, 0);
      final Offset p = s.filter(const Offset(100, 0), 8000);
      expect(p.dx, greaterThan(0));
      expect(p.dx, lessThan(100));
    });

    test('same smoothing on 60 Hz and 120 Hz screens', () {
      Offset run(int hz) {
        final StrokeStabilizer s = StrokeStabilizer()
          ..begin(Offset.zero, 0.5, 0);
        final int stepUs = 1000000 ~/ hz;
        Offset p = Offset.zero;
        // Finger held at x=100 for 100 ms.
        for (int t = stepUs; t <= 100000; t += stepUs) {
          p = s.filter(const Offset(100, 0), t);
        }
        return p;
      }

      expect((run(60).dx - run(120).dx).abs(), lessThan(2.0));
    });

    test('catch-up always ends exactly on the lift point', () {
      final StrokeStabilizer s = StrokeStabilizer()
        ..begin(Offset.zero, 1.0, 0);
      s.filter(const Offset(80, 40), 8000);
      final List<Offset> tail = s.catchUp(const Offset(80, 40));
      expect(tail, isNotEmpty);
      expect(tail.last, const Offset(80, 40));
      expect(tail.length, lessThanOrEqualTo(StrokeStabilizer.maxCatchUpSteps + 1));
    });

    test('pressure follows the same smoothing', () {
      final StrokeStabilizer s = StrokeStabilizer()
        ..begin(Offset.zero, 0.8, 0, 0.0);
      s.filter(const Offset(10, 0), 8000);
      final double p = s.filterPressure(1.0);
      expect(p, greaterThan(0.0));
      expect(p, lessThan(1.0));
    });
  });

  group('DrawingController with stabilizer', () {
    test('OFF (default): stroke points are exactly the finger points', () {
      expect(DrawingController.stabilizerStrength, 0.0);
      final DrawingController c = DrawingController();
      c.setPaintContent(FreehandLine());
      final List<Offset> path = shakyPath();
      final List<Offset> pts = drawWith(c, path);
      // FreehandLine may drop points closer than 2px, but every kept point
      // must be an original finger point (no smoothing applied).
      for (final Offset p in pts) {
        expect(path.contains(p), isTrue);
      }
      expect(c.isStabilizingStroke, isFalse);
    });

    test('ON: removes wobble and still ends at the lift point', () {
      final List<Offset> path = shakyPath();

      final DrawingController off = DrawingController();
      off.setPaintContent(FreehandLine());
      final List<Offset> raw = drawWith(off, path);

      DrawingController.stabilizerStrength = 0.6;
      final DrawingController on = DrawingController();
      on.setPaintContent(FreehandLine());
      final List<Offset> smooth = drawWith(on, path);

      expect(wobble(smooth), lessThan(wobble(raw) * 0.6));
      expect(smooth.first, path.first);
      expect((smooth.last - path.last).distance, lessThan(0.01));
      expect(on.isStabilizingStroke, isFalse, reason: 'reset after stroke');
    });

    test('a tap still draws a dot with the stabilizer on', () {
      DrawingController.stabilizerStrength = 0.85;
      final DrawingController c = DrawingController();
      c.setPaintContent(FreehandLine());
      const Offset p = Offset(50, 50);
      c.startDraw(p, 1.0, Duration.zero);
      c.drawing(p, 1.0, const Duration(milliseconds: 8));
      c.endDraw();
      expect(c.getHistory, isNotEmpty);
      expect((c.getHistory.last as FreehandLine).points!.first, p);
    });

    test('non-freehand tools are never stabilized', () {
      DrawingController.stabilizerStrength = 1.0;
      expect(DrawingController.isStabilizableContent(Rectangle()), isFalse);
      expect(DrawingController.isStabilizableContent(StraightLine()), isFalse);
      expect(DrawingController.isStabilizableContent(Circle()), isFalse);
      expect(DrawingController.isStabilizableContent(FreehandLine()), isTrue);
      expect(DrawingController.isStabilizableContent(SimpleLine()), isTrue);
      expect(DrawingController.isStabilizableContent(Eraser()), isTrue);
      // Brush presets / tip brushes share the abstract brush base class.
      expect(DrawingController.isStabilizableContent(InkLine()), isTrue);
      expect(DrawingController.isStabilizableContent(PencilLine()), isTrue);
      expect(DrawingController.isStabilizableContent(HighlighterLine()), isTrue);

      final DrawingController c = DrawingController();
      c.setPaintContent(Rectangle());
      c.startDraw(const Offset(10, 10), 1.0, Duration.zero);
      expect(c.isStabilizingStroke, isFalse);
      c.cancelDraw();
    });

    test('cancel mid-stroke resets the stabilizer', () {
      DrawingController.stabilizerStrength = 0.5;
      final DrawingController c = DrawingController();
      c.setPaintContent(FreehandLine());
      c.startDraw(const Offset(10, 10), 1.0, Duration.zero);
      expect(c.isStabilizingStroke, isTrue);
      c.drawing(const Offset(40, 10), 1.0, const Duration(milliseconds: 8));
      c.cancelDraw();
      expect(c.isStabilizingStroke, isFalse);
    });

    test('old calls without timestamp still work', () {
      DrawingController.stabilizerStrength = 0.5;
      final DrawingController c = DrawingController();
      c.setPaintContent(FreehandLine());
      c.startDraw(const Offset(10, 10));
      c.drawing(const Offset(30, 12));
      c.drawing(const Offset(60, 9));
      c.endDraw();
      expect((c.getHistory.last as FreehandLine).points!.last,
          const Offset(60, 9));
    });
  });

  group('StabilizerPrefs', () {
    late Directory dir;
    setUp(() {
      dir = Directory.systemTemp.createTempSync('stab_prefs');
      AppPathProvider.overrideDocumentsDirectory = dir;
    });
    tearDown(() {
      AppPathProvider.overrideDocumentsDirectory = null;
      if (dir.existsSync()) dir.deleteSync(recursive: true);
    });

    test('saves and restores strength', () async {
      StabilizerPrefs.set(0.55);
      expect(DrawingController.stabilizerStrength, 0.55);
      await Future<void>.delayed(const Duration(milliseconds: 600));
      DrawingController.stabilizerStrength = 0.0;
      await StabilizerPrefs.load();
      expect(DrawingController.stabilizerStrength, closeTo(0.55, 1e-9));
    });

    test('flush saves immediately without waiting for the debounce', () async {
      StabilizerPrefs.set(0.3);
      StabilizerPrefs.flush();
      await Future<void>.delayed(const Duration(milliseconds: 50));
      DrawingController.stabilizerStrength = 0.0;
      await StabilizerPrefs.load();
      expect(DrawingController.stabilizerStrength, closeTo(0.3, 1e-9));
    });

    test('missing or corrupt file keeps the default', () async {
      await StabilizerPrefs.load();
      expect(DrawingController.stabilizerStrength, 0.0);
      File('${dir.path}/clipax_brush_prefs.json').writeAsStringSync('{bad');
      await StabilizerPrefs.load();
      expect(DrawingController.stabilizerStrength, 0.0);
    });
  });

  group('StabilizerControl UI', () {
    Future<void> pump(WidgetTester tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: Center(child: SizedBox(width: 236, child: StabilizerControl())),
          ),
        ),
      );
    }

    testWidgets('shows Off by default and presets change strength',
        (WidgetTester tester) async {
      final Directory dir = Directory.systemTemp.createTempSync('stab_ui');
      AppPathProvider.overrideDocumentsDirectory = dir;
      addTearDown(() {
        AppPathProvider.overrideDocumentsDirectory = null;
        dir.deleteSync(recursive: true);
      });

      await pump(tester);
      expect(find.byType(Slider), findsOneWidget);
      expect(find.byType(CustomPaint), findsWidgets);
      expect(tester.takeException(), isNull, reason: 'no overflow');

      // Tap the last preset ("Strong").
      final Finder chips = find.byType(AnimatedContainer);
      await tester.tap(chips.last);
      await tester.pump();
      expect(DrawingController.stabilizerStrength,
          StabilizerControl.presets.last);
      expect(find.text('85%'), findsOneWidget);

      // Drag slider to the far left snaps to Off.
      await tester.drag(find.byType(Slider), const Offset(-400, 0));
      await tester.pump();
      expect(DrawingController.stabilizerStrength, 0.0);
      await tester.pump(const Duration(milliseconds: 500));
    });

    testWidgets('preview painter repaints only when strength changes',
        (WidgetTester tester) async {
      final StabilizerPreviewPainter a =
          StabilizerPreviewPainter(strength: 0.3, color: Colors.blue);
      expect(
        a.shouldRepaint(
          StabilizerPreviewPainter(strength: 0.3, color: Colors.blue),
        ),
        isFalse,
      );
      expect(
        a.shouldRepaint(
          StabilizerPreviewPainter(strength: 0.6, color: Colors.blue),
        ),
        isTrue,
      );
    });
  });
}
