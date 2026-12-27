import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:math' as math;
import 'dart:typed_data';
import 'package:flutter/foundation.dart';
import 'package:uuid/uuid.dart';
import 'project_bundle_service.dart';
import 'package:flutter/painting.dart';
import '../../../../core/utils/app_path_provider.dart';
import '../../../../core/utils/foreground_gate.dart';
import '../domain/project_model.dart';
import 'project_thumbnail_helper.dart';

class ProjectRepository {
  static const String _projectsDirName = 'drawing_projects';
  final Uuid _uuid = const Uuid();

  /// Per-project operation queue, shared by ALL repository instances.
  ///
  /// The editor (autosave, lifecycle saves, its save-on-close), the projects
  /// screen (rename / duplicate) and project settings all write the same
  /// files. Without serialization two writers interleave on `data.json.tmp`
  /// (corrupting it) or a reader sees a half-written file.
  static final Map<String, Future<void>> _projectLocks = <String, Future<void>>{};

  static Future<T> _withProjectLock<T>(String id, Future<T> Function() body) async {
    final Future<void> previous = _projectLocks[id] ?? Future<void>.value();
    final Completer<void> done = Completer<void>();
    final Future<void> mine = done.future;
    _projectLocks[id] = mine;
    try {
      await previous;
      return await body();
    } finally {
      done.complete();
      if (identical(_projectLocks[id], mine)) {
        _projectLocks.remove(id);
      }
    }
  }

  /// Files to try when reading `<name>`, newest first:
  ///  - `<name>`      the committed file
  ///  - `<name>.tmp`  a fully written new version whose final rename was
  ///                  interrupted (only used if it parses)
  ///  - `<name>.bak`  the previous committed version
  static List<File> _candidates(String dirPath, String name) => <File>[
        File('$dirPath/$name'),
        File('$dirPath/$name.tmp'),
        File('$dirPath/$name.bak'),
      ];

  /// Returns the first candidate that exists and parses as a JSON object
  /// (and satisfies [isValid]), or null. A half-written file is never valid
  /// JSON, so parsing alone proves a copy is complete. Runs synchronously:
  /// call inside an isolate for large files.
  static Map<String, dynamic>? _readFirstValidJsonSync(
    String dirPath,
    String name, {
    bool Function(Map<String, dynamic>)? isValid,
  }) {
    for (final File f in _candidates(dirPath, name)) {
      if (!f.existsSync()) continue;
      try {
        final dynamic decoded = jsonDecode(f.readAsStringSync());
        if (decoded is Map<String, dynamic> && (isValid == null || isValid(decoded))) {
          if (!f.path.endsWith('/$name')) {
            debugPrint('[ProjectRepository] Recovered $name from ${f.path}');
          }
          return decoded;
        }
      } catch (e) {
        debugPrint('[ProjectRepository] Unreadable ${f.path}: $e');
      }
    }
    return null;
  }

  /// Crash-safe replace of `<dirPath>/<name>`:
  /// write `.tmp` (flushed) → move current file to `.bak` → rename `.tmp` into
  /// place. At every instant at least one complete copy exists on disk, and
  /// [_readFirstValidJsonSync] finds it. Never deletes the old file first.
  ///
  /// Passing a mutable `Map`/`List` project graph directly into `Isolate.run`
  /// forced Dart VM `CopyMutableObjectGraph` / `SlowForwardMap` on the UI
  /// thread, causing ANRs when saving large projects on background/pause.
  /// Instead, we encode to UTF-8 incrementally with <=5 ms event-loop yields
  /// (producing bytes identical to `utf8.encode(jsonEncode(json))`) and pass a
  /// zero-copy [TransferableTypedData] handle to the background isolate so
  /// synchronous disk write (`flush: true`) + renames happen off the UI thread
  /// without copying any mutable object graph.
  static final JsonUtf8Encoder _jsonUtf8Encoder = JsonUtf8Encoder();
  static final Uint8List _kNullBytes = Uint8List.fromList(utf8.encode('null'));
  static final Uint8List _kTrueBytes = Uint8List.fromList(utf8.encode('true'));
  static final Uint8List _kFalseBytes = Uint8List.fromList(utf8.encode('false'));

  static Future<Uint8List> _encodeJsonUtf8Yielding(
    Object? root, {
    Duration sliceBudget = const Duration(milliseconds: 5),
  }) async =>
      (await _encodeJsonUtf8Chunks(root, sliceBudget: sliceBudget)).toBytes();

  /// Encodes [root] as UTF-8 JSON into a list of 64 KB blocks, yielding to the
  /// event loop every [sliceBudget].
  ///
  /// Since Flutter 3.29 Dart runs on Android's main thread, so garbage made
  /// here turns into ANRs (Play vitals showed GC MarkingVisitor /
  /// ForwardPointers stalls inside this encoder). The old version called
  /// `JsonUtf8Encoder.convert` once per number/string, which allocates a fresh
  /// buffer each time (millions for a big project), then concatenated
  /// everything into one huge array. Now numbers and plain-ASCII strings are
  /// written straight into reusable blocks; only unusual values (escapes,
  /// non-ASCII, custom objects) go through the encoder. Output bytes are
  /// identical to `utf8.encode(jsonEncode(root))`.
  static Future<_JsonByteChunks> _encodeJsonUtf8Chunks(
    Object? root, {
    Duration sliceBudget = const Duration(milliseconds: 5),
  }) async {
    final _JsonByteChunks out = _JsonByteChunks();
    final List<_JsonEncodeFrame> stack = <_JsonEncodeFrame>[];
    final Stopwatch sliceTimer = Stopwatch()..start();
    int opsSinceCheck = 0;

    void writeString(String value) {
      if (!out.tryAddPlainJsonString(value)) {
        out.addAll(_jsonUtf8Encoder.convert(value));
        if (value.length >= 8192) opsSinceCheck = 64;
      }
    }

    void pushOrWrite(Object? value) {
      if (value is Map) {
        out.addByte(0x7B); // '{'
        stack.add(_JsonEncodeFrame.map(value));
      } else if (value is List) {
        out.addByte(0x5B); // '['
        stack.add(_JsonEncodeFrame.list(value));
      } else if (value == null) {
        out.addAll(_kNullBytes);
      } else if (value is bool) {
        out.addAll(value ? _kTrueBytes : _kFalseBytes);
      } else if (value is int) {
        out.addInt(value);
      } else if (value is double && value.isFinite) {
        out.addAscii(value.toString()); // same text jsonEncode writes
      } else if (value is String) {
        writeString(value);
      } else {
        // NaN/Infinity (throws like jsonEncode) and objects with toJson().
        out.addAll(_jsonUtf8Encoder.convert(value));
        opsSinceCheck = 64;
      }
    }

    pushOrWrite(root);

    final int budgetMs = sliceBudget.inMilliseconds;
    while (stack.isNotEmpty) {
      final _JsonEncodeFrame frame = stack.last;
      if (frame.isMap) {
        final Iterator<MapEntry<dynamic, dynamic>> it = frame.entries!;
        if (it.moveNext()) {
          if (!frame.first) {
            out.addByte(0x2C); // ','
          } else {
            frame.first = false;
          }
          final MapEntry<dynamic, dynamic> entry = it.current;
          final Object? key = entry.key;
          if (key is! String) {
            throw JsonUnsupportedObjectError(key);
          }
          writeString(key);
          out.addByte(0x3A); // ':'
          pushOrWrite(entry.value);
        } else {
          out.addByte(0x7D); // '}'
          stack.removeLast();
        }
      } else {
        final Iterator<dynamic> it = frame.elements!;
        if (it.moveNext()) {
          if (!frame.first) {
            out.addByte(0x2C); // ','
          } else {
            frame.first = false;
          }
          pushOrWrite(it.current);
        } else {
          out.addByte(0x5D); // ']'
          stack.removeLast();
        }
      }

      if (++opsSinceCheck >= 64) {
        opsSinceCheck = 0;
        if (sliceTimer.elapsedMilliseconds >= budgetMs) {
          await Future<void>.delayed(Duration.zero);
          sliceTimer.reset();
        }
      }
    }

    return out;
  }

  /// Exposed for regression testing of byte-identical yielding encoding.
  @visibleForTesting
  static Future<Uint8List> encodeJsonUtf8YieldingForTest(
    Object? json, {
    Duration sliceBudget = const Duration(milliseconds: 5),
  }) =>
      _encodeJsonUtf8Yielding(json, sliceBudget: sliceBudget);

  static Future<void> _atomicWriteJson(
    String dirPath,
    String name,
    Object json,
  ) async {
    final _JsonByteChunks chunks = await _encodeJsonUtf8Chunks(json);
    try {
      // Hands the blocks over without first joining them into one big array.
      final TransferableTypedData transferable =
          TransferableTypedData.fromList(chunks.blocks);
      await Isolate.run<void>(
        () => _atomicWriteTransferableBytesSync(dirPath, name, transferable),
      );
    } on ArgumentError catch (e) {
      debugPrint('[ProjectRepository] Isolate write unavailable for $name: $e');
      _atomicWriteBytesSync(dirPath, name, chunks.toBytes());
    }
  }

  static void _atomicWriteTransferableBytesSync(
    String dirPath,
    String name,
    TransferableTypedData transferable,
  ) {
    final Uint8List bytes = transferable.materialize().asUint8List();
    _atomicWriteBytesSync(dirPath, name, bytes);
  }

  static void _atomicWriteBytesSync(
    String dirPath,
    String name,
    Uint8List bytes,
  ) {
    final File target = File('$dirPath/$name');
    final File tmp = File('$dirPath/$name.tmp');
    final File bak = File('$dirPath/$name.bak');
    tmp.writeAsBytesSync(bytes, flush: true);
    if (target.existsSync()) {
      target.renameSync(bak.path); // atomic; replaces any older .bak
    }
    tmp.renameSync(target.path);
  }

  Future<Directory> _getProjectsDirectory() async {
    final root = await AppPathProvider.getSafeDocumentsDirectory();
    final dir = Directory('${root.path}/$_projectsDirName');
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    return dir;
  }

  Future<Directory> _getProjectDirectory(String projectId) async {
    final root = await _getProjectsDirectory();
    final dir = Directory('${root.path}/$projectId');
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    return dir;
  }

  String generateId() => _uuid.v4();

  Future<Directory> getProjectDirectory(String projectId) => _getProjectDirectory(projectId);

  Future<List<ProjectMeta>> listProjects() async {
    try {
      final dir = await _getProjectsDirectory();
      final dirPath = dir.path;
      return await Isolate.run<List<ProjectMeta>>(() {
        final List<ProjectMeta> projects = [];
        final d = Directory(dirPath);
        if (!d.existsSync()) return projects;
        final entities = d.listSync();
        for (final entity in entities) {
          if (entity is Directory) {
            // Falls back to meta.json.tmp / .bak so an interrupted save
            // never makes a project vanish from the list.
            final Map<String, dynamic>? metaJson =
                _readFirstValidJsonSync(entity.path, 'meta.json');
            if (metaJson != null) {
              try {
                projects.add(ProjectMeta.fromJson(metaJson));
              } catch (e) {
                debugPrint('[ProjectRepository] Bad meta in ${entity.path}: $e');
              }
            }
          }
        }
        projects.sort((a, b) => b.lastModified.compareTo(a.lastModified));
        return projects;
      });
    } catch (e) {
      debugPrint('Error listing projects: $e');
      return [];
    }
  }

  /// Loads a project. Waits for any in-flight save of the same project, then
  /// reads the newest valid copy (data.json → .tmp → .bak). Returns null only
  /// if no readable copy exists.
  Future<ProjectData?> loadProject(String projectId) =>
      _withProjectLock(projectId, () => _loadUnlocked(projectId));

  Future<ProjectData?> _loadUnlocked(String projectId) async {
    try {
      final dir = await _getProjectDirectory(projectId);
      final dirPath = dir.path;
      return await Isolate.run<ProjectData?>(() {
        final Map<String, dynamic>? metaJson =
            _readFirstValidJsonSync(dirPath, 'meta.json');
        final Map<String, dynamic>? state =
            _readFirstValidJsonSync(dirPath, 'data.json');
        if (metaJson == null || state == null) {
          return null;
        }
        return ProjectData(meta: ProjectMeta.fromJson(metaJson), state: state);
      });
    } catch (e) {
      debugPrint('Error loading project $projectId: $e');
      return null;
    }
  }

  /// Read → modify → write as ONE locked step, so a concurrent editor save
  /// can't land in between and be overwritten (rename, project settings).
  /// Returns false if the project could not be loaded.
  Future<bool> updateProject(
    String projectId, {
    String? title,
    Map<String, dynamic> Function(Map<String, dynamic> state)? transformState,
  }) {
    return _withProjectLock(projectId, () async {
      final ProjectData? data = await _loadUnlocked(projectId);
      if (data == null) return false;
      final Map<String, dynamic> newState = transformState == null
          ? data.state
          : transformState(Map<String, dynamic>.from(data.state));
      await _saveUnlocked(
        projectId: projectId,
        title: title,
        state: newState,
        thumbnailBytes: null,
        preserveLastModified: false,
      );
      return true;
    });
  }

  Future<String> saveProject({
    String? projectId,
    String? title,
    required Map<String, dynamic> state,
    List<int>? thumbnailBytes,
    bool preserveLastModified = false,
  }) {
    final String id = projectId ?? _uuid.v4();
    return _withProjectLock(
      id,
      () => _saveUnlocked(
        projectId: id,
        title: title,
        state: state,
        thumbnailBytes: thumbnailBytes,
        preserveLastModified: preserveLastModified,
      ),
    );
  }

  Future<String> _saveUnlocked({
    required String projectId,
    String? title,
    required Map<String, dynamic> state,
    List<int>? thumbnailBytes,
    bool preserveLastModified = false,
  }) async {
    try {
      final id = projectId;
      final dir = await _getProjectDirectory(id);
      final dirPath = dir.path;

      String? thumbnailPath;
      if (thumbnailBytes != null && thumbnailBytes.isNotEmpty) {
        final thumbFile = File('$dirPath/thumb.png');
        final thumbTmp = File('$dirPath/thumb.png.tmp');
        await thumbTmp.writeAsBytes(thumbnailBytes, flush: true);
        await thumbTmp.rename(thumbFile.path);
        thumbnailPath = thumbFile.path;
      }

      ProjectMeta meta;
      final Map<String, dynamic>? oldMetaJson =
          _readFirstValidJsonSync(dirPath, 'meta.json');
      if (oldMetaJson != null) {
        try {
          final oldMeta = ProjectMeta.fromJson(oldMetaJson);
          meta = ProjectMeta(
            id: id,
            title: title ?? oldMeta.title,
            createdAt: oldMeta.createdAt,
            lastModified: preserveLastModified ? oldMeta.lastModified : DateTime.now(),
            thumbnailPath: thumbnailPath ?? oldMeta.thumbnailPath,
            fps: state['fps'] as int? ?? oldMeta.fps,
            frameCount: ((state['canvases'] as List?)?.length ?? 0) > 0
                ? (state['canvases'] as List).length
                : (oldMeta.frameCount ?? 1),
          );
        } catch (_) {
          meta = ProjectMeta(
            id: id,
            title: title ?? 'Untitled Project',
            createdAt: DateTime.now(),
            lastModified: DateTime.now(),
            thumbnailPath: thumbnailPath,
            fps: state['fps'] as int? ?? 12,
            frameCount: ((state['canvases'] as List?)?.length ?? 0) > 0
                ? (state['canvases'] as List).length
                : 1,
          );
        }
      } else {
        meta = ProjectMeta(
          id: id,
          title: title ?? 'Untitled Project',
          createdAt: DateTime.now(),
          lastModified: DateTime.now(),
          thumbnailPath: thumbnailPath,
          fps: state['fps'] as int? ?? 12,
          frameCount: ((state['canvases'] as List?)?.length ?? 0) > 0
              ? (state['canvases'] as List).length
              : 1,
        );
      }

      // 0. Ensure all external/temporary image assets are copied into the project's permanent directory
      final Map<String, dynamic> persistentState = Map<String, dynamic>.from(state);

      if (persistentState['globalBackground'] is Map) {
        final bgMap = Map<String, dynamic>.from(persistentState['globalBackground'] as Map);
        final rawPath = bgMap['imagePath'] as String?;
        if (rawPath != null && rawPath.isNotEmpty) {
          final srcFile = File(rawPath);
          if (!rawPath.startsWith(dirPath) && await srcFile.exists()) {
            final assetsDir = Directory('$dirPath/assets');
            if (!await assetsDir.exists()) {
              await assetsDir.create(recursive: true);
            }
            final ext = rawPath.contains('.') ? rawPath.split('.').last : 'png';
            final destFile = File('${assetsDir.path}/bg_image.$ext');
            try {
              await srcFile.copy(destFile.path);
              bgMap['imagePath'] = destFile.path;
              persistentState['globalBackground'] = bgMap;
            } catch (_) {}
          }
        }
      }

      // 0.2 Ensure all canvas layer image assets are copied into the project directory
      final canvasesList = persistentState['canvases'] as List<dynamic>?;
      if (canvasesList != null) {
        final assetsDir = Directory('$dirPath/assets');
        final Stopwatch assetScanTimer = Stopwatch()..start();
        int itemsScanned = 0;
        for (final c in canvasesList) {
          if (c is Map) {
            final layersList = c['layers'] as List<dynamic>?;
            if (layersList != null) {
              for (final l in layersList) {
                if (l is Map) {
                  final historyList = l['history'] as List<dynamic>?;
                  if (historyList != null) {
                    for (final item in historyList) {
                      if (item is Map && item['type'] == 'ImageContent') {
                        final rawUrl = item['imageUrl'] as String?;
                        if (rawUrl != null && rawUrl.isNotEmpty && !rawUrl.startsWith('http') && !rawUrl.startsWith('assets/')) {
                          final srcFile = File(rawUrl);
                          if (!rawUrl.startsWith(dirPath) && await srcFile.exists()) {
                            if (!await assetsDir.exists()) {
                              await assetsDir.create(recursive: true);
                            }
                            final fileName = srcFile.uri.pathSegments.isNotEmpty
                                ? srcFile.uri.pathSegments.last
                                : 'img_${DateTime.now().millisecondsSinceEpoch}.png';
                            final destFile = File('${assetsDir.path}/$fileName');
                            try {
                              if (!await destFile.exists() || await destFile.length() != await srcFile.length()) {
                                await srcFile.copy(destFile.path);
                              }
                              item['imageUrl'] = destFile.path;
                            } catch (_) {}
                          }
                        }
                      }
                      if (++itemsScanned >= 128) {
                        itemsScanned = 0;
                        if (assetScanTimer.elapsedMilliseconds >= 5) {
                          await Future<void>.delayed(Duration.zero);
                          assetScanTimer.reset();
                        }
                      }
                    }
                  }
                }
              }
            }
          }
        }
      }

      // 1. data.json, then 2. meta.json — each crash-safe (see _atomicWriteJson).
      await _atomicWriteJson(dirPath, 'data.json', persistentState);
      await _atomicWriteJson(dirPath, 'meta.json', meta.toJson());

      if (thumbnailBytes != null && thumbnailBytes.isNotEmpty) {
        try {
          final thumbFile = File('$dirPath/thumb.png');
          await FileImage(thumbFile).evict();
        } catch (_) {}
      }

      return id;
    } catch (e) {
      debugPrint('Error saving project: $e');
      rethrow;
    }
  }

  /// Backfills `thumb.png` for an existing saved project whose thumbnail is
  /// missing on disk while keeping its original `lastModified` timestamp.
  Future<ProjectMeta?> ensureThumbnailFromSavedState(String projectId) =>
      _withProjectLock(projectId, () => _ensureThumbnailUnlocked(projectId));

  Future<ProjectMeta?> _ensureThumbnailUnlocked(String projectId) async {
    try {
      final dir = await _getProjectDirectory(projectId);
      final dirPath = dir.path;

      final Map<String, dynamic>? oldMetaJson =
          _readFirstValidJsonSync(dirPath, 'meta.json');
      if (oldMetaJson == null) return null;
      final ProjectMeta oldMeta = ProjectMeta.fromJson(oldMetaJson);
      if (oldMeta.thumbnailPath != null &&
          oldMeta.thumbnailPath!.isNotEmpty &&
          File(oldMeta.thumbnailPath!).existsSync()) {
        return oldMeta;
      }

      // If thumb.png exists on disk even though meta.thumbnailPath was null, link it cleanly.
      final File thumbFile = File('$dirPath/thumb.png');
      Uint8List? thumbBytes;
      if (!thumbFile.existsSync()) {
        final Map<String, dynamic>? state = await Isolate.run(
          () => _readFirstValidJsonSync(dirPath, 'data.json'),
        );
        if (state == null) return null;
        if (!ProjectThumbnailHelper.stateHasVisualContent(state)) {
          return null;
        }
        // Thumbnail backfill is optional: never start this GPU render while
        // the app is leaving / in the background (ANR on surface destroy).
        // It is retried the next time the project list loads.
        if (!ForegroundGate.isForeground) return null;
        thumbBytes = await ProjectThumbnailHelper.renderFromState(state);
        if (thumbBytes == null || thumbBytes.isEmpty) {
          return null;
        }
        await thumbFile.writeAsBytes(thumbBytes, flush: true);
      }

      final ProjectMeta updatedMeta = ProjectMeta(
        id: oldMeta.id,
        title: oldMeta.title,
        createdAt: oldMeta.createdAt,
        lastModified: oldMeta.lastModified,
        thumbnailPath: thumbFile.path,
        fps: oldMeta.fps,
        frameCount: oldMeta.frameCount,
      );

      await _atomicWriteJson(dirPath, 'meta.json', updatedMeta.toJson());

      try {
        await FileImage(thumbFile).evict();
      } catch (_) {}

      return updatedMeta;
    } catch (e) {
      debugPrint('Error backfilling thumbnail for $projectId: $e');
      return null;
    }
  }

  /// Writes a portable `.clipax` copy of the project into a fresh temp folder
  /// and returns its path (for the share sheet). Waits for in-flight saves.
  Future<String> exportProjectBundle(String projectId) async {
    final ProjectData? data = await loadProject(projectId);
    if (data == null) throw Exception('Project not found');
    final Directory dir = await _getProjectDirectory(projectId);
    final Directory docs = await AppPathProvider.getSafeDocumentsDirectory();
    final Directory temp = await AppPathProvider.getSafeTempDirectory();
    final String outDir = '${temp.path}/clipax_share_${DateTime.now().millisecondsSinceEpoch}';
    final String name = ProjectBundleService.safeFileName(data.meta.title, fallback: 'Clipax_Project');
    return ProjectBundleService.exportBundle(
      state: data.state,
      meta: data.meta.toJson(),
      outPath: '$outDir/$name.${ProjectBundleService.fileExtension}',
      thumbPath: '${dir.path}/thumb.png',
      allowedRoots: <String>{docs.parent.path, temp.parent.path, docs.path, temp.path}.toList(),
    );
  }

  /// Imports a `.clipax` bundle as a NEW project (never overwrites one).
  /// Throws [ProjectBundleException] for files that aren't valid bundles.
  Future<ProjectMeta> importProjectBundle(String bundlePath) async {
    final Directory root = await _getProjectsDirectory();
    final Directory docs = await AppPathProvider.getSafeDocumentsDirectory();
    final Directory staging = Directory('${docs.path}/.clipax_import');
    // Leftovers of an import that was killed half-way.
    try {
      if (await staging.exists()) {
        final DateTime cutoff = DateTime.now().subtract(const Duration(hours: 1));
        await for (final FileSystemEntity e in staging.list(followLinks: false)) {
          if ((await e.stat()).modified.isBefore(cutoff)) {
            await e.delete(recursive: true);
          }
        }
      }
    } catch (_) {}
    final String id = _uuid.v4();
    final Map<String, dynamic> metaJson = await _withProjectLock(
      id,
      () => ProjectBundleService.importBundle(
        bundlePath: bundlePath,
        projectsRoot: root.path,
        stagingRoot: staging.path,
        newId: id,
      ),
    );
    return ProjectMeta.fromJson(metaJson);
  }

  Future<void> deleteProject(String projectId) =>
      _withProjectLock(projectId, () => _deleteUnlocked(projectId));

  Future<void> _deleteUnlocked(String projectId) async {
    try {
      final dir = await _getProjectDirectory(projectId);
      if (await dir.exists()) {
        await dir.delete(recursive: true);
      }
    } catch (e) {
      debugPrint('Error deleting project $projectId: $e');
    }
  }
}

/// Growable UTF-8 output made of fixed 64 KB blocks (no per-value buffers and
/// no final copy into one giant array).
class _JsonByteChunks {
  static const int _blockSize = 64 * 1024;

  final List<Uint8List> _full = <Uint8List>[];
  Uint8List _block = Uint8List(_blockSize);
  int _pos = 0;

  void _nextBlock() {
    _full.add(_block);
    _block = Uint8List(_blockSize);
    _pos = 0;
  }

  void addByte(int byte) {
    if (_pos == _blockSize) _nextBlock();
    _block[_pos++] = byte;
  }

  void addAll(List<int> bytes) {
    int offset = 0;
    final int total = bytes.length;
    while (offset < total) {
      if (_pos == _blockSize) _nextBlock();
      final int n = math.min(_blockSize - _pos, total - offset);
      _block.setRange(_pos, _pos + n, bytes, offset);
      _pos += n;
      offset += n;
    }
  }

  /// [text] must be ASCII (number text).
  void addAscii(String text) {
    for (int i = 0; i < text.length; i++) {
      addByte(text.codeUnitAt(i));
    }
  }

  void addInt(int value) {
    if (value >= 0 && value < 10) {
      addByte(0x30 + value);
      return;
    }
    addAscii(value.toString());
  }

  /// Writes `"value"` when it needs no JSON escaping and is plain ASCII;
  /// returns false (writing nothing) otherwise.
  bool tryAddPlainJsonString(String value) {
    final int len = value.length;
    for (int i = 0; i < len; i++) {
      final int c = value.codeUnitAt(i);
      if (c < 0x20 || c >= 0x7F || c == 0x22 || c == 0x5C) return false;
    }
    addByte(0x22);
    for (int i = 0; i < len; i++) {
      addByte(value.codeUnitAt(i));
    }
    addByte(0x22);
    return true;
  }

  /// Completed blocks plus a view of the used part of the last one.
  List<Uint8List> get blocks => <Uint8List>[
        ..._full,
        if (_pos > 0) Uint8List.sublistView(_block, 0, _pos),
      ];

  int get length => _full.length * _blockSize + _pos;

  Uint8List toBytes() {
    if (_full.isEmpty) return Uint8List.sublistView(_block, 0, _pos);
    final Uint8List bytes = Uint8List(length);
    int offset = 0;
    for (final Uint8List b in blocks) {
      bytes.setRange(offset, offset + b.length, b);
      offset += b.length;
    }
    return bytes;
  }
}

class _JsonEncodeFrame {
  _JsonEncodeFrame.map(Map<dynamic, dynamic> map)
      : entries = map.entries.iterator,
        elements = null,
        isMap = true;

  _JsonEncodeFrame.list(List<dynamic> list)
      : elements = list.iterator,
        entries = null,
        isMap = false;

  final bool isMap;
  final Iterator<MapEntry<dynamic, dynamic>>? entries;
  final Iterator<dynamic>? elements;
  bool first = true;
}
