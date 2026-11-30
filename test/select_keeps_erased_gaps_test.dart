import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:dummy/core/utils/app_path_provider.dart';
import 'package:dummy/features/editor/presentation/controllers/editor_controller.dart';
import 'package:dummy/features/editor/presentation/widgets/sticker_widgets/shape_sticker_widget.dart';
import 'package:dummy/features/projects/data/project_repository.dart';
import 'package:dummy/package_code/paint_contents.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// User review: "when I use the lasso tool it reverts to drawings I've already
/// erased; the same thing happens with the select tool."
///
/// Root cause: Eraser.getPath() was empty, so Select treated every eraser as
/// sitting at (0,0) and lifted strokes WITHOUT the erasers that cut them.
void main() {
  late Directory docs;
  setUp(() {
    docs = Directory.systemTemp.createTempSync('select_erase');
    AppPathProvider.overrideDocumentsDirectory = docs;
  });
  tearDown(() {
    AppPathProvider.overrideDocumentsDirectory = null;
    if (docs.existsSync()) docs.deleteSync(recursive: true);
  });

  void stroke(EditorController c, PaintContent tool, List<Offset> pts, {double w = 10}) {
    final d = c.drawingController;
    d.setPaintContent(tool);
    d.setStyle(strokeWidth: w, color: Colors.black);
    d.startDraw(pts.first);
    for (final Offset p in pts.skip(1)) {
      d.drawing(p);
    }
    d.endDraw();
  }

  List<Offset> line(Offset a, Offset b, [int n = 20]) =>
      <Offset>[for (int i = 0; i <= n; i++) Offset.lerp(a, b, i / n)!];

  Future<ByteData> render(EditorController c, Size size) async {
    final ui.PictureRecorder rec = ui.PictureRecorder();
    final Canvas canvas = Canvas(rec, Offset.zero & size);
    canvas.drawRect(Offset.zero & size, Paint()..color = Colors.white);
    canvas.saveLayer(Offset.zero & size, Paint());
    c.drawingController.activeLayer.value!.drawHistory(canvas, size, false);
    canvas.restore();
    final ui.Image img = await rec.endRecording().toImage(size.width.toInt(), size.height.toInt());
    return (await img.toByteData(format: ui.ImageByteFormat.rawRgba))!;
  }

  bool inked(ByteData d, Size size, Offset p) {
    final int i = (p.dy.toInt() * size.width.toInt() + p.dx.toInt()) * 4;
    return d.getUint8(i) < 128;
  }

  testWidgets('selecting, moving and stamping a stroke keeps its erased gap', (WidgetTester t) async {
    late BuildContext ctx;
    await t.pumpWidget(MaterialApp(home: Scaffold(body: Builder(builder: (BuildContext c) {
      ctx = c;
      return const SizedBox();
    }))));

    await t.runAsync(() async {
      final ProjectRepository repo = ProjectRepository();
      final String id = await repo.saveProject(
        title: 'T',
        state: <String, dynamic>{'fps': 12, 'canvases': <dynamic>[]},
      );
      final EditorController c = EditorController(projectId: id, repository: repo);
      await c.loadProjectData();
      const Size size = Size(400, 300);
      c.drawingController.drawConfig.value =
          c.drawingController.drawConfig.value.copyWith(size: size);

      // A: stroke to be selected, with a gap erased at x=200.
      stroke(c, FreehandLine(), line(const Offset(50, 100), const Offset(350, 100)));
      stroke(c, Eraser(), line(const Offset(200, 70), const Offset(200, 130)), w: 20);
      // B: a short stroke lower down; A is moved onto it (B only spans x 150-250).
      stroke(c, FreehandLine(), line(const Offset(150, 200), const Offset(250, 200)));

      ByteData px = await render(c, size);
      expect(inked(px, size, const Offset(200, 100)), isFalse, reason: 'gap erased');

      // Select A and move it down onto B, then stamp.
      expect(c.selectElementAt(const Offset(100, 100), ctx), isTrue);
      final ActiveShapeSticker s = c.activeSticker! as ActiveShapeSticker;
      s.offset = s.offset + const Offset(0, 100);
      c.stampActiveSticker();

      px = await render(c, size);
      expect(inked(px, size, const Offset(100, 200)), isTrue, reason: 'A moved down');
      expect(inked(px, size, const Offset(200, 100)), isFalse, reason: 'old place now empty');
      // The gap travels with A, and must NOT punch a hole in B underneath:
      // B is still solid at x=200 (B covers it), and A's gap edges are intact.
      expect(inked(px, size, const Offset(200, 200)), isTrue,
          reason: "A's eraser must not cut B underneath");
      expect(inked(px, size, const Offset(300, 200)), isTrue, reason: 'A drawn at new place');
      c.dispose();
    });
  });

  testWidgets('selecting a stroke does not bring its erased part back', (WidgetTester t) async {
    late BuildContext ctx;
    await t.pumpWidget(MaterialApp(home: Scaffold(body: Builder(builder: (BuildContext c) {
      ctx = c;
      return const SizedBox();
    }))));

    await t.runAsync(() async {
      final ProjectRepository repo = ProjectRepository();
      final String id = await repo.saveProject(
        title: 'T',
        state: <String, dynamic>{'fps': 12, 'canvases': <dynamic>[]},
      );
      final EditorController c = EditorController(projectId: id, repository: repo);
      await c.loadProjectData();
      const Size size = Size(400, 300);
      c.drawingController.drawConfig.value =
          c.drawingController.drawConfig.value.copyWith(size: size);

      stroke(c, FreehandLine(), line(const Offset(50, 100), const Offset(350, 100)));
      stroke(c, Eraser(), line(const Offset(200, 70), const Offset(200, 130)), w: 20);
      expect(c.selectElementAt(const Offset(100, 100), ctx), isTrue);
      c.stampActiveSticker(); // select + deselect without moving

      final ByteData px = await render(c, size);
      expect(inked(px, size, const Offset(200, 100)), isFalse, reason: 'erased gap stays erased');
      expect(inked(px, size, const Offset(100, 100)), isTrue);
      c.dispose();
    });
  });

  testWidgets('an eraser inside a moved group never cuts drawings underneath', (WidgetTester t) async {
    await t.runAsync(() async {
      const Size size = Size(200, 100);
      final ui.PictureRecorder rec = ui.PictureRecorder();
      final Canvas canvas = Canvas(rec, Offset.zero & size);
      canvas.drawRect(Offset.zero & size, Paint()..color = Colors.white);
      canvas.saveLayer(Offset.zero & size, Paint()); // the layer
      // Drawing underneath.
      canvas.drawLine(const Offset(0, 50), const Offset(200, 50),
          Paint()..color = Colors.black..strokeWidth = 10);
      // A moved selection: a short stroke plus the eraser that had cut it.
      final Eraser eraser = Eraser()..paint = (Paint()..strokeWidth = 20);
      eraser.startDraw(const Offset(100, 0));
      eraser.drawing(const Offset(100, 100));
      GroupContent(children: <PaintContent>[eraser]).draw(canvas, size, false);
      canvas.restore();
      final ui.Image img = await rec.endRecording().toImage(200, 100);
      final ByteData d = (await img.toByteData(format: ui.ImageByteFormat.rawRgba))!;
      final int i = (50 * 200 + 100) * 4;
      expect(d.getUint8(i) < 128, isTrue, reason: 'underlying line must stay intact');
    });
  });

  group('Lasso', () {
    Future<(EditorController, BuildContext)> setup(WidgetTester t) async {
      late BuildContext ctx;
      await t.pumpWidget(MaterialApp(home: Scaffold(body: Builder(builder: (BuildContext c) {
        ctx = c;
        return const SizedBox();
      }))));
      final ProjectRepository repo = ProjectRepository();
      final String id = await repo.saveProject(
        title: 'T',
        state: <String, dynamic>{'fps': 12, 'canvases': <dynamic>[]},
      );
      final EditorController c = EditorController(projectId: id, repository: repo);
      await c.loadProjectData();
      c.drawingController.drawConfig.value =
          c.drawingController.drawConfig.value.copyWith(size: const Size(400, 300));
      return (c, ctx);
    }

    void lassoRect(EditorController c, Rect r) {
      stroke(c, Lasso(), <Offset>[
        r.topLeft, r.topRight, r.bottomRight, r.bottomLeft, r.topLeft,
      ]);
    }

    testWidgets('a stroke deleted with Select does not reappear inside a lasso', (WidgetTester t) async {
      await t.runAsync(() async {
        final (EditorController c, BuildContext ctx) = await setup(t);
        const Size size = Size(400, 300);
        stroke(c, FreehandLine(), line(const Offset(50, 100), const Offset(350, 100)));
        expect(c.selectElementAt(const Offset(100, 100), ctx), isTrue);
        c.deleteActiveSticker();
        expect(inked(await render(c, size), size, const Offset(100, 100)), isFalse);

        lassoRect(c, const Rect.fromLTWH(20, 60, 360, 80));
        if (c.activeSticker != null) {
          (c.activeSticker! as ActiveShapeSticker).offset += const Offset(0, 120);
          c.stampActiveSticker();
        }
        final ByteData px = await render(c, size);
        expect(inked(px, size, const Offset(100, 220)), isFalse,
            reason: 'deleted stroke must not come back via lasso');
        expect(inked(px, size, const Offset(100, 100)), isFalse);
        c.dispose();
      });
    });

    testWidgets('lassoing a stroke keeps its erased gap', (WidgetTester t) async {
      await t.runAsync(() async {
        final (EditorController c, BuildContext ctx) = await setup(t);
        const Size size = Size(400, 300);
        stroke(c, FreehandLine(), line(const Offset(50, 100), const Offset(350, 100)));
        stroke(c, Eraser(), line(const Offset(200, 70), const Offset(200, 130)), w: 20);
        lassoRect(c, const Rect.fromLTWH(20, 60, 360, 80));
        expect(c.activeSticker, isNotNull);
        (c.activeSticker! as ActiveShapeSticker).offset += const Offset(0, 120);
        c.stampActiveSticker();
        final ByteData px = await render(c, size);
        expect(inked(px, size, const Offset(100, 220)), isTrue, reason: 'moved');
        expect(inked(px, size, const Offset(200, 220)), isFalse, reason: 'gap kept');
        c.dispose();
      });
    });
  });
}
