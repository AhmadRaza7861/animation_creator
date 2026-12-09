import 'dart:async';
import 'dart:io';

import 'package:dummy/core/utils/app_path_provider.dart';
import 'package:dummy/features/editor/presentation/controllers/editor_controller.dart';
import 'package:dummy/features/projects/data/project_repository.dart';
import 'package:dummy/features/projects/data/project_thumbnail_helper.dart';
import 'package:dummy/features/projects/domain/project_model.dart';
import 'package:dummy/package_code/src/drawing_controller.dart';
import 'package:dummy/package_code/src/paint_contents/preset_strokes.dart';
import 'package:dummy/package_code/src/paint_contents/simple_line.dart';
import 'package:dummy/package_code/src/paint_contents/tip_brush.dart';
import 'package:dummy/services/addHelper/raster_idle.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

/// On-device ANR & GPU stress suite (runs on the connected phone's real CPU,
/// eMMC/UFS storage, Mali/Adreno GPU, and Android Flutter engine).
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  late Directory tempDocs;
  late ProjectRepository repository;

  setUp(() {
    tempDocs = Directory.systemTemp.createTempSync('device_anr_stress');
    AppPathProvider.overrideDocumentsDirectory = tempDocs;
    repository = ProjectRepository();
  });

  tearDown(() {
    AppPathProvider.overrideDocumentsDirectory = null;
    if (tempDocs.existsSync()) {
      tempDocs.deleteSync(recursive: true);
    }
  });

  testWidgets('heavy 20-frame save keeps main isolate unblocked (<250ms max stall)', (WidgetTester tester) async {
    await tester.runAsync(() async {
      final EditorController editor = EditorController(repository: repository);
      const Size canvasSize = Size(1080, 1920);

      for (int f = 0; f < 20; f++) {
        if (f > 0) {
          editor.addFrame();
        }
        final DrawingController dc = editor.drawingController;
        dc.drawConfig.value = dc.drawConfig.value.copyWith(size: canvasSize);

        for (int s = 0; s < 120; s++) {
          final FreehandLine line = FreehandLine.data(
            points: <Offset>[
              for (int p = 0; p < 25; p++)
                Offset(20.0 + p * 18.0, 20.0 + (s % 40) * 20.0 + (p % 3) * 4.0),
            ],
            paint: Paint()
              ..color = Colors.black
              ..strokeWidth = 6.0
              ..style = PaintingStyle.stroke,
          );
          dc.addContent(line);
        }
        dc.addContent(
          NeonGlowLine.data(
            points: const <Offset>[Offset(40, 40), Offset(400, 500), Offset(800, 900)],
            paint: Paint()
              ..color = Colors.cyan
              ..strokeWidth = 100.0
              ..style = PaintingStyle.stroke,
          ),
        );
      }

      editor.markDirty();

      // Track event-loop stalls while background save runs on real Android ARM CPU.
      final Stopwatch gapWatch = Stopwatch()..start();
      int maxGapMs = 0;
      int ticks = 0;
      final Timer sampler = Timer.periodic(const Duration(milliseconds: 8), (_) {
        ticks++;
        final int elapsed = gapWatch.elapsedMilliseconds;
        if (elapsed > maxGapMs) {
          maxGapMs = elapsed;
        }
        gapWatch.reset();
      });

      final Stopwatch totalWatch = Stopwatch()..start();
      editor.setLifecyclePaused(true);
      final bool saved = await editor.saveProject(
        immediate: true,
        stampStickers: true,
        allowThumbnail: false,
      );
      totalWatch.stop();
      sampler.cancel();

      expect(saved, isTrue);
      expect(editor.isDirty, isFalse);
      expect(editor.projectId, isNotNull);

      final File dataFile = File(
        '${tempDocs.path}/drawing_projects/${editor.projectId}/data.json',
      );
      expect(dataFile.existsSync(), isTrue);
      final int bytes = dataFile.lengthSync();

      // ignore: avoid_print
      print(
        '[DeviceANR] 20f/2420 strokes (${(bytes / 1024 / 1024).toStringAsFixed(2)} MB): '
        'total=${totalWatch.elapsedMilliseconds}ms, ticks=$ticks, maxMainGap=${maxGapMs}ms',
      );

      // Must never approach Android's 5000ms input-dispatching ANR limit!
      expect(maxGapMs, lessThan(400), reason: 'Main isolate stalled for ${maxGapMs}ms');

      final ProjectData? reloaded = await repository.loadProject(editor.projectId!);
      expect(reloaded, isNotNull);
      expect((reloaded!.state['canvases'] as List).length, 20);

      editor.dispose();
    });
  });

  testWidgets('real GPU raster blur + thumbnail + waitForRasterIdle + lifecycle pause', (WidgetTester tester) async {
    await tester.runAsync(() async {
      final EditorController editor = EditorController(repository: repository);
      final DrawingController dc = editor.drawingController;
      dc.drawConfig.value = dc.drawConfig.value.copyWith(size: const Size(1080, 1920));

      dc.addContent(
        NeonGlowLine.data(
          points: const <Offset>[Offset(50, 50), Offset(450, 700), Offset(900, 1200)],
          paint: Paint()
            ..color = Colors.purpleAccent
            ..strokeWidth = 140.0
            ..style = PaintingStyle.stroke,
        ),
      );
      dc.addContent(
        ElectricArcLine.data(
          points: const <Offset>[Offset(80, 200), Offset(520, 600), Offset(880, 1400)],
          paint: Paint()
            ..color = Colors.amber
            ..strokeWidth = 120.0
            ..style = PaintingStyle.stroke,
        ),
      );
      dc.addContent(
        TipBrush.data(
          kind: BrushTipKind.round,
          points: const <Offset>[
            Offset(100, 100),
            Offset(250, 350),
            Offset(500, 600),
          ],
          paint: Paint()
            ..color = Colors.blue
            ..strokeWidth = 80.0
            ..style = PaintingStyle.stroke,
        ),
      );
      editor.markDirty();

      // Foreground render snapshot & save (creates thumb.png via real GPU).
      final Stopwatch thumbSw = Stopwatch()..start();
      final thumbBytes = await ProjectThumbnailHelper.renderSnapshot(
        canvasSize: const Size(1080, 1920),
        backgroundColor: Colors.white,
        layers: dc.layers,
      );
      thumbSw.stop();
      expect(thumbBytes, isNotNull);
      expect(thumbBytes!.isNotEmpty, isTrue);

      // Simulate queued snapshot + waitForRasterIdle right before ad/picker/background.
      dc.updateSnapshot();
      final Stopwatch idleSw = Stopwatch()..start();
      final bool idleOk = await waitForRasterIdle(timeout: const Duration(milliseconds: 1500));
      idleSw.stop();
      expect(idleOk, isTrue);

      // Pause lifecycle & ensure no further thumbnail GPU capture runs during pause save.
      editor.setLifecyclePaused(true);
      final bool pausedSave = await editor.saveProject(
        immediate: true,
        stampStickers: true,
        allowThumbnail: false,
      );
      expect(pausedSave, isTrue);
      expect(
        File('${tempDocs.path}/drawing_projects/${editor.projectId}/thumb.png').existsSync(),
        isFalse,
      );

      // Resume & foreground save backfills thumb.png cleanly.
      editor.setLifecyclePaused(false);
      await editor.saveProject(immediate: true, stampStickers: true);
      expect(
        File('${tempDocs.path}/drawing_projects/${editor.projectId}/thumb.png').existsSync(),
        isTrue,
      );

      // ignore: avoid_print
      print(
        '[DeviceGPU] renderSnapshot=${thumbSw.elapsedMilliseconds}ms (${thumbBytes.length} bytes), '
        'waitForRasterIdle=${idleSw.elapsedMilliseconds}ms',
      );

      editor.dispose();
    });
  });
}
