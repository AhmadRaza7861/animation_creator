// Driver for running integration_test/ on a device in profile mode:
//   flutter drive --profile -d <device> \
//     --driver=test_driver/integration_test.dart \
//     --target=integration_test/all_brushes_on_device_test.dart
import 'package:integration_test/integration_test_driver.dart';

Future<void> main() => integrationDriver();
