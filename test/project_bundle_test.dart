import 'dart:convert';
import 'dart:io';

import 'package:archive/archive_io.dart';
import 'package:dummy/features/projects/data/project_bundle_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late Directory root;

  setUp(() {
    root = Directory.systemTemp.createTempSync('bundle_test_');
  });

  tearDown(() {
    if (root.existsSync()) root.deleteSync(recursive: true);
  });

  Map<String, dynamic> sampleState(String imgPath, String audioPath, String bgPath) => <String, dynamic>{
        'fps': 8,
        'globalBackground': <String, dynamic>{'imagePath': bgPath, 'color': 4294967295},
        'canvases': <dynamic>[
          <String, dynamic>{
            'layers': <dynamic>[
              <String, dynamic>{
                'history': <dynamic>[
                  <String, dynamic>{'type': 'ImageContent', 'imageUrl': imgPath},
                  <String, dynamic>{'type': 'ImageContent', 'imageUrl': imgPath}, // same file twice
                  <String, dynamic>{'type': 'Text', 'text': '/etc/hosts'}, // not app data, not media
                  <String, dynamic>{'type': 'Text', 'text': 'hello /world'},
                ],
              },
            ],
          },
          <String, dynamic>{'layers': <dynamic>[]},
        ],
        'audio': <String, dynamic>{
          'tracks': <dynamic>[
            <String, dynamic>{
              'clips': <dynamic>[
                <String, dynamic>{'filePath': audioPath},
                <String, dynamic>{'filePath': '/missing/file.mp3'},
              ],
            },
          ],
        },
      };

  test('export → import round trip copies files and rewrites paths', () async {
    final app = Directory('${root.path}/app')..createSync();
    final projDir = Directory('${app.path}/drawing_projects/p1/assets')..createSync(recursive: true);
    final img = File('${projDir.path}/sticker 1.png')..writeAsBytesSync(List<int>.generate(300, (i) => i % 256));
    final bg = File('${projDir.path}/bg_image.jpg')..writeAsBytesSync(<int>[1, 2, 3]);
    final rec = Directory('${app.path}/recordings')..createSync();
    final audio = File('${rec.path}/voice.m4a')..writeAsBytesSync(List<int>.filled(1000, 7));
    final thumb = File('${app.path}/drawing_projects/p1/thumb.png')..writeAsBytesSync(<int>[9, 9]);

    final bundle = '${root.path}/out/My Film.clipax';
    await ProjectBundleService.exportBundle(
      state: sampleState(img.path, audio.path, bg.path),
      meta: <String, dynamic>{'id': 'p1', 'title': 'My Film', 'fps': 8, 'frameCount': 2, 'thumbnailPath': thumb.path},
      outPath: bundle,
      thumbPath: thumb.path,
      allowedRoots: <String>[app.path],
    );
    expect(File(bundle).existsSync(), isTrue);
    expect(File('$bundle.part').existsSync(), isFalse);

    // Bundle has no absolute paths of this device.
    final archive = ZipDecoder().decodeBytes(File(bundle).readAsBytesSync());
    final dataJson = utf8.decode(archive.findFile('data.json')!.readBytes()!);
    expect(dataJson.contains(app.path), isFalse);
    expect(dataJson.contains('/etc/hosts'), isTrue, reason: 'text must stay untouched');
    expect(archive.files.where((f) => f.name.startsWith('files/')).length, 3);

    final projectsRoot = '${root.path}/other/drawing_projects';
    final meta = await ProjectBundleService.importBundle(
      bundlePath: bundle,
      projectsRoot: projectsRoot,
      stagingRoot: '${root.path}/other/staging',
      newId: 'new-id',
    );
    expect(meta['id'], 'new-id');
    expect(meta['title'], 'My Film');
    expect(meta['fps'], 8);
    expect(meta['frameCount'], 2);
    expect(meta['thumbnailPath'], '$projectsRoot/new-id/thumb.png');
    expect(File('$projectsRoot/new-id/thumb.png').readAsBytesSync(), <int>[9, 9]);
    expect(Directory('${root.path}/other/staging/import_new-id').existsSync(), isFalse);

    final state = jsonDecode(File('$projectsRoot/new-id/data.json').readAsStringSync()) as Map<String, dynamic>;
    final history = state['canvases'][0]['layers'][0]['history'] as List;
    final newImg = history[0]['imageUrl'] as String;
    expect(newImg, startsWith('$projectsRoot/new-id/assets/imported/'));
    expect(history[1]['imageUrl'], newImg);
    expect(File(newImg).readAsBytesSync(), img.readAsBytesSync());
    expect(history[2]['text'], '/etc/hosts');
    expect(history[3]['text'], 'hello /world');

    final newBg = state['globalBackground']['imagePath'] as String;
    expect(File(newBg).readAsBytesSync(), <int>[1, 2, 3]);
    final clips = state['audio']['tracks'][0]['clips'] as List;
    expect(File(clips[0]['filePath'] as String).readAsBytesSync(), audio.readAsBytesSync());
    expect(clips[1]['filePath'], '/missing/file.mp3', reason: 'missing files are left as-is');

    final metaFile = jsonDecode(File('$projectsRoot/new-id/meta.json').readAsStringSync());
    expect(metaFile['id'], 'new-id');
  });

  test('importing twice creates two independent projects', () async {
    final bundle = '${root.path}/a.clipax';
    await ProjectBundleService.exportBundle(
      state: <String, dynamic>{'fps': 12, 'canvases': <dynamic>[<String, dynamic>{}]},
      meta: <String, dynamic>{'title': 'A'},
      outPath: bundle,
    );
    final projects = '${root.path}/projects';
    await ProjectBundleService.importBundle(bundlePath: bundle, projectsRoot: projects, stagingRoot: root.path, newId: 'x1');
    await ProjectBundleService.importBundle(bundlePath: bundle, projectsRoot: projects, stagingRoot: root.path, newId: 'x2');
    expect(File('$projects/x1/meta.json').existsSync(), isTrue);
    expect(File('$projects/x2/meta.json').existsSync(), isTrue);
  });

  test('rejects non-zip, foreign zip and newer version', () async {
    final junk = File('${root.path}/junk.clipax')..writeAsStringSync('not a zip');
    Future<void> imp(String p) => ProjectBundleService.importBundle(
        bundlePath: p, projectsRoot: '${root.path}/projects', stagingRoot: root.path, newId: 'z');

    await expectLater(imp(junk.path), throwsA(isA<ProjectBundleException>()
        .having((e) => e.code, 'code', ProjectBundleException.notABundle)));

    Future<String> zipWith(String name, Map<String, String> entries) async {
      final path = '${root.path}/$name';
      final enc = ZipFileEncoder()..create(path);
      entries.forEach((k, v) => enc.addArchiveFile(ArchiveFile.string(k, v)));
      enc.closeSync();
      return path;
    }

    final foreign = await zipWith('foreign.zip', <String, String>{'hello.txt': 'hi'});
    await expectLater(imp(foreign), throwsA(isA<ProjectBundleException>()
        .having((e) => e.code, 'code', ProjectBundleException.notABundle)));

    final newer = await zipWith('newer.clipax', <String, String>{
      ProjectBundleService.manifestName: jsonEncode(<String, dynamic>{'format': 'clipax-project', 'version': 99}),
      'data.json': '{}',
    });
    await expectLater(imp(newer), throwsA(isA<ProjectBundleException>()
        .having((e) => e.code, 'code', ProjectBundleException.newerVersion)));
    expect(Directory('${root.path}/projects/z').existsSync(), isFalse);
  });

  test('zip-slip entry names never escape the project folder', () async {
    final path = '${root.path}/evil.clipax';
    final enc = ZipFileEncoder()..create(path);
    enc.addArchiveFile(ArchiveFile.string(ProjectBundleService.manifestName,
        jsonEncode(<String, dynamic>{'format': 'clipax-project', 'version': 1})));
    enc.addArchiveFile(ArchiveFile.string('data.json',
        jsonEncode(<String, dynamic>{'a': 'clipax://files/../../evil.txt', 'b': 'clipax://files/ok.png'})));
    enc.addArchiveFile(ArchiveFile.string('files/../../evil.txt', 'pwned'));
    enc.addArchiveFile(ArchiveFile.string('files/ok.png', 'png'));
    enc.closeSync();

    final projects = '${root.path}/deep/projects';
    await ProjectBundleService.importBundle(bundlePath: path, projectsRoot: projects, stagingRoot: '${root.path}/deep', newId: 'e');
    expect(File('${root.path}/evil.txt').existsSync(), isFalse);
    expect(File('${root.path}/deep/evil.txt').existsSync(), isFalse);
    final state = jsonDecode(File('$projects/e/data.json').readAsStringSync());
    expect(state['a'], '');
    expect(File(state['b'] as String).readAsStringSync(), 'png');
  });

  test('safeFileName and shouldBundlePath', () {
    expect(ProjectBundleService.safeFileName('../a/b c.png'), 'a_b_c.png');
    expect(ProjectBundleService.safeFileName('...'), 'file');
    expect(ProjectBundleService.safeFileName('Мой фильм'), 'Мой_фильм');
    expect(ProjectBundleService.shouldBundlePath('/data/app/x.bin', <String>['/data/app']), isTrue);
    expect(ProjectBundleService.shouldBundlePath('/data/application/x.bin', <String>['/data/app']), isFalse);
    expect(ProjectBundleService.shouldBundlePath('/sdcard/Music/a.MP3', const <String>[]), isTrue);
    expect(ProjectBundleService.shouldBundlePath('/etc/hosts', const <String>[]), isFalse);
    expect(ProjectBundleService.shouldBundlePath('relative.png', const <String>[]), isFalse);
    expect(ProjectBundleService.shouldBundlePath('/proc/self/x.png', const <String>[]), isFalse);
  });
}
