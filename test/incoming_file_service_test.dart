import 'dart:io';

import 'package:dummy/core/services/incoming_file_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late Directory root;

  setUp(() => root = Directory.systemTemp.createTempSync('incoming_'));
  tearDown(() {
    if (root.existsSync()) root.deleteSync(recursive: true);
  });

  test('deleteCopy removes only the clipax_incoming_ cache folder', () async {
    final copyDir = Directory('${root.path}/clipax_incoming_123')..createSync();
    final copy = File('${copyDir.path}/My project.clipax')..writeAsStringSync('x');
    final other = Directory('${root.path}/user_files')..createSync();
    final otherFile = File('${other.path}/keep.clipax')..writeAsStringSync('y');

    await IncomingFileService.deleteCopy(otherFile.path);
    expect(otherFile.existsSync(), isTrue, reason: 'never deletes outside clipax_incoming_');

    await IncomingFileService.deleteCopy(copy.path);
    expect(copyDir.existsSync(), isFalse);
    expect(root.existsSync(), isTrue);
  });

  test('attach is a no-op off Android and never throws', () async {
    void handler(String _) {}
    await IncomingFileService.attach(handler);
    IncomingFileService.detach(handler);
  });
}
