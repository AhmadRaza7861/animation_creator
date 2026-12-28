import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/gestures.dart';
import 'package:flutter/foundation.dart';

import '../utils/app_path_provider.dart';

/// Stylus options (Settings → Stylus), remembered across launches.
///
/// Defaults keep the app exactly as before: fingers draw, palm rejection on,
/// and a stylus eraser end / side button erases.
class StylusPrefs {
  StylusPrefs._();

  static const String _fileName = 'clipax_stylus_prefs.json';

  /// Only a stylus draws; one finger pans, two fingers zoom/rotate.
  static final ValueNotifier<bool> stylusOnly = ValueNotifier<bool>(false);

  /// Ignore large touches (palm) and touches right after another one.
  static final ValueNotifier<bool> palmRejection = ValueNotifier<bool>(true);

  /// Stylus eraser end or side button erases for that stroke.
  static final ValueNotifier<bool> stylusEraser = ValueNotifier<bool>(true);

  /// Two fingers rotate the canvas (zoom and pan always work).
  static final ValueNotifier<bool> canvasRotation = ValueNotifier<bool>(true);

  static bool isStylus(PointerEvent e) =>
      e.kind == PointerDeviceKind.stylus || e.kind == PointerDeviceKind.invertedStylus;

  /// True when this stylus event should erase (eraser end, or side button).
  static bool wantsEraser(PointerEvent e) {
    if (!stylusEraser.value || !isStylus(e)) return false;
    return e.kind == PointerDeviceKind.invertedStylus ||
        (e.buttons & kSecondaryStylusButton) != 0;
  }

  /// A finger event that must not draw because stylus-only is on.
  /// Anything that is not a pen or a mouse counts as a finger: some devices
  /// report touches as `unknown`.
  static bool ignoresForDrawing(PointerEvent e) =>
      stylusOnly.value && !isStylus(e) && e.kind != PointerDeviceKind.mouse;

  static Future<File> _file() async {
    final Directory dir = await AppPathProvider.getSafeDocumentsDirectory();
    return File('${dir.path}/$_fileName');
  }

  static Future<void> load() async {
    try {
      final File f = await _file();
      if (!await f.exists()) return;
      final Object? data = jsonDecode(await f.readAsString());
      if (data is! Map) return;
      if (data['stylusOnly'] is bool) stylusOnly.value = data['stylusOnly'] as bool;
      if (data['palmRejection'] is bool) palmRejection.value = data['palmRejection'] as bool;
      if (data['stylusEraser'] is bool) stylusEraser.value = data['stylusEraser'] as bool;
      if (data['canvasRotation'] is bool) canvasRotation.value = data['canvasRotation'] as bool;
    } catch (e) {
      debugPrint('StylusPrefs.load failed: $e');
    }
  }

  static Future<void> set({
    bool? stylusOnly,
    bool? palmRejection,
    bool? stylusEraser,
    bool? canvasRotation,
  }) async {
    if (stylusOnly != null) StylusPrefs.stylusOnly.value = stylusOnly;
    if (palmRejection != null) StylusPrefs.palmRejection.value = palmRejection;
    if (stylusEraser != null) StylusPrefs.stylusEraser.value = stylusEraser;
    if (canvasRotation != null) StylusPrefs.canvasRotation.value = canvasRotation;
    try {
      final File f = await _file();
      await f.writeAsString(
        jsonEncode(<String, bool>{
          'stylusOnly': StylusPrefs.stylusOnly.value,
          'palmRejection': StylusPrefs.palmRejection.value,
          'stylusEraser': StylusPrefs.stylusEraser.value,
          'canvasRotation': StylusPrefs.canvasRotation.value,
        }),
        flush: true,
      );
    } catch (e) {
      debugPrint('StylusPrefs.save failed: $e');
    }
  }

  @visibleForTesting
  static void resetForTest() {
    stylusOnly.value = false;
    palmRejection.value = true;
    stylusEraser.value = true;
    canvasRotation.value = true;
  }
}
