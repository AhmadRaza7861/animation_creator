import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/widgets.dart';

import '../../package_code/src/drawing_controller.dart';
import '../utils/app_path_provider.dart';

/// Remembers the brush stabilizer strength and the fill threshold across
/// launches.
///
/// Stored as a tiny JSON file (no extra dependency). Loading is async and
/// never blocks app start; saving is debounced so dragging the slider does
/// not hit the disk on every tick.
class StabilizerPrefs {
  StabilizerPrefs._();

  static const String _fileName = 'clipax_brush_prefs.json';
  static const String _key = 'stabilizer';
  static const String _fillKey = 'fillTolerance';
  static Timer? _saveTimer;

  static Future<File> _file() async {
    final Directory dir = await AppPathProvider.getSafeDocumentsDirectory();
    return File('${dir.path}/$_fileName');
  }

  /// Loads the saved strength into [DrawingController.stabilizerStrength].
  static Future<void> load() async {
    try {
      final File f = await _file();
      if (!await f.exists()) return;
      final Object? data = jsonDecode(await f.readAsString());
      if (data is Map && data[_key] is num) {
        DrawingController.stabilizerStrength = (data[_key] as num)
            .toDouble()
            .clamp(0.0, 1.0);
      }
      if (data is Map && data[_fillKey] is num) {
        DrawingController.fillTolerance = (data[_fillKey] as num)
            .toDouble()
            .clamp(0.0, DrawingController.maxFillTolerance);
      }
    } catch (e) {
      debugPrint('StabilizerPrefs.load failed: $e');
    }
  }

  /// Applies [strength] immediately and saves it shortly after.
  static void set(double strength) {
    DrawingController.stabilizerStrength = strength.clamp(0.0, 1.0);
    _scheduleSave();
  }

  /// Applies the fill [tolerance] immediately and saves it shortly after.
  static void setFillTolerance(double tolerance) {
    DrawingController.fillTolerance = tolerance.clamp(
      0.0,
      DrawingController.maxFillTolerance,
    );
    _scheduleSave();
  }

  static void _scheduleSave() {
    _lifecycle ??= AppLifecycleListener(
      onInactive: flush,
      onPause: flush,
      onDetach: flush,
    );
    _saveTimer?.cancel();
    _saveTimer = Timer(const Duration(milliseconds: 400), _save);
  }

  /// Writes a pending change right away (popup closed / app backgrounded),
  /// so a quick close or app kill never loses the last slider move.
  static void flush() {
    final Timer? t = _saveTimer;
    if (t == null || !t.isActive) return;
    t.cancel();
    _saveTimer = null;
    unawaited(_save());
  }

  static AppLifecycleListener? _lifecycle;

  static Future<void> _save() async {
    try {
      final File f = await _file();
      await f.writeAsString(
        jsonEncode(<String, Object>{
          _key: DrawingController.stabilizerStrength,
          _fillKey: DrawingController.fillTolerance,
        }),
        flush: true,
      );
    } catch (e) {
      debugPrint('StabilizerPrefs.save failed: $e');
    }
  }
}
