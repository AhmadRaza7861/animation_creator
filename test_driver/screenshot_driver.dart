// Driver that saves integration_test screenshots as PNG files:
//   SHOTS_DIR=/some/dir flutter drive --profile -d <device> \
//     --driver=test_driver/screenshot_driver.dart \
//     --target=integration_test/pencil_brushes_on_device_test.dart
import 'dart:io';

import 'package:integration_test/integration_test_driver_extended.dart';

Future<void> main() async {
  final String dir = Platform.environment['SHOTS_DIR'] ?? 'build/device_screenshots';
  await integrationDriver(
    onScreenshot: (String name, List<int> bytes, [Map<String, Object?>? args]) async {
      final File f = File('$dir/$name.png');
      await f.create(recursive: true);
      await f.writeAsBytes(bytes);
      return true;
    },
  );
}
