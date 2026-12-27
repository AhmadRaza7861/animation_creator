import 'dart:math' as math;

import 'package:dummy/package_code/paint_contents.dart';
import 'package:dummy/package_code/src/drawing_board.dart';
import 'package:dummy/package_code/src/drawing_controller.dart';
import 'package:dummy/package_code/src/helper/board_view_math.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

double deg(double d) => d * math.pi / 180;

void main() {
  group('BoardViewMath', () {
    test('snapDelta snaps only near right angles', () {
      expect(BoardViewMath.snapDelta(deg(5)), closeTo(deg(-5), 1e-9));
      expect(BoardViewMath.snapDelta(deg(-6)), closeTo(deg(6), 1e-9));
      expect(BoardViewMath.snapDelta(deg(88)), closeTo(deg(2), 1e-9));
      expect(BoardViewMath.snapDelta(deg(-178)), closeTo(deg(-2), 1e-9));
      expect(BoardViewMath.snapDelta(deg(10)), 0.0);
      expect(BoardViewMath.snapDelta(deg(45)), 0.0);
    });

    test('displayDegrees is 0..359', () {
      Matrix4 rot(double d) => Matrix4.rotationZ(deg(d));
      expect(BoardViewMath.displayDegrees(rot(0)), 0);
      expect(BoardViewMath.displayDegrees(rot(30)), 30);
      expect(BoardViewMath.displayDegrees(rot(-30)), 330);
      expect(BoardViewMath.displayDegrees(rot(180)), 180);
    });

    test('rotateAround keeps the pivot fixed', () {
      const Offset pivot = Offset(120, 80);
      final Matrix4 m = BoardViewMath.rotateAround(
          Matrix4.identity(), deg(37), pivot);
      final Offset p = MatrixUtils.transformPoint(m, pivot);
      expect(p.dx, closeTo(pivot.dx, 1e-9));
      expect(p.dy, closeTo(pivot.dy, 1e-9));
      expect(BoardViewMath.angleOf(m), closeTo(deg(37), 1e-9));
    });

    test('lerp never skews and hits both ends', () {
      final Matrix4 a = Matrix4.identity()
        ..translateByDouble(50, -20, 0, 1)
        ..rotateZ(deg(170))
        ..scaleByDouble(2.5, 2.5, 1, 1);
      final Matrix4 b = Matrix4.identity();
      for (final double t in <double>[0, 0.25, 0.5, 0.75, 1]) {
        final Matrix4 m = BoardViewMath.lerp(a, b, t);
        // A similarity transform: both axes same length and perpendicular.
        final double ax = m.storage[0] * m.storage[0] + m.storage[1] * m.storage[1];
        final double ay = m.storage[4] * m.storage[4] + m.storage[5] * m.storage[5];
        final double dot = m.storage[0] * m.storage[4] + m.storage[1] * m.storage[5];
        expect(ax, closeTo(ay, 1e-9));
        expect(dot, closeTo(0, 1e-9));
      }
      expect(BoardViewMath.scaleOf(BoardViewMath.lerp(a, b, 0)), closeTo(2.5, 1e-9));
      expect(BoardViewMath.angleOf(BoardViewMath.lerp(a, b, 1)), closeTo(0, 1e-9));
      expect(BoardViewMath.scaleOf(BoardViewMath.lerp(a, b, 1)), closeTo(1, 1e-9));
    });
  });

  group('DrawingBoard two-finger rotation', () {
    late TransformationController view;

    Future<void> pumpBoard(WidgetTester t) async {
      view = TransformationController();
      final DrawingController controller = DrawingController();
      controller.setPaintContent(FreehandLine());
      await t.pumpWidget(MaterialApp(
        home: Scaffold(
          body: Align(
            alignment: Alignment.topLeft,
            child: SizedBox(
              width: 400,
              height: 400,
              child: DrawingBoard(
                controller: controller,
                transformationController: view,
                background:
                    Container(width: 300, height: 300, color: Colors.white),
              ),
            ),
          ),
        ),
      ));
    }

    /// Two fingers around the board centre: turn by [degrees] and change the
    /// finger distance by [spread] (1 = no zoom). Fingers stay down when
    /// [release] is false.
    Future<List<TestGesture>> twist(
      WidgetTester t,
      double degrees, {
      double spread = 1.0,
      bool release = true,
      int steps = 30,
    }) async {
      const Offset c = Offset(200, 200);
      const double r = 80;
      Offset at(double a, double radius) =>
          c + Offset(math.cos(a), math.sin(a)) * radius;
      final TestGesture g1 = await t.createGesture(pointer: 1);
      final TestGesture g2 = await t.createGesture(pointer: 2);
      await g1.down(at(0, r));
      await g2.down(at(math.pi, r));
      await t.pump();
      for (int i = 1; i <= steps; i++) {
        final double a = deg(degrees) * i / steps;
        final double radius = r * (1 + (spread - 1) * i / steps);
        await g1.moveTo(at(a, radius));
        await g2.moveTo(at(a + math.pi, radius));
        await t.pump(const Duration(milliseconds: 8));
      }
      if (release) {
        await g1.up();
        await g2.up();
        await t.pump();
        await t.pump(const Duration(milliseconds: 400)); // snap animation
      }
      return <TestGesture>[g1, g2];
    }

    double angleDeg() => BoardViewMath.angleOf(view.value) * 180 / math.pi;

    testWidgets('pinch-zoom with a small wobble does not tilt the canvas',
        (t) async {
      await pumpBoard(t);
      await twist(t, 6, spread: 1.8);
      expect(angleDeg(), closeTo(0, 1e-9));
      expect(BoardViewMath.scaleOf(view.value), greaterThan(1.5));
      await t.pump(const Duration(seconds: 3));
    });

    testWidgets('a real twist rotates, past the dead zone', (t) async {
      await pumpBoard(t);
      await twist(t, 40);
      // 10° dead zone, then the canvas follows the fingers.
      expect(angleDeg(), closeTo(30, 0.5));
      await t.pump(const Duration(seconds: 3));
    });

    testWidgets('released near straight snaps exactly straight', (t) async {
      await pumpBoard(t);
      await twist(t, 15); // 5° after the dead zone
      expect(view.value.isIdentity(), isTrue,
          reason: 'snapped back to the untouched view');
      await t.pump(const Duration(seconds: 3));
    });

    testWidgets('released near 90° snaps exactly to 90°', (t) async {
      await pumpBoard(t);
      await twist(t, 96); // 86° after the dead zone
      expect(view.value.storage[0], 0.0);
      expect(view.value.storage[1], 1.0);
      expect(view.value.storage[4], -1.0);
      expect(view.value.storage[5], 0.0);
      await t.pump(const Duration(seconds: 3));
    });

    testWidgets('angle readout shows while rotating, hides after', (t) async {
      await pumpBoard(t);
      final List<TestGesture> g = await twist(t, 50, release: false);
      await t.pump(const Duration(milliseconds: 250));
      expect(find.text('40°'), findsOneWidget);
      final AnimatedOpacity shown = t.widget(find.ancestor(
          of: find.text('40°'), matching: find.byType(AnimatedOpacity)));
      expect(shown.opacity, 1.0);
      await g[0].up();
      await g[1].up();
      await t.pump();
      await t.pump(const Duration(seconds: 1));
      final AnimatedOpacity hidden = t.widget(find.ancestor(
          of: find.text('40°'), matching: find.byType(AnimatedOpacity)));
      expect(hidden.opacity, 0.0);
      await t.pump(const Duration(seconds: 3));
    });
  });
}
