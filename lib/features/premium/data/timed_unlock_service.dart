import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

import '../../../core/utils/app_path_provider.dart';

/// Things a rewarded ad unlocks for a limited time (like FlipaClip: one ad
/// unlocks all "AD" brushes for a while).
enum TimedUnlock { adBrushes, extraLayers }

/// Remembers when each [TimedUnlock] was granted, saved on the device so it
/// survives an app restart. Each unlock lasts [duration].
class TimedUnlockService extends ChangeNotifier {
  TimedUnlockService._();

  static final TimedUnlockService instance = TimedUnlockService._();

  static const Duration duration = Duration(hours: 24);
  static const String _fileName = 'timed_unlocks.json';

  final Map<TimedUnlock, DateTime> _grantedAt = <TimedUnlock, DateTime>{};
  Future<void>? _loadFuture;

  @visibleForTesting
  static Directory? debugDirectoryOverride;

  @visibleForTesting
  static DateTime Function() clock = DateTime.now;

  bool isActive(TimedUnlock unlock) {
    final DateTime? at = _grantedAt[unlock];
    if (at == null) return false;
    final DateTime now = clock();
    // A clock moved backwards does not give a longer unlock.
    return !now.isBefore(at) && now.difference(at) < duration;
  }

  /// Time left, or null when not unlocked.
  Duration? remaining(TimedUnlock unlock) {
    if (!isActive(unlock)) return null;
    return duration - clock().difference(_grantedAt[unlock]!);
  }

  /// Starts (or restarts) the unlock now and saves it.
  Future<void> grant(TimedUnlock unlock) async {
    await load();
    _grantedAt[unlock] = clock();
    notifyListeners();
    await _save();
  }

  /// Loads saved unlocks (no network). Safe to call many times.
  Future<void> load() => _loadFuture ??= _loadInternal();

  Future<void> _loadInternal() async {
    try {
      final File file = await _file();
      if (!await file.exists()) return;
      final Map<String, dynamic> data =
          jsonDecode(await file.readAsString()) as Map<String, dynamic>;
      for (final TimedUnlock u in TimedUnlock.values) {
        final String? iso = data[u.name] as String?;
        final DateTime? at = iso == null ? null : DateTime.tryParse(iso);
        // A grant made in this session wins over the saved one.
        if (at != null && !_grantedAt.containsKey(u)) _grantedAt[u] = at;
      }
      notifyListeners();
    } catch (e) {
      debugPrint('[TimedUnlock] load failed: $e');
    }
  }

  Future<void> _save() async {
    try {
      final File file = await _file();
      await file.writeAsString(jsonEncode(<String, String>{
        for (final MapEntry<TimedUnlock, DateTime> e in _grantedAt.entries)
          e.key.name: e.value.toIso8601String(),
      }));
    } catch (e) {
      debugPrint('[TimedUnlock] save failed: $e');
    }
  }

  Future<File> _file() async {
    final Directory dir = debugDirectoryOverride ??
        await AppPathProvider.getSafeDocumentsDirectory();
    return File('${dir.path}/$_fileName');
  }

  @visibleForTesting
  void resetForTest({
    Map<TimedUnlock, DateTime> granted = const {},
    bool loaded = true,
  }) {
    _grantedAt
      ..clear()
      ..addAll(granted);
    _loadFuture = loaded ? Future<void>.value() : null;
  }
}
