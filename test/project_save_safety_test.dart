import 'dart:convert';
import 'dart:io';

import 'package:dummy/core/utils/app_path_provider.dart';
import 'package:dummy/features/projects/data/project_repository.dart';
import 'package:dummy/features/projects/domain/project_model.dart';
import 'package:dummy/package_code/src/paint_contents/paint_content_decoder.dart';
import 'package:flutter_test/flutter_test.dart';

/// Regression tests for project data-loss bugs:
///  - concurrent saves of the same project corrupted data.json.tmp
///  - save deleted data.json/meta.json before renaming → an interrupted save
///    made the project vanish from the list
///  - a corrupt data.json made the project unloadable (and the editor then
///    autosaved an empty project over it)
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory docs;
  late ProjectRepository repo;

  setUp(() {
    docs = Directory.systemTemp.createTempSync('project_save_safety');
    AppPathProvider.overrideDocumentsDirectory = docs;
    repo = ProjectRepository();
  });

  tearDown(() {
    AppPathProvider.overrideDocumentsDirectory = null;
    if (docs.existsSync()) docs.deleteSync(recursive: true);
  });

  Map<String, dynamic> state(int marker) => <String, dynamic>{
        'fps': 12,
        'marker': marker,
        'canvases': <dynamic>[
          <String, dynamic>{'layers': <dynamic>[]},
        ],
      };

  Directory projectDir(String id) => Directory('${docs.path}/drawing_projects/$id');

  test('30 overlapping saves of one project never corrupt it', () async {
    final String id = await repo.saveProject(title: 'P', state: state(0));
    // Fire without awaiting — like inactive/hidden/paused + autosave + close.
    final List<Future<String>> saves = <Future<String>>[
      for (int i = 1; i <= 30; i++) repo.saveProject(projectId: id, state: state(i)),
    ];
    await Future.wait(saves); // must not throw (rename of a vanished .tmp, etc.)

    final ProjectData? loaded = await repo.loadProject(id);
    expect(loaded, isNotNull);
    expect(loaded!.state['marker'], 30, reason: 'saves apply in order; last wins');
    // data.json on disk is complete, valid JSON.
    final Map<String, dynamic> onDisk =
        jsonDecode(File('${projectDir(id).path}/data.json').readAsStringSync())
            as Map<String, dynamic>;
    expect(onDisk['marker'], 30);
  });

  test('large project with non-ASCII text round-trips exactly (isolate save, ANR fix)', () async {
    // ~6k strokes x 40 points + a base64 raster blob + Arabic/Chinese/emoji text.
    final Map<String, dynamic> big = <String, dynamic>{
      'fps': 24,
      'projectName': 'مشروع 动画 🎨',
      'canvases': <dynamic>[
        for (int f = 0; f < 30; f++)
          <String, dynamic>{
            'size': <String, dynamic>{'width': 1080.0, 'height': 1920.0},
            'layers': <dynamic>[
              <String, dynamic>{
                'id': 'layer_$f',
                'name': 'طبقة $f ✏️',
                'history': <dynamic>[
                  for (int s = 0; s < 200; s++)
                    <String, dynamic>{
                      'type': 'SimpleLine',
                      'points': <double>[for (int p = 0; p < 40; p++) p * 1.5 + s],
                      'color': 0xFF000000 + s,
                    },
                  <String, dynamic>{
                    'type': 'SmudgeContent',
                    'data': base64Encode(List<int>.generate(20000, (i) => i % 256)),
                  },
                ],
              },
            ],
          },
      ],
    };
    final String expected = jsonEncode(big);

    // The UI isolate must keep ticking while the save runs.
    int ticks = 0;
    final Stopwatch sw = Stopwatch()..start();
    bool done = false;
    final Future<String> save = repo.saveProject(title: 'Big', state: big);
    save.whenComplete(() => done = true);
    while (!done) {
      await Future<void>.delayed(const Duration(milliseconds: 1));
      ticks++;
    }
    final String id = await save;
    sw.stop();
    expect(ticks, greaterThan(1), reason: 'save must not monopolise the UI isolate');

    final String onDisk = File('${projectDir(id).path}/data.json').readAsStringSync();
    expect(onDisk, expected, reason: 'byte-identical to the old jsonEncode output');
    final ProjectData? loaded = await repo.loadProject(id);
    expect(jsonEncode(loaded!.state), expected);
    expect(loaded.meta.title, 'Big');
    expect(loaded.meta.frameCount, 30);
    expect(File('${projectDir(id).path}/data.json.tmp').existsSync(), isFalse);
  });

  test('previous version is kept as .bak and used if data.json is corrupt', () async {
    final String id = await repo.saveProject(title: 'P', state: state(1));
    await repo.saveProject(projectId: id, state: state(2));
    // Simulate a corrupted main file (e.g. storage glitch / partial write).
    File('${projectDir(id).path}/data.json').writeAsStringSync('{"canvases": [ {');

    final ProjectData? loaded = await repo.loadProject(id);
    expect(loaded, isNotNull, reason: 'must recover from the backup');
    expect(loaded!.state['marker'], 1);
  });

  test('save interrupted after writing .tmp: project still listed and loadable', () async {
    final String id = await repo.saveProject(title: 'Kept', state: state(1));
    final String dir = projectDir(id).path;
    // App killed after .tmp was written but before it was renamed into place.
    File('$dir/data.json.tmp').writeAsStringSync(jsonEncode(state(2)));
    File('$dir/data.json').deleteSync();
    File('$dir/meta.json').renameSync('$dir/meta.json.tmp');

    final List<ProjectMeta> list = await repo.listProjects();
    expect(list.map((ProjectMeta m) => m.title), contains('Kept'),
        reason: 'project must not vanish from the home screen');
    final ProjectData? loaded = await repo.loadProject(id);
    expect(loaded?.state['marker'], 2, reason: 'the newer complete .tmp wins');
  });

  test('half-written .tmp is ignored in favour of the last good copy', () async {
    final String id = await repo.saveProject(title: 'P', state: state(1));
    await repo.saveProject(projectId: id, state: state(2)); // data.json=2, .bak=1
    final String dir = projectDir(id).path;
    File('$dir/data.json').deleteSync();
    File('$dir/data.json.tmp').writeAsStringSync('{"canvases": [');

    final ProjectData? loaded = await repo.loadProject(id);
    expect(loaded?.state['marker'], 1);
  });

  test('rename (updateProject) cannot overwrite a queued editor save', () async {
    final String id = await repo.saveProject(title: 'Old', state: state(1));
    // Editor save still in flight when the user renames from the list.
    final Future<String> editorSave = repo.saveProject(projectId: id, state: state(99));
    final Future<bool> rename = repo.updateProject(id, title: 'New');
    await Future.wait(<Future<Object>>[editorSave, rename]);

    final ProjectData? loaded = await repo.loadProject(id);
    expect(loaded!.meta.title, 'New');
    expect(loaded.state['marker'], 99, reason: "the editor's drawing must survive");
  });

  test('updateProject on a missing project returns false and writes nothing', () async {
    expect(await repo.updateProject('does-not-exist', title: 'X'), isFalse);
  });

  test('one damaged stroke is skipped instead of failing the whole decode', () {
    expect(decodePaintContent('SimpleLine', <String, dynamic>{'paint': 'garbage'}), isNull);
    expect(decodePaintContent('TipBrush', <String, dynamic>{'kind': 9999}), isNull);
  });
}
