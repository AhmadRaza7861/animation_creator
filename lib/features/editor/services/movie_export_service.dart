import 'dart:async';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:archive/archive_io.dart';
import 'package:flutter/material.dart';
import '../../../../core/utils/foreground_gate.dart';
import 'package:ffmpeg_kit_flutter_new/ffmpeg_kit.dart';
import 'package:ffmpeg_kit_flutter_new/return_code.dart';
import '../../../../core/utils/app_path_provider.dart';
import '../../../../package_code/src/drawing_controller.dart';
import '../../../../package_code/src/helper/layer_compositor.dart';
import '../../../../package_code/src/paint_contents/image.dart';
import '../../../../package_code/src/paint_contents/shape_sticker.dart';
import '../../../../package_code/src/paint_contents/group.dart';
import '../../../../package_code/src/paint_contents/clipped.dart';
import '../../../../package_code/src/paint_contents/paint_content.dart';
import '../../../../package_code/src/paint_contents/layer_data.dart';
import '../presentation/controllers/editor_controller.dart';
import '../../projects/presentation/widgets/preview_pattern_painter.dart';
import '../../audio/domain/models/audio_project_state.dart';
import '../../audio/domain/models/audio_clip.dart';

class ExportOptions {
  final String movieName;
  final String format; // 'MP4', 'GIF' or 'PNG' (zip of frame images)
  final Size outputSize;
  final int fps;
  final bool transparentBackground;
  final bool includeWatermark;

  /// MP4 only: show each frame being drawn stroke by stroke, then play the
  /// finished animation once. Audio is left out (it would not line up).
  final bool timeLapse;

  ExportOptions({
    required this.movieName,
    required this.format,
    required this.outputSize,
    required this.fps,
    this.transparentBackground = false,
    this.includeWatermark = true,
    this.timeLapse = false,
  });
}

/// One output image: a frame, optionally with layers cut to fewer steps.
class TimeLapseJob {
  const TimeLapseJob(this.canvas, [this.layers]);
  final DrawingController canvas;
  final List<LayerData>? layers;
}

class MovieExportService {
  static Future<String> exportMovie({
    required List<DrawingController> canvases,
    required CanvasBackground globalBackground,
    required ExportOptions options,
    required void Function(double progress, String status) onProgress,
    AudioProjectState? audioState,
    bool Function()? isCancelled,
  }) async {
    if (canvases.isEmpty) {
      throw Exception('No frames to export.');
    }

    onProgress(0.05, 'Preparing frames...');

    // Preload background image if imagePath exists and image is null
    CanvasBackground effectiveBg = globalBackground;
    if (effectiveBg.image == null && effectiveBg.imagePath != null) {
      try {
        final file = File(effectiveBg.imagePath!);
        if (await file.exists()) {
          final bytes = await file.readAsBytes();
          final codec = await ui.instantiateImageCodec(bytes);
          final frame = await codec.getNextFrame();
          effectiveBg = effectiveBg.copyWith(image: frame.image);
        }
      } catch (e) {
        debugPrint('Failed to decode export background image: $e');
      }
    }

    // 1. Create temporary directory for frame images
    final tempDir = await AppPathProvider.getSafeTempDirectory();
    final framesDir = Directory('${tempDir.path}/export_frames_${DateTime.now().millisecondsSinceEpoch}');
    if (!await framesDir.exists()) {
      await framesDir.create(recursive: true);
    }

    try {
      final int fps = options.fps > 0 ? options.fps : 12;
      final int totalFrames = canvases.length;

      final bool isPngSequence = options.format.toUpperCase() == 'PNG';
      // If user only created 1 frame, write fps frames (1 full second) so FFmpeg has a valid sequence.
      // A PNG sequence needs every frame exactly once.
      final bool isTimeLapse = options.timeLapse &&
          options.format.toUpperCase() == 'MP4';
      final List<TimeLapseJob> jobs = isTimeLapse
          ? buildTimeLapseJobs(canvases, fps)
          : <TimeLapseJob>[
              for (int i = 0;
                  i < ((totalFrames == 1 && !isPngSequence) ? fps : totalFrames);
                  i++)
                TimeLapseJob(canvases[i < totalFrames ? i : 0]),
            ];
      final int renderCount = jobs.length;
      final int encodeFps = isTimeLapse ? timeLapseFps : fps;
      final double renderShare = isPngSequence ? 0.85 : 0.45;

      // 2. Render each canvas frame to PNG
      for (int i = 0; i < renderCount; i++) {
        if (isCancelled != null && isCancelled()) {
          throw Exception('Export cancelled');
        }

        // Don't queue a full-size GPU render while the app is in the
        // background (ANR in Shell::OnPlatformViewDestroyed). Resumes on return.
        await ForegroundGate.waitUntilForeground(isCancelled: isCancelled);
        if (isCancelled != null && isCancelled()) {
          throw Exception('Export cancelled');
        }

        final TimeLapseJob job = jobs[i];
        final Uint8List pngBytes = await _renderCanvasToPng(
          controller: job.canvas,
          layersOverride: job.layers,
          targetSize: options.outputSize,
          background: effectiveBg,
          transparentBackground: options.transparentBackground,
          includeWatermark: options.includeWatermark,
        );

        final String frameIndexStr = (i + 1).toString().padLeft(4, '0');
        final File frameFile = File('${framesDir.path}/frame_$frameIndexStr.png');
        await frameFile.writeAsBytes(pngBytes);

        final double frameProgress = 0.05 + (renderShare * (i + 1) / renderCount);
        onProgress(frameProgress, 'Rendering frame ${i + 1}/$renderCount...');
      }

      if (isCancelled != null && isCancelled()) {
        throw Exception('Export cancelled');
      }

      if (isPngSequence) {
        onProgress(0.92, 'Packing PNG frames...');
        final String zipPath = await packPngSequence(
          framesDir: framesDir,
          exportDir: await _getExportDirectory(),
          movieName: options.movieName,
        );
        onProgress(1.0, 'Complete!');
        return zipPath;
      }

      onProgress(0.55, 'Encoding ${options.format}...');

      // 3. Prepare destination file
      final Directory exportDir = await _getExportDirectory();
      final String safeName = options.movieName.replaceAll(RegExp(r'[^\w\s\.-]'), '_').trim().replaceAll(' ', '_');
      final String ext = options.format.toUpperCase() == 'GIF' ? 'gif' : 'mp4';
      final String timestamp = DateTime.now().millisecondsSinceEpoch.toString().substring(7);
      final String outputFilePath = '${exportDir.path}/${safeName}_$timestamp.$ext';

      // 4. Construct FFmpeg arguments
      final String inputPattern = '${framesDir.path}/frame_%04d.png';
      final bool isGif = options.format.toUpperCase() == 'GIF';

      // Check for valid audio clips to mix
      final List<({AudioClip clip, double trackVolume})> activeClipsWithVol = [];
      if (!isGif && !isTimeLapse && audioState != null) {
        for (final track in audioState.tracks) {
          if (!audioState.isTrackActive(track)) continue;
          for (final clip in track.clips) {
            if (clip.isMuted || clip.filePath.isEmpty) continue;
            final file = File(clip.filePath);
            if (file.existsSync()) {
              activeClipsWithVol.add((clip: clip, trackVolume: track.volume));
            }
          }
        }
      }

      final List<String> args;
      if (isGif) {
        final String gifFilter = options.transparentBackground
            ? 'fps=$fps,split[s0][s1];[s0]palettegen=reserve_transparent=1[p];[s1][p]paletteuse=alpha_threshold=128'
            : 'fps=$fps,split[s0][s1];[s0]palettegen[p];[s1][p]paletteuse';

        args = [
          '-y',
          '-framerate', '$fps',
          '-i', inputPattern,
          '-vf', gifFilter,
          outputFilePath,
        ];
      } else if (activeClipsWithVol.isNotEmpty) {
        // Multi-track audio mixing with trimming, volume scaling, fade-in/out, and delay sync
        final List<String> audioInputs = [];
        for (final item in activeClipsWithVol) {
          audioInputs.addAll(['-i', item.clip.filePath]);
        }

        final String audioFilter = buildAudioFilterComplex(activeClipsWithVol)!;

        args = [
          '-y',
          '-framerate', '$encodeFps',
          '-i', inputPattern,
          ...audioInputs,
          '-filter_complex', audioFilter,
          '-map', '0:v',
          '-map', '[aout]',
          '-c:v', 'libx264',
          '-c:a', 'aac',
          '-b:a', '192k',
          '-ar', '48000',
          '-ac', '2',
          '-pix_fmt', 'yuv420p',
          '-preset', 'ultrafast',
          '-shortest',
          outputFilePath,
        ];
      } else {
        args = [
          '-y',
          '-framerate', '$encodeFps',
          '-i', inputPattern,
          '-c:v', 'libx264',
          '-pix_fmt', 'yuv420p',
          '-preset', 'ultrafast',
          '-vf', 'pad=ceil(iw/2)*2:ceil(ih/2)*2',
          outputFilePath,
        ];
      }

      final Completer<bool> ffmpegCompleter = Completer<bool>();

      await FFmpegKit.executeWithArgumentsAsync(
        args,
        (session) async {
          final returnCode = await session.getReturnCode();
          if (ReturnCode.isSuccess(returnCode)) {
            ffmpegCompleter.complete(true);
          } else {
            final failLogs = await session.getAllLogsAsString();
            debugPrint('FFmpeg primary attempt failed logs: $failLogs');
            
            if (isGif) {
              debugPrint('Retrying GIF export with standard filter...');
              final fallbackArgs = [
                '-y',
                '-framerate', '$fps',
                '-i', inputPattern,
                '-vf', 'fps=$fps',
                outputFilePath,
              ];
              
              await FFmpegKit.executeWithArgumentsAsync(
                fallbackArgs,
                (retrySession) async {
                  final retryCode = await retrySession.getReturnCode();
                  if (ReturnCode.isSuccess(retryCode)) {
                    ffmpegCompleter.complete(true);
                  } else {
                    final retryLogs = await retrySession.getAllLogsAsString();
                    debugPrint('FFmpeg fallback failed logs: $retryLogs');
                    ffmpegCompleter.complete(false);
                  }
                },
              );
            } else {
              ffmpegCompleter.complete(false);
            }
          }
        },
        null,
        (statistics) {
          final int frameNumber = statistics.getVideoFrameNumber();
          if (frameNumber > 0 && renderCount > 0) {
            final double encodingProgress = (frameNumber / renderCount).clamp(0.0, 1.0);
            final double overall = 0.55 + (0.45 * encodingProgress);
            onProgress(overall.clamp(0.0, 0.99), 'Encoding ${options.format}...');
          }
        },
      );

      final bool success = await ffmpegCompleter.future;

      if (!success) {
        throw Exception('Failed to encode ${options.format} with FFmpeg.');
      }

      onProgress(1.0, 'Complete!');
      return outputFilePath;
    } finally {
      // Clean up temporary frame images
      try {
        if (await framesDir.exists()) {
          await framesDir.delete(recursive: true);
        }
      } catch (e) {
        debugPrint('Failed to delete temp frames: $e');
      }
    }
  }

  /// Renders a single frame (background + visible layers, no guide layers,
  /// no watermark) to PNG bytes. The long side is [longSide] px and the
  /// project's aspect ratio is kept. Used by "Save frame as image".
  static Future<Uint8List> renderFramePng({
    required DrawingController controller,
    required CanvasBackground globalBackground,
    double longSide = 1080,
  }) async {
    CanvasBackground bg = globalBackground;
    ui.Image? decodedBg;
    if (bg.image == null && bg.imagePath != null) {
      try {
        final file = File(bg.imagePath!);
        if (await file.exists()) {
          final codec = await ui.instantiateImageCodec(await file.readAsBytes());
          decodedBg = (await codec.getNextFrame()).image;
          bg = bg.copyWith(image: decodedBg);
        }
      } catch (e) {
        debugPrint('Failed to decode frame background image: $e');
      }
    }
    final Size src = controller.drawConfig.value.size ?? Size(longSide, longSide);
    final double w = src.width > 0 ? src.width : longSide;
    final double h = src.height > 0 ? src.height : longSide;
    final double k = longSide / (w > h ? w : h);
    // Even pixel sizes keep encoders and galleries happy.
    final Size target = Size(
      ((w * k) / 2).round() * 2.0,
      ((h * k) / 2).round() * 2.0,
    );
    try {
      return await _renderCanvasToPng(
        controller: controller,
        targetSize: target,
        background: bg,
        transparentBackground: false,
        includeWatermark: false,
      );
    } finally {
      decodedBg?.dispose();
    }
  }

  static Future<Uint8List> _renderCanvasToPng({
    required DrawingController controller,
    List<LayerData>? layersOverride,
    required Size targetSize,
    required CanvasBackground background,
    required bool transparentBackground,
    required bool includeWatermark,
  }) async {
    final List<ImageContent> temporarilyLoaded = [];
    Future<void> prepareContentImages(PaintContent content) async {
      if (content is ImageContent) {
        if (content.image == null && content.imageUrl != null && content.imageUrl!.isNotEmpty) {
          await content.prepareExport();
          if (content.image != null) {
            temporarilyLoaded.add(content);
          }
        }
      } else if (content is ShapeStickerContent) {
        await prepareContentImages(content.child);
      } else if (content is OffsetContent) {
        await prepareContentImages(content.child);
      } else if (content is ClippedContent) {
        await prepareContentImages(content.child);
      } else if (content is GroupContent) {
        for (final child in content.children) {
          await prepareContentImages(child);
        }
      } else if (content is ClippedHistoryContent) {
        for (final child in content.history) {
          await prepareContentImages(child);
        }
      }
    }

    final List<LayerData> layers = layersOverride ?? controller.layers;
    try {
      for (final layer in layers) {
        if (!layer.isVisible || layer.isGuide || layer.name == 'Stencil Guide') continue;
        final effective = layer.getEffectiveHistory();
        for (final item in effective) {
          await prepareContentImages(item);
        }
      }

      final Size sourceSize = controller.drawConfig.value.size ?? targetSize;
      final ui.PictureRecorder recorder = ui.PictureRecorder();
      final Canvas canvas = Canvas(recorder, Offset.zero & targetSize);

      final double scaleX = targetSize.width / (sourceSize.width > 0 ? sourceSize.width : targetSize.width);
      final double scaleY = targetSize.height / (sourceSize.height > 0 ? sourceSize.height : targetSize.height);

      canvas.save();
      canvas.scale(scaleX, scaleY);

      // 1. Draw Background
      if (!transparentBackground) {
        final Color bgColor = PatternBackgroundHelper.getBaseColor(background.pattern, background.color);
        final Paint bgPaint = Paint()..color = bgColor;
        canvas.drawRect(Offset.zero & sourceSize, bgPaint);

        if (background.image != null) {
          paintImage(
            canvas: canvas,
            rect: Offset.zero & sourceSize,
            image: background.image!,
            fit: BoxFit.cover,
            opacity: background.imageOpacity.clamp(0.0, 1.0),
          );
        }

        if (background.pattern != null && background.pattern != 'none') {
          final painter = PreviewPatternPainter(background.pattern!);
          painter.paint(canvas, sourceSize);
        }
      }

      // 2. Draw Layers
      canvas.saveLayer(Offset.zero & sourceSize, Paint());
      compositeLayers(
        canvas,
        Offset.zero & sourceSize,
        layers,
        skip: (layer) => layer.isGuide || layer.name == 'Stencil Guide',
        drawContent: (c, layer) => layer.drawHistory(c, sourceSize, false),
      );
      canvas.restore(); // restore layer stack

      // 3. Draw Watermark if enabled
      if (includeWatermark) {
        _drawWatermark(canvas, sourceSize);
      }

      canvas.restore(); // restore scale

      final ui.Picture picture = recorder.endRecording();
      final ui.Image img = await picture.toImage(targetSize.width.toInt(), targetSize.height.toInt());
      final ByteData? byteData = await img.toByteData(format: ui.ImageByteFormat.png);
      picture.dispose();
      img.dispose();
      return byteData!.buffer.asUint8List();
    } finally {
      for (final temp in temporarilyLoaded) {
        temp.image?.dispose();
        temp.image = null;
      }
    }
  }

  /// Video frame rate of a time-lapse.
  static const int timeLapseFps = 24;

  /// Rough cap on drawing-progress images in one time-lapse.
  static const int timeLapseBudget = 900;

  /// Splits a frame's drawing into at most [maxSamples] steps. [counts] is the
  /// number of history steps per layer; layers are revealed bottom to top.
  /// Each result is the step index per layer; the last one is [counts].
  static List<List<int>> timeLapseLayerSteps(List<int> counts, int maxSamples) {
    final int total = counts.fold(0, (int a, int b) => a + b);
    if (total <= 0) return <List<int>>[List<int>.of(counts)];
    final int samples = maxSamples.clamp(1, total);
    final List<List<int>> out = <List<int>>[];
    for (int j = 1; j <= samples; j++) {
      int left = (total * j / samples).ceil();
      final List<int> step = <int>[];
      for (final int c in counts) {
        final int take = left < c ? left : c;
        step.add(take);
        left -= take;
      }
      out.add(step);
    }
    return out;
  }

  static bool _timeLapseCounts(LayerData l) =>
      l.isVisible && !l.isGuide && l.name != 'Stencil Guide';

  /// Images for a time-lapse: a blank start, each frame drawn step by step and
  /// held briefly, then the finished animation played once at [fps].
  static List<TimeLapseJob> buildTimeLapseJobs(
    List<DrawingController> canvases,
    int fps, {
    int budget = timeLapseBudget,
  }) {
    final List<TimeLapseJob> jobs = <TimeLapseJob>[];
    if (canvases.isEmpty) return jobs;
    final int perFrame = (budget ~/ canvases.length).clamp(2, 60);
    final int hold = canvases.length > 60 ? 1 : 6;

    List<LayerData> cut(DrawingController c, List<int> steps) {
      int k = 0;
      return <LayerData>[
        for (final LayerData l in c.layers)
          _timeLapseCounts(l)
              ? l.copyWith(history: l.history, currentIndex: steps[k++])
              : l,
      ];
    }

    for (int f = 0; f < canvases.length; f++) {
      final DrawingController c = canvases[f];
      final List<int> counts = <int>[
        for (final LayerData l in c.layers)
          if (_timeLapseCounts(l)) l.currentIndex.clamp(0, l.history.length),
      ];
      if (f == 0) jobs.add(TimeLapseJob(c, cut(c, List<int>.filled(counts.length, 0))));
      for (final List<int> steps in timeLapseLayerSteps(counts, perFrame)) {
        jobs.add(TimeLapseJob(c, cut(c, steps)));
      }
      for (int h = 1; h < hold; h++) {
        jobs.add(TimeLapseJob(c));
      }
    }
    final int repeat = (timeLapseFps / (fps > 0 ? fps : 12)).round().clamp(1, timeLapseFps);
    for (final DrawingController c in canvases) {
      for (int r = 0; r < repeat; r++) {
        jobs.add(TimeLapseJob(c));
      }
    }
    return jobs;
  }

  static void _drawWatermark(Canvas canvas, Size canvasSize) {
    const String text = 'Clipax';
    const double fontSize = 15.0;

    final TextPainter textPainter = TextPainter(
      text: const TextSpan(
        children: [
          TextSpan(
            text: text,
            style: TextStyle(
              color: Colors.white,
              fontSize: fontSize,
              fontWeight: FontWeight.bold,
              letterSpacing: 0.5,
            ),
          ),
          TextSpan(
            text: ' •',
            style: TextStyle(
              color: Color(0xFFFF9318),
              fontSize: fontSize,
              fontWeight: FontWeight.bold,
            ),
          ),
        ],
      ),
      textDirection: TextDirection.ltr,
    );

    textPainter.layout();

    final double margin = 16.0;
    final Offset position = Offset(margin, canvasSize.height - textPainter.height - margin);

    // Draw dark rounded pill badge behind watermark
    final RRect bgRRect = RRect.fromRectAndRadius(
      Rect.fromLTWH(
        position.dx - 8,
        position.dy - 4,
        textPainter.width + 16,
        textPainter.height + 8,
      ),
      const Radius.circular(10),
    );

    final Paint bgPaint = Paint()..color = const Color(0xFF1E1B24).withValues(alpha: 0.65);
    canvas.drawRRect(bgRRect, bgPaint);

    textPainter.paint(canvas, position);
  }

  /// Builds the FFmpeg filter_complex string for multi-track audio mixing with trimming, volume, fade, and delay synchronization.
  static String? buildAudioFilterComplex(List<({AudioClip clip, double trackVolume})> activeClipsWithVol) {
    if (activeClipsWithVol.isEmpty) return null;
    final List<String> filterChains = [];

    for (int idx = 0; idx < activeClipsWithVol.length; idx++) {
      final item = activeClipsWithVol[idx];
      final clip = item.clip;
      final double trackVol = item.trackVolume;
      final double effVolume = (clip.volume * trackVol).clamp(0.0, 2.0);

      final double trimStartSec = (clip.trimStartMs / 1000.0).clamp(0.0, clip.durationMs / 1000.0);
      final double trimEndSec = (clip.trimEndMs / 1000.0).clamp(trimStartSec + 0.05, clip.durationMs / 1000.0);
      final double trimmedDurSec = (trimEndSec - trimStartSec).clamp(0.05, 3600.0);
      final int delayMs = clip.startOffsetMs.clamp(0, 3600000);

      final List<String> nodeFilters = [
        'atrim=start=${trimStartSec.toStringAsFixed(3)}:end=${trimEndSec.toStringAsFixed(3)}',
        'asetpts=PTS-STARTPTS',
      ];

      if (effVolume != 1.0) {
        nodeFilters.add('volume=${effVolume.toStringAsFixed(2)}');
      }

      if (clip.fadeInMs > 0) {
        final double fadeInSec = (clip.fadeInMs / 1000.0).clamp(0.01, trimmedDurSec);
        nodeFilters.add('afade=t=in:st=0:d=${fadeInSec.toStringAsFixed(3)}');
      }

      if (clip.fadeOutMs > 0) {
        final double fadeOutSec = (clip.fadeOutMs / 1000.0).clamp(0.01, trimmedDurSec);
        final double fadeStartSec = (trimmedDurSec - fadeOutSec).clamp(0.0, trimmedDurSec);
        nodeFilters.add('afade=t=out:st=${fadeStartSec.toStringAsFixed(3)}:d=${fadeOutSec.toStringAsFixed(3)}');
      }

      nodeFilters.add('adelay=$delayMs|$delayMs');
      nodeFilters.add('aresample=48000');
      nodeFilters.add('aformat=sample_fmts=fltp:sample_rates=48000:channel_layouts=stereo');

      filterChains.add('[${idx + 1}:a]${nodeFilters.join(',')}[a$idx]');
    }

    if (activeClipsWithVol.length == 1) {
      return '${filterChains.first};[a0]anull[aout]';
    } else {
      final String mixInputs = List.generate(activeClipsWithVol.length, (i) => '[a$i]').join('');
      return '${filterChains.join(';')};${mixInputs}amix=inputs=${activeClipsWithVol.length}:dropout_transition=0:normalize=0[aout]';
    }
  }

  /// Moves rendered `frame_XXXX.png` files from [framesDir] into a folder in
  /// [exportDir] and zips them (stored, PNG is already compressed) on a
  /// background isolate. Returns the zip path; the unzipped frames stay next
  /// to it in `<zip path without .zip>/` so they can be saved to the gallery.
  static Future<String> packPngSequence({
    required Directory framesDir,
    required Directory exportDir,
    required String movieName,
  }) async {
    final String base = '${exportDir.path}/${pngSequenceBaseName(movieName)}';
    final Directory outDir = Directory(base);
    if (await outDir.exists()) await outDir.delete(recursive: true);
    await outDir.create(recursive: true);

    final frames = framesDir
        .listSync()
        .whereType<File>()
        .where((f) => f.path.toLowerCase().endsWith('.png'))
        .toList()
      ..sort((a, b) => a.path.compareTo(b.path));
    if (frames.isEmpty) throw Exception('No frames to export.');
    for (final f in frames) {
      final name = f.uri.pathSegments.last;
      try {
        await f.rename('${outDir.path}/$name');
      } on FileSystemException {
        await f.copy('${outDir.path}/$name');
      }
    }

    final String zipPath = '$base.zip';
    final String dirPath = outDir.path;
    await Isolate.run(() async {
      final encoder = ZipFileEncoder();
      await encoder.zipDirectory(
        Directory(dirPath),
        filename: zipPath,
        level: ZipFileEncoder.store,
      );
    });
    return zipPath;
  }

  /// File-system safe `<name>_frames_<stamp>` used for PNG sequence exports.
  static String pngSequenceBaseName(String movieName, {DateTime? now}) {
    String safe = movieName
        .replaceAll(RegExp(r'[^\w\s\.-]'), '_')
        .trim()
        .replaceAll(RegExp(r'\s+'), '_');
    if (safe.isEmpty || safe.replaceAll('.', '').isEmpty) safe = 'Clipax_Animation';
    final String stamp = (now ?? DateTime.now()).millisecondsSinceEpoch.toString().substring(7);
    return '${safe}_frames_$stamp';
  }

  /// Frame images of a PNG-sequence export (the folder next to its zip).
  static List<File> pngSequenceFrames(String zipPath) {
    if (!zipPath.toLowerCase().endsWith('.zip')) return const [];
    final dir = Directory(zipPath.substring(0, zipPath.length - 4));
    if (!dir.existsSync()) return const [];
    return dir
        .listSync()
        .whereType<File>()
        .where((f) => f.path.toLowerCase().endsWith('.png'))
        .toList()
      ..sort((a, b) => a.path.compareTo(b.path));
  }

  static Future<Directory> _getExportDirectory() async {
    return AppPathProvider.getSafeExportDirectory();
  }
}
