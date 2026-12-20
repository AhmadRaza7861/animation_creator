import 'dart:io';
import 'dart:ui';

import 'package:dummy/core/utils/app_path_provider.dart';
import 'package:dummy/features/editor/presentation/controllers/editor_controller.dart';
import 'package:dummy/features/projects/data/project_repository.dart';
import 'package:dummy/features/templates/data/tutorial_project_builder.dart';
import 'package:dummy/package_code/src/paint_contents/circle.dart';
import 'package:flutter_test/flutter_test.dart';

/// Lesson stencils must line up with the editor canvas on every screen size
/// (phones, tablets, landscape, split screen).
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory docs;
  late ProjectRepository repo;
  setUp(() {
    docs = Directory.systemTemp.createTempSync('lesson_scale');
    AppPathProvider.overrideDocumentsDirectory = docs;
    repo = ProjectRepository();
  });
  tearDown(() {
    AppPathProvider.overrideDocumentsDirectory = null;
    if (docs.existsSync()) docs.deleteSync(recursive: true);
  });

  Circle? firstCircle(EditorController c) {
    for (final layer in c.canvases.first.layers) {
      for (final item in layer.history) {
        if (item is Circle) return item;
      }
    }
    return null;
  }

  /// Opens [state] in the editor and lays it out on a [canvas]-sized board.
  Future<EditorController> open(Map<String, dynamic> state, Size canvas) async {
    final id = await repo.saveProject(title: 'Lesson', state: state);
    final c = EditorController(repository: repo, projectId: id);
    await c.loadProjectData();
    c.checkAndScaleLegacyCanvasSize(canvas);
    return c;
  }

  const Size native = Size(TutorialProjectBuilder.canvasW, TutorialProjectBuilder.canvasH);

  for (final Size canvas in const [
    Size(360, 202.5), // small phone
    Size(411, 231.2), // typical phone
    Size(1000, 562.5), // tablet / landscape
  ]) {
    test('native lesson lines up on a ${canvas.width} wide canvas', () async {
      final raw = TutorialProjectBuilder.buildBouncingBallProject();
      final c = await open(raw, canvas);
      final Size? size = c.canvases.first.drawConfig.value.size;
      expect(size!.width, closeTo(canvas.width, 0.5));
      final circle = firstCircle(c)!;
      // Ball keeps the same RELATIVE position on the canvas.
      final rawCircle = (raw['canvases'] as List).first['layers'][0]['history']
          .firstWhere((h) => h['type'] == 'Circle');
      final double relX = (rawCircle['center']['dx'] as num) / native.width;
      expect(circle.center.dx / size.width, closeTo(relX, 0.01));
      c.dispose();
    });
  }

  test('BUG (old behaviour): pre-scaled to screen width, opened on a smaller '
      'tablet canvas -> stencil is NOT rescaled and sits off the canvas', () async {
    final raw = TutorialProjectBuilder.buildBouncingBallProject();
    // What the lesson screen used to do on a 1280 dp wide tablet.
    final prescaled =
        TutorialProjectBuilder.scaleProjectState(raw, const Size(1280, 720));
    final c = await open(prescaled, const Size(1000, 562.5));
    expect(c.canvases.first.drawConfig.value.size!.width, 1280,
        reason: 'editor keeps the screen-width size, not its own canvas');
    c.dispose();
  });
}
