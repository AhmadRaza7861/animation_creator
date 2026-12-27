import 'dart:io';

import 'package:archive/archive_io.dart';
import 'package:dummy/features/editor/services/movie_export_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late Directory root;

  setUp(() => root = Directory.systemTemp.createTempSync('png_seq_'));
  tearDown(() {
    if (root.existsSync()) root.deleteSync(recursive: true);
  });

  test('packs rendered frames into a zip and keeps the frames next to it', () async {
    final frames = Directory('${root.path}/export_frames_1')..createSync();
    for (int i = 3; i >= 1; i--) {
      File('${frames.path}/frame_000$i.png').writeAsBytesSync(<int>[i, i, i]);
    }
    final exportDir = Directory('${root.path}/Movies/Clipax')..createSync(recursive: true);

    final zipPath = await MovieExportService.packPngSequence(
      framesDir: frames,
      exportDir: exportDir,
      movieName: 'My walk cycle!',
    );

    expect(zipPath, endsWith('.zip'));
    expect(zipPath, contains('My_walk_cycle__frames_'));
    final archive = ZipDecoder().decodeBytes(File(zipPath).readAsBytesSync());
    final names = archive.files.where((f) => f.isFile).map((f) => f.name).toList()..sort();
    expect(names, <String>['frame_0001.png', 'frame_0002.png', 'frame_0003.png']);
    expect(archive.findFile('frame_0002.png')!.readBytes(), <int>[2, 2, 2]);

    final kept = MovieExportService.pngSequenceFrames(zipPath);
    expect(kept.map((f) => f.uri.pathSegments.last).toList(),
        <String>['frame_0001.png', 'frame_0002.png', 'frame_0003.png']);
    expect(frames.listSync(), isEmpty, reason: 'frames are moved, not duplicated in temp');
  });

  test('base name is file-system safe and never empty', () {
    final now = DateTime.fromMillisecondsSinceEpoch(1700000123456);
    expect(MovieExportService.pngSequenceBaseName('a/b', now: now), 'a_b_frames_123456');
    expect(MovieExportService.pngSequenceBaseName('   ', now: now), 'Clipax_Animation_frames_123456');
    expect(MovieExportService.pngSequenceBaseName('..', now: now), 'Clipax_Animation_frames_123456');
  });

  test('frames lookup is empty for non-zip outputs', () {
    expect(MovieExportService.pngSequenceFrames('/x/movie.mp4'), isEmpty);
    expect(MovieExportService.pngSequenceFrames('${root.path}/missing.zip'), isEmpty);
  });

  test('empty frame folder is an error, not an empty zip', () async {
    final frames = Directory('${root.path}/empty')..createSync();
    await expectLater(
      MovieExportService.packPngSequence(framesDir: frames, exportDir: root, movieName: 'x'),
      throwsA(isA<Exception>()),
    );
  });
}
