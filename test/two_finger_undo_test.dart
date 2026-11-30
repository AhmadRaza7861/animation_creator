import 'package:dummy/package_code/paint_contents.dart';
import 'package:dummy/package_code/src/drawing_board.dart';
import 'package:dummy/package_code/src/drawing_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// User request: "if you could add a two-finger undo function".
void main() {
  late int taps;
  late DrawingController controller;

  Future<void> pumpBoard(WidgetTester t) async {
    taps = 0;
    controller = DrawingController();
    controller.setPaintContent(FreehandLine());
    await t.pumpWidget(MaterialApp(
      home: Scaffold(
        body: SizedBox(
          width: 400,
          height: 400,
          child: DrawingBoard(
            controller: controller,
            background: Container(width: 300, height: 300, color: Colors.white),
            onTwoFingerTap: () {
              taps++;
              controller.undo();
            },
          ),
        ),
      ),
    ));
  }

  Future<void> fingers(
    WidgetTester t,
    List<Offset> starts, {
    Offset move = Offset.zero,
    Duration hold = const Duration(milliseconds: 80),
  }) async {
    Duration clock = const Duration(seconds: 1);
    final List<TestGesture> gs = <TestGesture>[];
    for (int i = 0; i < starts.length; i++) {
      final TestGesture g = await t.createGesture(pointer: 10 + i);
      await g.down(starts[i], timeStamp: clock);
      clock += const Duration(milliseconds: 20);
      gs.add(g);
    }
    if (move != Offset.zero) {
      for (final TestGesture g in gs) {
        await g.moveBy(move, timeStamp: clock);
      }
    }
    clock += hold;
    for (final TestGesture g in gs) {
      await g.up(timeStamp: clock);
    }
    await t.pump();
    await t.pump(const Duration(seconds: 3)); // let canvas debounce timers finish
  }

  const Offset a = Offset(150, 200), b = Offset(250, 200);

  testWidgets('quick two-finger tap triggers undo', (WidgetTester t) async {
    await pumpBoard(t);
    // A stroke to undo.
    controller.startDraw(const Offset(120, 120));
    controller.drawing(const Offset(160, 120));
    controller.drawing(const Offset(200, 120));
    controller.endDraw();
    expect(controller.getHistory.length, 1);
    expect(controller.canUndo(), isTrue);

    await fingers(t, <Offset>[a, b]);
    expect(taps, 1);
    expect(controller.activeLayer.value!.currentIndex, 0, reason: 'stroke undone');
    expect(controller.getHistory.length, 1, reason: 'the tap itself drew nothing');
  });

  testWidgets('pinch / pan with two fingers is NOT an undo', (WidgetTester t) async {
    await pumpBoard(t);
    await fingers(t, <Offset>[a, b], move: const Offset(60, 0));
    expect(taps, 0);
  });

  testWidgets('a slow two-finger press is NOT an undo', (WidgetTester t) async {
    await pumpBoard(t);
    await fingers(t, <Offset>[a, b], hold: const Duration(milliseconds: 600));
    expect(taps, 0);
  });

  testWidgets('one-finger tap and three-finger tap are NOT an undo', (WidgetTester t) async {
    await pumpBoard(t);
    await fingers(t, <Offset>[a]);
    await fingers(t, <Offset>[a, b, const Offset(200, 260)]);
    expect(taps, 0);
  });
}
