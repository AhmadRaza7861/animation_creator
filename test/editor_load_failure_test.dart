import 'dart:io';

import 'package:dummy/core/utils/app_path_provider.dart';
import 'package:dummy/features/editor/presentation/controllers/editor_controller.dart';
import 'package:dummy/features/projects/data/project_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Regression tests: an unreadable project used to open as an empty canvas
/// under the SAME id, and the first autosave overwrote the user's real files.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory docs;
  late ProjectRepository repo;

  setUp(() {
    docs = Directory.systemTemp.createTempSync('editor_load_failure');
    AppPathProvider.overrideDocumentsDirectory = docs;
    repo = ProjectRepository();
  });

  tearDown(() {
    AppPathProvider.overrideDocumentsDirectory = null;
    if (docs.existsSync()) docs.deleteSync(recursive: true);
  });

  Directory projectsRoot() => Directory('${docs.path}/drawing_projects');

  Future<String> createCorruptProject() async {
    final String id = await repo.saveProject(
      title: 'Precious',
      state: <String, dynamic>{'fps': 12, 'canvases': <dynamic>[]},
    );
    // Damage every copy so nothing can be recovered automatically.
    final String dir = '${projectsRoot().path}/$id';
    for (final String name in <String>['data.json', 'data.json.bak', 'data.json.tmp']) {
      final File f = File('$dir/$name');
      if (f.existsSync()) f.deleteSync();
    }
    File('$dir/data.json').writeAsStringSync('{"canvases": [ {"lay');
    return id;
  }

  test('unreadable project: loading ends, original files are never overwritten', () async {
    final String id = await createCorruptProject();
    final File dataFile = File('${projectsRoot().path}/$id/data.json');
    final String original = dataFile.readAsStringSync();

    final EditorController c = EditorController(projectId: id, repository: repo);
    await c.loadProjectData();

    expect(c.isLoadingProject, isFalse, reason: 'no endless loading screen');
    expect(c.projectLoadFailed, isTrue);
    expect(c.projectId, isNull, reason: 'detached from the broken project');
    expect(c.canvases, isNotEmpty);

    // User draws, autosave/close saves.
    c.markDirty();
    expect(await c.saveProject(immediate: true), isTrue);

    expect(dataFile.readAsStringSync(), original,
        reason: 'the original (possibly recoverable) file must be untouched');
    expect(c.projectId, isNotNull);
    expect(c.projectId, isNot(id), reason: 'new work goes to a NEW project');
    c.dispose();
  });

  test('closing a failed project without drawing creates no empty copy', () async {
    final String id = await createCorruptProject();
    final EditorController c = EditorController(projectId: id, repository: repo);
    await c.loadProjectData();

    final int before = projectsRoot().listSync().length;
    await c.saveProject(immediate: true, stampStickers: true); // save-on-close
    expect(projectsRoot().listSync().length, before);
    c.dispose();
  });

  test('an edit made while a save is running is not marked as saved', () async {
    final String id = await repo.saveProject(
      title: 'P',
      state: <String, dynamic>{'fps': 12, 'canvases': <dynamic>[]},
    );
    final EditorController c = EditorController(projectId: id, repository: repo);
    await c.loadProjectData();

    c.markDirty();
    final Future<bool> save = c.saveProject(immediate: true);
    c.markDirty(); // user draws while the save is in progress
    await save;

    expect(c.isDirty, isTrue,
        reason: 'the stroke drawn during the save still needs saving');
    c.dispose();
  });

  group('Project settings round-trip (found on a Samsung A10)', () {
    Future<EditorController> editorWithStroke() async {
      final String id = await repo.saveProject(
        title: 'P',
        state: <String, dynamic>{'fps': 12, 'canvases': <dynamic>[]},
      );
      final EditorController c = EditorController(projectId: id, repository: repo);
      await c.loadProjectData();
      // Draw a stroke; autosave would only fire 3s later.
      final d = c.drawingController;
      d.startDraw(const Offset(10, 10));
      d.drawing(const Offset(40, 40));
      d.drawing(const Offset(80, 60));
      d.endDraw();
      expect(d.getHistory.length, 1);
      return c;
    }

    Future<int> strokesAfterSettings(EditorController c) async {
      // What the Project settings screen does, then the editor reloads.
      await repo.updateProject(c.projectId!, title: 'Renamed');
      await c.loadProjectData();
      return c.canvases.first.getHistory.length;
    }

    test('without saving first, a fresh stroke is wiped (the hazard)', () async {
      final EditorController c = await editorWithStroke();
      expect(await strokesAfterSettings(c), 0);
      c.dispose();
    });

    test('flushToDisk() before opening settings keeps the stroke', () async {
      final EditorController c = await editorWithStroke();
      await c.flushToDisk();
      expect(await strokesAfterSettings(c), 1);
      expect((await repo.loadProject(c.projectId!))!.meta.title, 'Renamed');
      c.dispose();
    });
  });
}
