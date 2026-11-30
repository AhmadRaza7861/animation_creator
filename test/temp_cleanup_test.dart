import 'dart:io';

import 'package:dummy/core/utils/app_path_provider.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late Directory temp;

  setUp(() {
    temp = Directory.systemTemp.createTempSync('temp_cleanup');
    AppPathProvider.overrideTempDirectory = temp;
  });

  tearDown(() {
    AppPathProvider.overrideTempDirectory = null;
    if (temp.existsSync()) temp.deleteSync(recursive: true);
  });

  Directory make(String name, {required Duration age}) {
    final Directory d = Directory('${temp.path}/$name')..createSync();
    File('${d.path}/frame_0001.png').writeAsBytesSync(<int>[1, 2, 3]);
    final DateTime t = DateTime.now().subtract(age);
    // Directory mtime = time of last entry change; set it via `touch`.
    Process.runSync('touch', <String>['-t', _touchStamp(t), d.path]);
    return d;
  }

  test('removes only OLD export/import work folders', () async {
    final Directory oldExport = make('export_frames_1', age: const Duration(days: 2));
    final Directory oldImport = make('video_frames_1', age: const Duration(hours: 7));
    final Directory running = make('export_frames_2', age: const Duration(minutes: 5));
    final Directory other = make('my_other_stuff', age: const Duration(days: 30));
    final File looseFile = File('${temp.path}/export_frames_file.png')
      ..writeAsBytesSync(<int>[1]);

    final int removed = await AppPathProvider.cleanStaleTempWorkDirs();

    expect(removed, 2);
    expect(oldExport.existsSync(), isFalse);
    expect(oldImport.existsSync(), isFalse);
    expect(running.existsSync(), isTrue, reason: 'in-progress export kept');
    expect(other.existsSync(), isTrue, reason: 'unrelated folders untouched');
    expect(looseFile.existsSync(), isTrue, reason: 'only directories removed');
  });
}

String _touchStamp(DateTime t) {
  String two(int v) => v.toString().padLeft(2, '0');
  return '${t.year}${two(t.month)}${two(t.day)}${two(t.hour)}${two(t.minute)}';
}
