import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:dummy/core/services/stabilizer_prefs.dart';
import 'package:dummy/core/utils/app_path_provider.dart';
import 'package:dummy/features/editor/presentation/controllers/editor_controller.dart';
import 'package:dummy/features/editor/presentation/widgets/canvas_selector.dart';
import 'package:dummy/features/editor/presentation/widgets/fill_threshold_control.dart';
import 'package:dummy/features/editor/services/movie_export_service.dart';
import 'package:dummy/features/projects/data/project_repository.dart';
import 'package:dummy/package_code/src/drawing_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Frame strip: tap the selected frame', () {
    Future<List<String>> pumpSelector(
      WidgetTester tester, {
      required void Function(int) onSelect,
    }) async {
      final actions = <String>[];
      const int frameCount = 3;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SizedBox(
              height: 80,
              width: 400,
              child: CanvasSelector(
                thumbnails: List<ui.Image?>.filled(frameCount, null),
                currentIndex: 0,
                onSelect: onSelect,
                onAdd: () {},
                onOpenGallery: () {},
                onOpenFrames: () {},
                onImportVideo: () {},
                onPlay: () {},
                onFrameAction: (action, index) => actions.add('$action:$index'),
                canvasKeys: List.generate(
                  frameCount,
                  (i) => ValueKey('canvas_$i'),
                ),
                onReorder: (_, _) {},
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      return actions;
    }

    testWidgets('tapping another frame selects it, no sheet', (tester) async {
      final selected = <int>[];
      await pumpSelector(tester, onSelect: selected.add);
      await tester.tap(find.byKey(const ValueKey('canvas_1')));
      await tester.pumpAndSettle();
      expect(selected, [1]);
      expect(find.byIcon(Icons.image_outlined), findsNothing);
    });

    testWidgets('tapping the selected frame opens actions with Save as Image',
        (tester) async {
      final selected = <int>[];
      final actions = await pumpSelector(tester, onSelect: selected.add);
      await tester.tap(find.byKey(const ValueKey('canvas_0')));
      await tester.pumpAndSettle();
      expect(selected, isEmpty);
      final saveTile = find.byIcon(Icons.image_outlined);
      expect(saveTile, findsOneWidget);
      await tester.ensureVisible(saveTile);
      await tester.tap(saveTile);
      await tester.pumpAndSettle();
      expect(actions, ['saveImage:0']);
    });
  });

  group('Save frame as image renderer', () {
    testWidgets('renders a PNG at 1080 on the long side, keeping the ratio',
        (tester) async {
      await tester.runAsync(() async {
        final c = DrawingController();
        c.drawConfig.value = c.drawConfig.value.copyWith(
          size: const Size(400, 300),
        );
        final Uint8List png = await MovieExportService.renderFramePng(
          controller: c,
          globalBackground: CanvasBackground(color: Colors.white),
        );
        // PNG signature + IHDR width/height (big endian).
        expect(png.sublist(0, 4), [0x89, 0x50, 0x4E, 0x47]);
        final bd = ByteData.sublistView(png);
        expect(bd.getUint32(16), 1080);
        expect(bd.getUint32(20), 810);
        c.dispose();
      });
    });
  });

  group('Fill threshold', () {
    late Directory dir;
    setUp(() {
      dir = Directory.systemTemp.createTempSync('fill_prefs');
      AppPathProvider.overrideDocumentsDirectory = dir;
      DrawingController.fillTolerance = DrawingController.defaultFillTolerance;
      DrawingController.stabilizerStrength = 0.0;
    });
    tearDown(() {
      AppPathProvider.overrideDocumentsDirectory = null;
      DrawingController.fillTolerance = DrawingController.defaultFillTolerance;
      DrawingController.stabilizerStrength = 0.0;
      if (dir.existsSync()) dir.deleteSync(recursive: true);
    });

    test('default is unchanged (0.15)', () {
      expect(DrawingController.fillTolerance, 0.15);
    });

    test('saves and restores with the stabilizer in the same file', () async {
      StabilizerPrefs.set(0.4);
      StabilizerPrefs.setFillTolerance(0.3);
      StabilizerPrefs.flush();
      await Future<void>.delayed(const Duration(milliseconds: 50));
      DrawingController.fillTolerance = 0.15;
      DrawingController.stabilizerStrength = 0.0;
      await StabilizerPrefs.load();
      expect(DrawingController.fillTolerance, closeTo(0.3, 1e-9));
      expect(DrawingController.stabilizerStrength, closeTo(0.4, 1e-9));
    });

    test('old prefs file without fill key keeps the default', () async {
      File('${dir.path}/clipax_brush_prefs.json')
          .writeAsStringSync('{"stabilizer":0.2}');
      await StabilizerPrefs.load();
      expect(DrawingController.fillTolerance, 0.15);
      expect(DrawingController.stabilizerStrength, closeTo(0.2, 1e-9));
    });

    test('out of range values are clamped', () {
      StabilizerPrefs.setFillTolerance(5);
      expect(DrawingController.fillTolerance, DrawingController.maxFillTolerance);
      StabilizerPrefs.setFillTolerance(-1);
      expect(DrawingController.fillTolerance, 0.0);
      StabilizerPrefs.flush();
    });

    testWidgets('presets and slider update the tolerance', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: Padding(
              padding: EdgeInsets.all(16),
              child: SizedBox(width: 260, child: FillThresholdControl()),
            ),
          ),
        ),
      );
      expect(find.text('30%'), findsOneWidget); // 0.15 of 0.5
      await tester.tap(find.text('High'));
      await tester.pump(const Duration(milliseconds: 200));
      expect(DrawingController.fillTolerance, closeTo(0.30, 1e-9));
      expect(find.text('60%'), findsOneWidget);
      await tester.tap(find.text('Low'));
      await tester.pump(const Duration(milliseconds: 200));
      expect(DrawingController.fillTolerance, closeTo(0.05, 1e-9));
      await tester.drag(find.byType(Slider), const Offset(-400, 0));
      await tester.pump(const Duration(milliseconds: 200));
      expect(DrawingController.fillTolerance, 0.0);
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(milliseconds: 500));
    });
  });

  group('Reopen on the last used frame', () {
    late Directory docs;
    late ProjectRepository repo;
    setUp(() {
      docs = Directory.systemTemp.createTempSync('last_frame');
      AppPathProvider.overrideDocumentsDirectory = docs;
      repo = ProjectRepository();
    });
    tearDown(() {
      AppPathProvider.overrideDocumentsDirectory = null;
      if (docs.existsSync()) docs.deleteSync(recursive: true);
    });

    Future<String> saveWithFrames(int frames, int selected) async {
      final c = EditorController(repository: repo);
      c.drawingController.drawConfig.value = c.drawingController.drawConfig
          .value
          .copyWith(size: const Size(200, 200));
      for (int i = 1; i < frames; i++) {
        c.addFrame();
      }
      c.selectCanvas(selected);
      c.markDirty();
      expect(
        await c.saveProject(immediate: true, allowThumbnail: false),
        isTrue,
      );
      final id = c.projectId!;
      c.dispose();
      return id;
    }

    Future<int> reopen(String id) async {
      final c = EditorController(repository: repo, projectId: id);
      await c.loadProjectData();
      final idx = c.currentIndex;
      expect(c.canvases.length, greaterThan(idx));
      c.dispose();
      return idx;
    }

    test('restores the selected frame', () async {
      final id = await saveWithFrames(5, 3);
      expect(await reopen(id), 3);
    });

    test('old projects without the key open on frame 1', () async {
      final id = await saveWithFrames(4, 2);
      final f = File('${docs.path}/drawing_projects/$id/data.json');
      final Map<String, dynamic> data =
          jsonDecode(f.readAsStringSync()) as Map<String, dynamic>;
      data.remove('lastFrameIndex');
      f.writeAsStringSync(jsonEncode(data));
      expect(await reopen(id), 0);
    });

    test('an out of range index is clamped to the last frame', () async {
      final id = await saveWithFrames(3, 1);
      final f = File('${docs.path}/drawing_projects/$id/data.json');
      final Map<String, dynamic> data =
          jsonDecode(f.readAsStringSync()) as Map<String, dynamic>;
      data['lastFrameIndex'] = 99;
      f.writeAsStringSync(jsonEncode(data));
      expect(await reopen(id), 2);
    });
  });
}
