import 'dart:io';
import 'dart:math' as math;

import 'package:dummy/core/localization/app_localizations.dart';
import 'package:dummy/core/utils/app_path_provider.dart';
import 'package:dummy/features/editor/presentation/controllers/editor_controller.dart';
import 'package:dummy/features/editor/presentation/controllers/editor_providers.dart';
import 'package:dummy/features/editor/presentation/screens/editor_screen.dart';
import 'package:dummy/features/projects/data/project_repository.dart';
import 'package:dummy/package_code/paint_contents.dart';
import 'package:dummy/package_code/src/drawing_board.dart';
import 'package:dummy/package_code/src/helper/board_view_math.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

/// Canvas rotation in the real editor on the phone (real engine + GPU).
/// Uses a temporary documents folder: the user's projects are never touched.
/// Prints `STEP:<name>` and holds for a moment so screenshots can be taken.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('two-finger canvas rotation: dead zone, snap, readout, reset',
      (WidgetTester t) async {
    final Directory docs =
        Directory.systemTemp.createTempSync('canvas_rotation_device');
    AppPathProvider.overrideDocumentsDirectory = docs;
    addTearDown(() {
      AppPathProvider.overrideDocumentsDirectory = null;
      if (docs.existsSync()) docs.deleteSync(recursive: true);
    });

    final EditorController editor =
        EditorController(repository: ProjectRepository());
    await t.pumpWidget(ProviderScope(
      overrides: [
        editorControllerProvider('zz_rotation').overrideWith((ref) => editor),
      ],
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        localizationsDelegates: const [
          AppLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        supportedLocales: AppLocalizations.supportedLocales,
        home: const EditorScreen(projectId: 'zz_rotation'),
      ),
    ));
    await settle(t);

    final Finder board = find.byType(DrawingBoard);
    expect(board, findsOneWidget);
    final TransformationController view =
        t.widget<DrawingBoard>(board).transformationController!;
    final Rect r = t.getRect(board);
    final Offset c = r.center;
    double angle() => BoardViewMath.angleOf(view.value) * 180 / math.pi;
    double scale() => BoardViewMath.scaleOf(view.value);

    // An "L" so the orientation is obvious on screen.
    editor.drawingController.setPaintContent(SimpleLine());
    await stroke(t, c + const Offset(-90, -150), c + const Offset(-90, 120));
    await stroke(t, c + const Offset(-90, 120), c + const Offset(90, 120));
    final int strokesBefore = editor.drawingController.getHistory.length;
    await step(t, 'start');

    // 1) Twist 50° and keep the fingers down: canvas turns 40° (10° dead zone).
    final List<TestGesture> g = await twist(t, c, 50, release: false);
    await t.pump(const Duration(milliseconds: 300));
    expect(angle(), closeTo(40, 1.0));
    expect(find.text('40°'), findsOneWidget);
    await step(t, 'twist40_fingers_down');
    for (final TestGesture x in g) {
      await x.up();
    }
    await settle(t);
    expect(angle(), closeTo(40, 1.0), reason: '40° is not near a right angle');
    await step(t, 'released40');

    // 2) Pinch-zoom with a 6° wobble: zooms, does not turn.
    final double a0 = angle();
    await twist(t, c, 6, spread: 1.6);
    await settle(t);
    expect(angle(), closeTo(a0, 0.01));
    expect(scale(), greaterThan(1.4));
    await step(t, 'zoomed_no_tilt');

    // 3) Draw while rotated + zoomed: the stroke lands under the finger.
    editor.drawingController.setPaintContent(SimpleLine());
    final Offset s0 = c + const Offset(-60, 60), s1 = c + const Offset(80, 60);
    await stroke(t, s0, s1);
    expect(editor.drawingController.getHistory.length, strokesBefore + 1);
    await step(t, 'drew_while_rotated');

    // 4) Twist to just short of 90°: snaps exactly to 90°.
    await twist(t, c, 58); // 40 + (58 - 10) = 88°
    await settle(t);
    expect(view.value.storage[0], 0.0);
    expect(view.value.storage[1], 1.0);
    await step(t, 'snapped90');

    // 5) Reset button animates back to the untouched view and hides.
    final Finder reset = find.byTooltip('Reset Zoom / Position');
    expect(reset, findsOneWidget);
    await t.tap(reset);
    await t.pump(const Duration(milliseconds: 120));
    final bool midway = !view.value.isIdentity();
    await settle(t);
    expect(midway, isTrue, reason: 'reset is animated, not a jump');
    expect(view.value.isIdentity(), isTrue);
    expect(find.byTooltip('Reset Zoom / Position'), findsNothing);
    await step(t, 'reset_done');

    // 6) Small twist (5° past the dead zone) snaps back to straight.
    await twist(t, c, 15);
    await settle(t);
    expect(view.value.isIdentity(), isTrue);
    await step(t, 'small_twist_snapped_back');
  });
}

Future<void> settle(WidgetTester t) async {
  for (int i = 0; i < 40; i++) {
    await t.pump(const Duration(milliseconds: 50));
  }
}

Future<void> step(WidgetTester t, String name) async {
  // ignore: avoid_print
  print('STEP:$name');
  for (int i = 0; i < 30; i++) {
    await t.pump(const Duration(milliseconds: 100)); // ~3 s hold
  }
}

Future<void> stroke(WidgetTester t, Offset a, Offset b) async {
  final TestGesture g = await t.startGesture(a, pointer: 50);
  for (int i = 1; i <= 20; i++) {
    await g.moveTo(Offset.lerp(a, b, i / 20)!);
    await t.pump(const Duration(milliseconds: 16));
  }
  await g.up();
  await settle(t);
}

int _pointer = 100;

Future<List<TestGesture>> twist(
  WidgetTester t,
  Offset c,
  double degrees, {
  double spread = 1.0,
  bool release = true,
}) async {
  const double radius = 110;
  const int steps = 30;
  Offset at(double a, double rad) =>
      c + Offset(math.cos(a), math.sin(a)) * rad;
  final TestGesture g1 = await t.createGesture(pointer: _pointer++);
  final TestGesture g2 = await t.createGesture(pointer: _pointer++);
  await g1.down(at(0, radius));
  await g2.down(at(math.pi, radius));
  await t.pump(const Duration(milliseconds: 16));
  for (int i = 1; i <= steps; i++) {
    final double a = degrees * math.pi / 180 * i / steps;
    final double rad = radius * (1 + (spread - 1) * i / steps);
    await g1.moveTo(at(a, rad));
    await g2.moveTo(at(a + math.pi, rad));
    await t.pump(const Duration(milliseconds: 16));
  }
  if (release) {
    await g1.up();
    await g2.up();
  }
  return <TestGesture>[g1, g2];
}
