import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:archive/archive_io.dart';

/// Why a bundle could not be read. [code] maps to a translation key.
class ProjectBundleException implements Exception {
  final String code;
  final String? detail;
  const ProjectBundleException(this.code, [this.detail]);

  static const String notABundle = 'bundleErrorInvalid';
  static const String newerVersion = 'bundleErrorNewer';
  static const String tooLarge = 'bundleErrorTooLarge';

  @override
  String toString() => 'ProjectBundleException($code${detail == null ? '' : ': $detail'})';
}

/// Portable single-file copy of a project (`.clipax`, a zip).
///
/// Layout:
///   clipax_project.json  manifest (format id + version)
///   data.json            project state; every referenced local file path is
///                        replaced by `clipax://files/<name>`
///   meta.json            title / fps / frame count
///   thumb.png            optional thumbnail
///   files/<name>         referenced images, background, audio
///
/// Import always creates a NEW project (new id) so nothing is overwritten.
/// All zip work runs on a background isolate.
class ProjectBundleService {
  static const String fileExtension = 'clipax';
  static const String manifestName = 'clipax_project.json';
  static const String formatId = 'clipax-project';
  static const int formatVersion = 1;
  static const String tokenPrefix = 'clipax://files/';

  static const int maxTotalBytes = 1024 * 1024 * 1024; // 1 GB unpacked
  static const int maxEntries = 5000;

  static const Set<String> _mediaExtensions = <String>{
    'png', 'jpg', 'jpeg', 'webp', 'gif', 'heic', 'heif', 'bmp',
    'mp3', 'm4a', 'aac', 'wav', 'ogg', 'oga', 'opus', 'flac', 'amr', '3gp',
    'mp4', 'mov', 'webm',
  };

  /// Writes a bundle of [state]/[meta] to [outPath]. Local files referenced
  /// by the state are included when they live under one of [allowedRoots]
  /// (the app's own folders) or are media files. Returns [outPath].
  static Future<String> exportBundle({
    required Map<String, dynamic> state,
    required Map<String, dynamic> meta,
    required String outPath,
    String? thumbPath,
    List<String> allowedRoots = const <String>[],
  }) {
    return Isolate.run(() => _exportSync(
          state: state,
          meta: meta,
          outPath: outPath,
          thumbPath: thumbPath,
          allowedRoots: allowedRoots,
        ));
  }

  /// Unpacks [bundlePath] into a new project folder `<projectsRoot>/<newId>`.
  /// Files are first written to [stagingRoot] and moved into place only when
  /// complete, so a half-imported project never shows up in the list.
  /// Returns the new project's meta json.
  static Future<Map<String, dynamic>> importBundle({
    required String bundlePath,
    required String projectsRoot,
    required String stagingRoot,
    required String newId,
  }) {
    final String nowIso = DateTime.now().toIso8601String();
    return Isolate.run(() => _importSync(
          bundlePath: bundlePath,
          projectsRoot: projectsRoot,
          stagingRoot: stagingRoot,
          newId: newId,
          nowIso: nowIso,
        ));
  }

  /// `My Film!` → `My_Film_` ; never empty, never a path.
  static String safeFileName(String name, {String fallback = 'file'}) {
    String s = name.replaceAll(RegExp(r'[\\/]'), '_');
    s = s.replaceAll(RegExp(r'[^\p{L}\p{N}_\s.\-]', unicode: true), '_').trim();
    s = s.replaceAll(RegExp(r'\s+'), '_');
    s = s.replaceAll(RegExp(r'^[._]+'), '');
    if (s.isEmpty) s = fallback;
    if (s.length > 80) {
      final int dot = s.lastIndexOf('.');
      final String ext = (dot > 0 && s.length - dot <= 8) ? s.substring(dot) : '';
      s = s.substring(0, 80 - ext.length) + ext;
    }
    return s;
  }

  static bool shouldBundlePath(String value, List<String> allowedRoots) {
    if (value.length < 2 || value.length > 1024) return false;
    if (!value.startsWith('/')) return false;
    if (value.contains('\n') || value.contains('\u0000')) return false;
    if (value.startsWith('/proc/') || value.startsWith('/sys/') || value.startsWith('/dev/')) {
      return false;
    }
    for (final String root in allowedRoots) {
      if (root.isNotEmpty && value.startsWith(root.endsWith('/') ? root : '$root/')) return true;
    }
    final int dot = value.lastIndexOf('.');
    if (dot < 0 || dot < value.lastIndexOf('/')) return false;
    return _mediaExtensions.contains(value.substring(dot + 1).toLowerCase());
  }

  // ---------------------------------------------------------------- export

  static String _exportSync({
    required Map<String, dynamic> state,
    required Map<String, dynamic> meta,
    required String outPath,
    required String? thumbPath,
    required List<String> allowedRoots,
  }) {
    final Map<String, String> entryForPath = <String, String>{};
    final List<File> files = <File>[];
    int totalBytes = 0;

    dynamic walk(dynamic v) {
      if (v is Map) {
        return <String, dynamic>{for (final e in v.entries) e.key.toString(): walk(e.value)};
      }
      if (v is List) return v.map(walk).toList();
      if (v is String && shouldBundlePath(v, allowedRoots)) {
        final String? known = entryForPath[v];
        if (known != null) return '$tokenPrefix$known';
        final File f = File(v);
        if (f.existsSync()) {
          totalBytes += f.lengthSync();
          if (totalBytes > maxTotalBytes) {
            throw const ProjectBundleException(ProjectBundleException.tooLarge);
          }
          final String base = f.uri.pathSegments.isNotEmpty ? f.uri.pathSegments.last : 'file';
          final String name = '${files.length}_${safeFileName(Uri.decodeComponent(base))}';
          entryForPath[v] = name;
          files.add(f);
          return '$tokenPrefix$name';
        }
      }
      return v;
    }

    final dynamic portableState = walk(state);

    final Map<String, dynamic> portableMeta = <String, dynamic>{
      'title': meta['title'],
      'fps': meta['fps'],
      'frameCount': meta['frameCount'],
      'createdAt': meta['createdAt'],
    };

    final File out = File(outPath);
    out.parent.createSync(recursive: true);
    if (out.existsSync()) out.deleteSync();
    final String tmpPath = '$outPath.part';
    final File tmp = File(tmpPath);
    if (tmp.existsSync()) tmp.deleteSync();

    final ZipFileEncoder encoder = ZipFileEncoder();
    encoder.create(tmpPath);
    try {
      encoder.addArchiveFile(ArchiveFile.string(
        manifestName,
        jsonEncode(<String, dynamic>{
          'format': formatId,
          'version': formatVersion,
          'title': meta['title'],
          'exportedAt': DateTime.now().toIso8601String(),
          'files': entryForPath.values.toList(),
        }),
      ));
      encoder.addArchiveFile(ArchiveFile.string('meta.json', jsonEncode(portableMeta)));
      encoder.addArchiveFile(ArchiveFile.string('data.json', jsonEncode(portableState)));
      if (thumbPath != null && File(thumbPath).existsSync()) {
        encoder.addFileSync(File(thumbPath), 'thumb.png', ZipFileEncoder.store);
      }
      for (int i = 0; i < files.length; i++) {
        final String name = entryForPath[files[i].path]!;
        encoder.addFileSync(files[i], 'files/$name', ZipFileEncoder.store);
      }
      encoder.closeSync();
    } catch (e) {
      try {
        encoder.closeSync();
      } catch (_) {}
      if (tmp.existsSync()) tmp.deleteSync();
      rethrow;
    }
    tmp.renameSync(outPath);
    return outPath;
  }

  // ---------------------------------------------------------------- import

  static Map<String, dynamic> _importSync({
    required String bundlePath,
    required String projectsRoot,
    required String stagingRoot,
    required String newId,
    required String nowIso,
  }) {
    final String finalDirPath = '$projectsRoot/$newId';
    final Directory staging = Directory('$stagingRoot/import_$newId');
    final InputFileStream input = InputFileStream(bundlePath);
    try {
      final Archive archive;
      try {
        archive = ZipDecoder().decodeStream(input);
      } catch (e) {
        throw ProjectBundleException(ProjectBundleException.notABundle, '$e');
      }
      if (archive.length > maxEntries) {
        throw const ProjectBundleException(ProjectBundleException.tooLarge);
      }
      int total = 0;
      ArchiveFile? manifestEntry, dataEntry, metaEntry, thumbEntry;
      for (final ArchiveFile f in archive) {
        if (!f.isFile) continue;
        total += f.size;
        switch (f.name) {
          case manifestName:
            manifestEntry = f;
          case 'data.json':
            dataEntry = f;
          case 'meta.json':
            metaEntry = f;
          case 'thumb.png':
            thumbEntry = f;
        }
      }
      if (total > maxTotalBytes) {
        throw const ProjectBundleException(ProjectBundleException.tooLarge);
      }
      if (manifestEntry == null || dataEntry == null) {
        throw const ProjectBundleException(ProjectBundleException.notABundle);
      }

      final Map<String, dynamic> manifest = _decodeJsonEntry(manifestEntry);
      if (manifest['format'] != formatId) {
        throw const ProjectBundleException(ProjectBundleException.notABundle);
      }
      final Object? version = manifest['version'];
      if (version is! int || version > formatVersion) {
        throw const ProjectBundleException(ProjectBundleException.newerVersion);
      }
      final Map<String, dynamic> state = _decodeJsonEntry(dataEntry);
      final Map<String, dynamic> bundleMeta =
          metaEntry != null ? _decodeJsonEntry(metaEntry) : <String, dynamic>{};

      if (Directory(finalDirPath).existsSync()) {
        throw ProjectBundleException(ProjectBundleException.notABundle, 'id collision');
      }
      if (staging.existsSync()) staging.deleteSync(recursive: true);
      final Directory assets = Directory('${staging.path}/assets/imported')..createSync(recursive: true);

      final Map<String, String> pathForToken = <String, String>{};
      final Set<String> usedNames = <String>{};
      for (final ArchiveFile f in archive) {
        if (!f.isFile || !f.name.startsWith('files/')) continue;
        final String token = f.name.substring('files/'.length);
        if (token.isEmpty || token.contains('/') || token.contains('\\') || token.contains('..')) {
          continue; // never write outside the project folder
        }
        String safe = safeFileName(token);
        while (!usedNames.add(safe)) {
          safe = '_$safe';
        }
        final OutputFileStream out = OutputFileStream('${assets.path}/$safe');
        try {
          f.writeContent(out);
        } finally {
          out.closeSync();
        }
        pathForToken[token] = '$finalDirPath/assets/imported/$safe';
      }

      dynamic walk(dynamic v) {
        if (v is Map) {
          return <String, dynamic>{for (final e in v.entries) e.key.toString(): walk(e.value)};
        }
        if (v is List) return v.map(walk).toList();
        if (v is String && v.startsWith(tokenPrefix)) {
          return pathForToken[v.substring(tokenPrefix.length)] ?? '';
        }
        return v;
      }

      final Map<String, dynamic> newState = walk(state) as Map<String, dynamic>;

      String? thumbnailPath;
      if (thumbEntry != null) {
        final OutputFileStream out = OutputFileStream('${staging.path}/thumb.png');
        try {
          thumbEntry.writeContent(out);
        } finally {
          out.closeSync();
        }
        thumbnailPath = '$finalDirPath/thumb.png';
      }

      final List<dynamic>? canvases = newState['canvases'] as List<dynamic>?;
      final Object? rawTitle = bundleMeta['title'] ?? manifest['title'];
      final String title =
          (rawTitle is String && rawTitle.trim().isNotEmpty) ? rawTitle.trim() : 'Imported Project';
      final Map<String, dynamic> meta = <String, dynamic>{
        'id': newId,
        'title': title.length > 120 ? title.substring(0, 120) : title,
        'createdAt': nowIso,
        'lastModified': nowIso,
        'thumbnailPath': thumbnailPath,
        'fps': (newState['fps'] is int) ? newState['fps'] : (bundleMeta['fps'] is int ? bundleMeta['fps'] : 12),
        'frameCount': (canvases != null && canvases.isNotEmpty)
            ? canvases.length
            : (bundleMeta['frameCount'] is int ? bundleMeta['frameCount'] : 1),
      };

      File('${staging.path}/data.json').writeAsStringSync(jsonEncode(newState), flush: true);
      // meta.json last: a folder without it is never listed as a project.
      File('${staging.path}/meta.json').writeAsStringSync(jsonEncode(meta), flush: true);

      Directory(projectsRoot).createSync(recursive: true);
      staging.renameSync(finalDirPath);
      return meta;
    } catch (e) {
      try {
        if (staging.existsSync()) staging.deleteSync(recursive: true);
      } catch (_) {}
      if (e is ProjectBundleException) rethrow;
      if (e is FormatException || e is TypeError) {
        throw ProjectBundleException(ProjectBundleException.notABundle, '$e');
      }
      rethrow;
    } finally {
      input.closeSync();
    }
  }

  static Map<String, dynamic> _decodeJsonEntry(ArchiveFile f) {
    final bytes = f.readBytes();
    if (bytes == null) throw const ProjectBundleException(ProjectBundleException.notABundle);
    final Object? decoded = jsonDecode(utf8.decode(bytes));
    if (decoded is! Map<String, dynamic>) {
      throw const ProjectBundleException(ProjectBundleException.notABundle);
    }
    return decoded;
  }
}
