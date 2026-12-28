import 'dart:math' as math;

import 'package:dummy/core/services/stylus_prefs.dart';
import 'package:dummy/package_code/paint_contents.dart';
import 'package:dummy/package_code/src/drawing_board.dart';
import 'package:dummy/package_code/src/drawing_controller.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late TransformationController view;
  late DrawingController controller;

  setUp(StylusPrefs.resetForTest);
  tearDown(StylusPrefs.resetForTest);

  Future<void> pumpBoard(WidgetTester t) async {
    view = TransformationController();
    controller = DrawingController();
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
              enablePalmRejection: true,
              background: Container(width: 300, height: 300, color: Colors.white),
            ),
          ),
        ),
      ),
    ));
    await t.pump(const Duration(milliseconds: 500)); // board measures its size
  }

  Future<TestGesture> stroke(
    WidgetTester t, {
    required int pointer,
    PointerDeviceKind kind = PointerDeviceKind.touch,
    int buttons = kPrimaryButton,
    Offset from = const Offset(120, 120),
    Offset delta = const Offset(80, 60),
    bool release = true,
  }) async {
    final TestGesture g = await t.createGesture(pointer: pointer, kind: kind, buttons: buttons);
    await g.down(from);
    await t.pump();
    for (int i = 1; i <= 10; i++) {
      await g.moveTo(from + delta * (i / 10));
      await t.pump(const Duration(milliseconds: 8));
    }
    if (release) {
      await g.up();
      await t.pump();
      await t.pump(const Duration(seconds: 1));
    }
    return g;
  }

  int strokes() => controller.getHistory.where((c) => c is! EmptyContent).length;
  Offset panOf() => Offset(view.value.storage[12], view.value.storage[13]);

  testWidgets('defaults: finger draws as before', (t) async {
    await pumpBoard(t);
    final int before = strokes();
    await stroke(t, pointer: 1);
    expect(strokes(), before + 1);
    expect(panOf(), Offset.zero);
  });

  testWidgets('stylus-only: finger does not draw, it pans the canvas', (t) async {
    StylusPrefs.stylusOnly.value = true;
    await pumpBoard(t);
    final int before = strokes();
    await stroke(t, pointer: 1, delta: const Offset(50, 30));
    expect(strokes(), before, reason: 'finger must not draw');
    expect(panOf().dx, closeTo(50, 0.01));
    expect(panOf().dy, closeTo(30, 0.01));
  });

  testWidgets('stylus-only: touches reported as unknown kind do not draw', (t) async {
    StylusPrefs.stylusOnly.value = true;
    await pumpBoard(t);
    final int before = strokes();
    await stroke(t, pointer: 2, kind: PointerDeviceKind.unknown, delta: const Offset(40, 20));
    expect(strokes(), before);
    expect(panOf().dx, closeTo(40, 0.01));
  });

  testWidgets('stylus-only: stylus draws, a resting palm does not cancel it', (t) async {
    StylusPrefs.stylusOnly.value = true;
    await pumpBoard(t);
    final int before = strokes();
    final TestGesture pen = await t.createGesture(pointer: 5, kind: PointerDeviceKind.stylus);
    await pen.down(const Offset(100, 100));
    await t.pump();
    await pen.moveTo(const Offset(130, 120));
    await t.pump();
    // Palm lands and moves while the pen is drawing.
    final TestGesture palm = await t.createGesture(pointer: 6);
    await palm.down(const Offset(300, 300));
    await t.pump();
    await palm.moveTo(const Offset(320, 330));
    await pen.moveTo(const Offset(180, 160));
    await t.pump();
    await palm.up();
    await pen.moveTo(const Offset(200, 190));
    await pen.up();
    await t.pump();
    await t.pump(const Duration(seconds: 1));
    expect(strokes(), before + 1);
    expect(controller.getHistory.last, isNot(isA<Eraser>()));
    expect(panOf(), Offset.zero, reason: 'palm must not pan or zoom');
  });

  testWidgets('stylus eraser end erases without changing the selected tool', (t) async {
    await pumpBoard(t);
    await stroke(t, pointer: 1); // something to erase
    final int before = strokes();
    await stroke(t, pointer: 7, kind: PointerDeviceKind.invertedStylus);
    expect(strokes(), before + 1);
    expect(controller.getHistory.last, isA<Eraser>());
    expect(controller.currentContent, isA<FreehandLine>(), reason: 'tool unchanged');

    await stroke(t, pointer: 8, kind: PointerDeviceKind.stylus);
    expect(controller.getHistory.last, isNot(isA<Eraser>()));
  });

  testWidgets('stylus side button erases; switch off draws normally', (t) async {
    await pumpBoard(t);
    await stroke(t, pointer: 1);
    await stroke(t,
        pointer: 9, kind: PointerDeviceKind.stylus, buttons: kPrimaryButton | kSecondaryStylusButton);
    expect(controller.getHistory.last, isA<Eraser>());

    StylusPrefs.stylusEraser.value = false;
    await stroke(t, pointer: 10, kind: PointerDeviceKind.invertedStylus);
    expect(controller.getHistory.last, isNot(isA<Eraser>()));
  });

  testWidgets('two fingers still zoom in stylus-only mode', (t) async {
    StylusPrefs.stylusOnly.value = true;
    await pumpBoard(t);
    final TestGesture a = await t.createGesture(pointer: 1);
    final TestGesture b = await t.createGesture(pointer: 2);
    await a.down(const Offset(150, 200));
    await b.down(const Offset(250, 200));
    await t.pump();
    for (int i = 1; i <= 10; i++) {
      await a.moveTo(Offset(150 - 5.0 * i, 200));
      await b.moveTo(Offset(250 + 5.0 * i, 200));
      await t.pump(const Duration(milliseconds: 8));
    }
    await a.up();
    await b.up();
    await t.pump(const Duration(milliseconds: 400));
    final double scale = view.value.getMaxScaleOnAxis();
    expect(scale, greaterThan(1.5));
  });

  /// Turns two fingers ~40 degrees around (200, 200) and spreads them a bit.
  Future<void> twoFingerTwist(WidgetTester t) async {
    final TestGesture a = await t.createGesture(pointer: 1);
    final TestGesture b = await t.createGesture(pointer: 2);
    const Offset c = Offset(200, 200);
    await a.down(c + const Offset(-60, 0));
    await b.down(c + const Offset(60, 0));
    await t.pump();
    for (int i = 1; i <= 10; i++) {
      final double ang = 0.07 * i; // 0.7 rad total
      final double r = 60 + 3.0 * i;
      final Offset d = Offset(r * math.cos(ang), r * math.sin(ang));
      await a.moveTo(c - d);
      await b.moveTo(c + d);
      await t.pump(const Duration(milliseconds: 8));
    }
    await a.up();
    await b.up();
    await t.pump(const Duration(milliseconds: 600));
  }

  double angleOf() => math.atan2(view.value.storage[1], view.value.storage[0]);

  testWidgets('canvas rotation on (default): two fingers rotate the canvas', (t) async {
    await pumpBoard(t);
    await twoFingerTwist(t);
    expect(angleOf().abs(), greaterThan(0.3));
  });

  testWidgets('canvas rotation off: no rotation, zoom still works', (t) async {
    StylusPrefs.canvasRotation.value = false;
    await pumpBoard(t);
    await twoFingerTwist(t);
    expect(angleOf().abs(), lessThan(1e-6));
    expect(view.value.getMaxScaleOnAxis(), greaterThan(1.2));
  });
}
