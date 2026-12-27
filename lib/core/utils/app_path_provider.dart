import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

/// Centralized, crash-proof directory provider with multi-level fallbacks.
/// Handles transient platform channel disconnects, Pigeon errors, and sandboxed OS paths.
class AppPathProvider {
  @visibleForTesting
  static Directory? overrideDocumentsDirectory;

  @visibleForTesting
  static Directory? overrideTempDirectory;

  /// Safely get temporary directory with multiple layers of fallbacks
  static Future<Directory> getSafeTempDirectory() async {
    if (overrideTempDirectory != null) return overrideTempDirectory!;

    // 1. Try standard getTemporaryDirectory()
    try {
      final dir = await getTemporaryDirectory();
      if (await dir.exists()) return dir;
      await dir.create(recursive: true);
      return dir;
    } catch (e) {
      debugPrint('AppPathProvider getTemporaryDirectory failed: $e');
    }

    // 2. Try getApplicationSupportDirectory()
    try {
      final dir = await getApplicationSupportDirectory();
      final tempDir = Directory('${dir.path}/temp');
      if (!await tempDir.exists()) {
        await tempDir.create(recursive: true);
      }
      return tempDir;
    } catch (e) {
      debugPrint('AppPathProvider getApplicationSupportDirectory fallback failed: $e');
    }

    // 3. Try getApplicationDocumentsDirectory()
    try {
      final dir = await getApplicationDocumentsDirectory();
      final tempDir = Directory('${dir.path}/temp');
      if (!await tempDir.exists()) {
        await tempDir.create(recursive: true);
      }
      return tempDir;
    } catch (e) {
      debugPrint('AppPathProvider getApplicationDocumentsDirectory fallback failed: $e');
    }

    // 4. Try Android specific internal storage paths
    if (Platform.isAndroid) {
      final candidatePaths = [
        '/data/user/0/com.flipbook.draw.animation/cache',
        '/data/data/com.flipbook.draw.animation/cache',
        '/data/user/0/com.flipbook.draw.animation/app_flutter',
        '/data/data/com.flipbook.draw.animation/app_flutter',
      ];
      for (final path in candidatePaths) {
        try {
          final dir = Directory(path);
          if (await dir.exists()) return dir;
          await dir.create(recursive: true);
          return dir;
        } catch (_) {}
      }
    }

    // 5. System temp directory fallback
    try {
      final sysTemp = Directory.systemTemp;
      if (await sysTemp.exists()) {
        final clipaxTemp = Directory('${sysTemp.path}/clipax_temp');
        if (!await clipaxTemp.exists()) {
          await clipaxTemp.create(recursive: true);
        }
        return clipaxTemp;
      }
    } catch (e) {
      debugPrint('AppPathProvider Directory.systemTemp fallback failed: $e');
    }

    return Directory.current;
  }

  /// Safely get documents / storage directory with fallbacks
  static Future<Directory> getSafeDocumentsDirectory() async {
    if (overrideDocumentsDirectory != null) return overrideDocumentsDirectory!;

    // 1. Try standard getApplicationDocumentsDirectory()
    try {
      final dir = await getApplicationDocumentsDirectory();
      if (await dir.exists()) return dir;
      await dir.create(recursive: true);
      return dir;
    } catch (e) {
      debugPrint('AppPathProvider getApplicationDocumentsDirectory failed: $e');
    }

    // 2. Try getApplicationSupportDirectory()
    try {
      final dir = await getApplicationSupportDirectory();
      if (await dir.exists()) return dir;
      await dir.create(recursive: true);
      return dir;
    } catch (e) {
      debugPrint('AppPathProvider getApplicationSupportDirectory fallback failed: $e');
    }

    // 3. Try getSafeTempDirectory()
    try {
      final dir = await getSafeTempDirectory();
      final docsDir = Directory('${dir.path}/documents');
      if (!await docsDir.exists()) {
        await docsDir.create(recursive: true);
      }
      return docsDir;
    } catch (e) {
      debugPrint('AppPathProvider getSafeTempDirectory docs fallback failed: $e');
    }

    // 4. Android internal storage
    if (Platform.isAndroid) {
      final candidatePaths = [
        '/data/user/0/com.flipbook.draw.animation/app_flutter',
        '/data/data/com.flipbook.draw.animation/app_flutter',
        '/data/user/0/com.flipbook.draw.animation/files',
        '/data/data/com.flipbook.draw.animation/files',
      ];
      for (final path in candidatePaths) {
        try {
          final dir = Directory(path);
          if (await dir.exists()) return dir;
          await dir.create(recursive: true);
          return dir;
        } catch (_) {}
      }
    }

    return Directory.systemTemp;
  }

  /// Safely get movie export destination directory
  static Future<Directory> getSafeExportDirectory() async {
    try {
      final docs = await getSafeDocumentsDirectory();
      final exportDir = Directory('${docs.path}/Movies/Clipax');
      if (!await exportDir.exists()) {
        await exportDir.create(recursive: true);
      }
      return exportDir;
    } catch (e) {
      debugPrint('AppPathProvider getSafeExportDirectory from docs failed: $e');
    }

    try {
      final temp = await getSafeTempDirectory();
      final exportDir = Directory('${temp.path}/Movies/Clipax');
      if (!await exportDir.exists()) {
        await exportDir.create(recursive: true);
      }
      return exportDir;
    } catch (e) {
      debugPrint('AppPathProvider getSafeExportDirectory from temp failed: $e');
    }

    return getSafeTempDirectory();
  }

  /// Temp work folders created by export / video import. They are deleted in
  /// `finally` blocks, but if the app is killed mid-export (users often leave
  /// while waiting) they stay forever — often hundreds of MB each.
  static const List<String> _tempWorkDirPrefixes = <String>[
    'export_frames_',
    'video_frames_',
    'clipax_share_',
    'clipax_incoming_',
  ];

  /// Deletes leftover export/import work folders older than [olderThan].
  /// Only folders with the exact prefixes above are touched; the age check
  /// guarantees an operation that is still running is never affected.
  static Future<int> cleanStaleTempWorkDirs({
    Duration olderThan = const Duration(hours: 6),
  }) async {
    int removed = 0;
    try {
      final Directory temp = await getSafeTempDirectory();
      final DateTime cutoff = DateTime.now().subtract(olderThan);
      await for (final FileSystemEntity e in temp.list(followLinks: false)) {
        if (e is! Directory) continue;
        final String name = e.uri.pathSegments.where((String p) => p.isNotEmpty).last;
        if (!_tempWorkDirPrefixes.any(name.startsWith)) continue;
        try {
          final FileStat stat = await e.stat();
          if (stat.modified.isBefore(cutoff)) {
            await e.delete(recursive: true);
            removed++;
          }
        } catch (err) {
          debugPrint('AppPathProvider: could not remove ${e.path}: $err');
        }
      }
    } catch (err) {
      debugPrint('AppPathProvider cleanStaleTempWorkDirs failed: $err');
    }
    if (removed > 0) {
      debugPrint('AppPathProvider: removed $removed stale temp work folder(s)');
    }
    return removed;
  }
}
