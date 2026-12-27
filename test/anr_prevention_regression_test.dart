import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:dummy/core/utils/app_path_provider.dart';
import 'package:dummy/features/editor/presentation/controllers/editor_controller.dart';
import 'package:dummy/features/projects/data/project_repository.dart';
import 'package:dummy/features/projects/domain/project_model.dart';
import 'package:dummy/package_code/src/drawing_controller.dart';
import 'package:dummy/package_code/src/paint_contents/preset_strokes.dart';
import 'package:dummy/package_code/src/paint_contents/simple_line.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tempDocs;
  late ProjectRepository repository;

  setUp(() {
    tempDocs = Directory.systemTemp.createTempSync('anr_prevention_test');
    AppPathProvider.overrideDocumentsDirectory = tempDocs;
    repository = ProjectRepository();
  });

  tearDown(() {
    AppPathProvider.overrideDocumentsDirectory = null;
    if (tempDocs.existsSync()) {
      tempDocs.deleteSync(recursive: true);
    }
  });

  test(
    'yielding JSON UTF-8 encoder is byte-identical to jsonEncode on complex nested structures',
    () async {
      final Map<String, dynamic> complexState = <String, dynamic>{
        'title': 'Quote "test" \\slash\n\t\r\u001F عربى 🎬',
        'negZero': -0.0,
        'boolTrue': true,
        'boolFalse': false,
        'nothing': null,
        'emptyList': <dynamic>[],
        'emptyMap': <String, dynamic>{},
        'nested': <String, dynamic>{
          'depth1': <dynamic>[
            1,
            2.5,
            <String, dynamic>{
              'depth2': <dynamic>[
                for (int i = 0; i < 400; i++)
                  <String, dynamic>{
                    'type': 'FreehandLine',
                    'id': 'stroke_$i',
                    'points': <Map<String, dynamic>>[
                      for (int p = 0; p < 25; p++)
                        <String, dynamic>{'dx': p * 1.25, 'dy': i * 0.5 + p},
                    ],
                  },
              ],
            },
          ],
        },
        'rasterBlob': base64Encode(List<int>.generate(16384, (i) => i % 256)),
      };

      final List<int> expectedBytes = utf8.encode(jsonEncode(complexState));
      final Uint8List actualBytes =
          await ProjectRepository.encodeJsonUtf8YieldingForTest(
        complexState,
        sliceBudget: const Duration(milliseconds: 1),
      );

      expect(actualBytes, equals(expectedBytes));
    },
  );

  test(
    'lifecycle background save persists drawing state safely while skipping GPU thumbnail capture',
    () async {
      final controller = EditorController(repository: repository);
      final DrawingController canvasCtrl = controller.drawingController;
      canvasCtrl.setPaintContent(SimpleLine());
      canvasCtrl.drawConfig.value =
          canvasCtrl.drawConfig.value.copyWith(size: const Size(300, 300));
      canvasCtrl.startDraw(const Offset(10, 10));
      canvasCtrl.drawing(const Offset(120, 120));
      canvasCtrl.endDraw();
      controller.markDirty();

      // Simulate Activity moving to background / Ad pause.
      controller.setLifecyclePaused(true);
      final bool bgSaved = await controller.saveProject(
        immediate: true,
        stampStickers: true,
        allowThumbnail: false,
      );

      expect(bgSaved, isTrue);
      expect(controller.isDirty, isFalse);
      expect(controller.projectId, isNotNull);
      expect(
        controller.needsThumbnailUpdate,
        isTrue,
        reason: 'GPU thumbnail capture must be deferred during lifecycle pause',
      );

      final String dirPath =
          '${tempDocs.path}/drawing_projects/${controller.projectId}';
      expect(File('$dirPath/data.json').existsSync(), isTrue);
      expect(File('$dirPath/meta.json').existsSync(), isTrue);
      expect(
        File('$dirPath/thumb.png').existsSync(),
        isFalse,
        reason: 'No GPU picture.toImage / glReadPixels thumbnail while paused',
      );

      final ProjectData? loaded =
          await repository.loadProject(controller.projectId!);
      expect(loaded, isNotNull);
      final List<dynamic> canvases =
          loaded!.state['canvases'] as List<dynamic>;
      expect(canvases.length, 1);
      final List<dynamic> layers = canvases.first['layers'] as List<dynamic>;
      final List<dynamic> history = layers.first['history'] as List<dynamic>;
      expect(history.length, 1);

      // Resume & foreground save should now generate thumb.png cleanly.
      controller.setLifecyclePaused(false);
      final bool fgSaved = await controller.saveProject(
        immediate: true,
        stampStickers: true,
      );
      expect(fgSaved, isTrue);
      expect(controller.needsThumbnailUpdate, isFalse);
      expect(File('$dirPath/thumb.png').existsSync(), isTrue);

      controller.dispose();
    },
  );

  test(
    'DrawingController pauses background snapshot timers on lifecycle pause',
    () async {
      final dc = DrawingController();
      dc.drawConfig.value =
          dc.drawConfig.value.copyWith(size: const Size(200, 200));

      dc.setLifecyclePaused(true);
      dc.updateSnapshot();
      expect(dc.realTimeSnapshot.value, isNull);

      dc.setLifecyclePaused(false);
      dc.dispose();
    },
  );

  test(
    'NeonGlowLine and ElectricArcLine render cleanly with huge stroke widths',
    () {
      final ui.PictureRecorder rec = ui.PictureRecorder();
      final Canvas canvas = Canvas(rec, const Rect.fromLTWH(0, 0, 300, 300));

      final NeonGlowLine neon = NeonGlowLine.data(
        points: const <Offset>[Offset(20, 20), Offset(120, 140), Offset(260, 80)],
        paint: Paint()
          ..color = Colors.cyan
          ..strokeWidth = 140.0
          ..style = PaintingStyle.stroke,
      );
      neon.draw(canvas, const Size(300, 300), false);

      final ElectricArcLine arc = ElectricArcLine.data(
        points: const <Offset>[Offset(10, 50), Offset(180, 150), Offset(280, 220)],
        paint: Paint()
          ..color = Colors.amber
          ..strokeWidth = 120.0
          ..style = PaintingStyle.stroke,
      );
      arc.draw(canvas, const Size(300, 300), false);

      final ui.Picture pic = rec.endRecording();
      pic.dispose();
    },
  );
}
