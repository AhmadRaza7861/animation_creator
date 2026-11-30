import 'dart:io';

import 'package:dummy/core/utils/app_path_provider.dart';
import 'package:dummy/features/editor/presentation/controllers/editor_controller.dart';
import 'package:dummy/features/projects/data/project_repository.dart';
import 'package:dummy/package_code/paint_contents.dart';
import 'package:flutter_test/flutter_test.dart';

/// Regression (found on a Samsung A10): after a text sticker was committed or
/// deleted the toolbar highlighted "Brush", but the previous tool (e.g. the
/// Line shape) kept drawing.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory docs;

  setUp(() {
    docs = Directory.systemTemp.createTempSync('text_tool_brush');
    AppPathProvider.overrideDocumentsDirectory = docs;
  });
  tearDown(() {
    AppPathProvider.overrideDocumentsDirectory = null;
    if (docs.existsSync()) docs.deleteSync(recursive: true);
  });

  Future<EditorController> editorWithLineTool() async {
    final ProjectRepository repo = ProjectRepository();
    final String id = await repo.saveProject(
      title: 'T',
      state: <String, dynamic>{'fps': 12, 'canvases': <dynamic>[]},
    );
    final EditorController c = EditorController(projectId: id, repository: repo);
    await c.loadProjectData();
    c.selectShape('line'); // Shapes → Line
    expect(c.drawingController.currentContent, isA<SimpleLine>());
    return c;
  }

  test('committing a text sticker returns to a real brush', () async {
    final EditorController c = await editorWithLineTool();
    c.addTextSticker('Hello', const Offset(50, 50));
    c.stampActiveSticker();

    expect(c.activeCategory, 'Brush');
    expect(c.drawingController.currentContent, isA<FreehandLine>(),
        reason: 'highlighted Brush must actually draw freehand');
    c.dispose();
  });

  test('deleting a text sticker returns to a real brush', () async {
    final EditorController c = await editorWithLineTool();
    c.addTextSticker('Hello', const Offset(50, 50));
    c.deleteActiveSticker();

    expect(c.activeCategory, 'Brush');
    expect(c.drawingController.currentContent, isA<FreehandLine>());
    c.dispose();
  });
}
