import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../../core/constants/app_colors.dart';
import '../../../../core/localization/app_localizations.dart';
import '../../../../core/widgets/app_back_button.dart';
import '../../../../package_code/src/drawing_controller.dart';
import '../../../../package_code/src/paint_contents/image.dart';
import '../../../../package_code/src/paint_contents/fill.dart';
import '../../../../package_code/src/paint_contents/paint_content.dart';
import '../../../../package_code/src/paint_contents/shape_sticker.dart';
import '../../../../package_code/src/paint_contents/group.dart';
import '../../../../package_code/src/paint_contents/clipped.dart';
import '../controllers/editor_controller.dart';
import '../../../audio/domain/models/audio_project_state.dart';
import '../../../audio/services/audio_playback_service.dart';
import '../../../projects/presentation/widgets/preview_pattern_painter.dart';
import '../../../../core/widgets/safe_thumbnail_widget.dart';

class AnimationPreviewScreen extends StatefulWidget {
  final List<DrawingController> canvases;
  final double? aspectRatio;
  final CanvasBackground globalBackground;
  final int initialFps;

  /// Project audio played in sync with the frames (null / empty = silent).
  final AudioProjectState? audioState;

  /// Whether preview sound starts muted (saved per project by the caller).
  final bool initialAudioMuted;
  final ValueChanged<bool>? onAudioMutedChanged;

  const AnimationPreviewScreen({
    super.key,
    required this.canvases,
    required this.aspectRatio,
    required this.globalBackground,
    required this.initialFps,
    this.audioState,
    this.initialAudioMuted = false,
    this.onAudioMutedChanged,
  });

  @override
  State<AnimationPreviewScreen> createState() => _AnimationPreviewScreenState();
}

class _AnimationPreviewScreenState extends State<AnimationPreviewScreen>
    with WidgetsBindingObserver {
  late int _fps;
  late PageController _fpsPageController;
  Timer? _playbackTimer;
  int _currentFrameIndex = 0;

  /// True once pre-warm finished and playback was started at least once.
  bool _playbackReady = false;

  /// True while the app is not visible. The playback timer (up to 30 ticks/s,
  /// each able to start frame decodes/evictions) kept running in the
  /// background and caused "Input dispatching timed out" ANRs.
  bool _pausedForBackground = false;

  final Set<int> _loadingIndices = {};
  final Set<int> _activeLoadedIndices = {};

  // ---- Audio (sound plays in sync with the animation) ----
  AudioPlaybackService? _audio;
  late bool _audioMuted;
  bool _audioRestarting = false;

  bool get _hasAudio =>
      widget.audioState != null && widget.audioState!.isNotEmpty;

  /// Audio drives the frame clock when the project has sound and it's on.
  bool get _audioDriven => _hasAudio && !_audioMuted;

  int get _animationMs =>
      (widget.canvases.length * 1000 / (_fps <= 0 ? 1 : _fps)).round();

  int _frameStartMs(int index) => (index * 1000 / _fps).round();

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      if (_pausedForBackground) {
        _pausedForBackground = false;
        if (_playbackReady && mounted) {
          _requestFramePreload(_currentFrameIndex);
          _startPlayback();
        }
      }
    } else if (state == AppLifecycleState.hidden ||
        state == AppLifecycleState.paused ||
        state == AppLifecycleState.detached) {
      _pausedForBackground = true;
      _playbackTimer?.cancel();
      _playbackTimer = null;
      _audio?.stopAll();
    }
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _fps = widget.initialFps;
    _audioMuted = widget.initialAudioMuted;
    if (_hasAudio) {
      _audio = AudioPlaybackService();
      _audio!.prewarmState(widget.audioState!);
    }
    _fpsPageController = PageController(
      initialPage: _fps - 1,
      viewportFraction: 0.3,
    );
    _prewarmAndStart();
  }

  void _prewarmAndStart() async {
    if (widget.canvases.isEmpty) return;
    // Pre-warm the first 10 frames before playback starts
    final int prewarmCount = math.min(widget.canvases.length, 10);
    for (int i = 0; i < prewarmCount; i++) {
      await _prepareCanvasImages(widget.canvases[i]);
      _activeLoadedIndices.add(i);
    }
    if (mounted) {
      setState(() {});
      _playbackReady = true;
      _requestFramePreload(0);
      _startPlayback();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _playbackTimer?.cancel();
    _playbackTimer = null;
    final AudioPlaybackService? audio = _audio;
    _audio = null;
    if (audio != null) {
      audio.stopAll().whenComplete(audio.dispose);
    }
    _fpsPageController.dispose();
    _loadingIndices.clear();
    // Only evict frames that were temporarily loaded during preview (frames > 2)
    if (widget.canvases.length > 25) {
      for (final idx in _activeLoadedIndices) {
        if (idx > 2 && idx < widget.canvases.length) {
          _evictCanvasImages(widget.canvases[idx]);
        }
      }
    }
    _activeLoadedIndices.clear();
    super.dispose();
  }

  bool _isCanvasReady(DrawingController canvas) {
    for (final layer in canvas.layers) {
      if (!layer.isVisible || layer.isGuide || layer.name == 'Stencil Guide') {
        continue;
      }
      final effectiveHistory = layer.getEffectiveHistory();
      for (final item in effectiveHistory) {
        if (!_isContentReady(item)) {
          return false;
        }
      }
    }
    return true;
  }

  bool _isContentReady(PaintContent content) {
    if (content is ImageContent) {
      if (content.imageUrl != null &&
          content.imageUrl!.isNotEmpty &&
          content.image == null) {
        return false;
      }
    } else if (content is FillContent) {
      if (content.cachedBase64Image != null &&
          content.cachedBase64Image!.isNotEmpty &&
          content.image == null) {
        return false;
      }
    } else if (content is GroupContent) {
      for (final child in content.children) {
        if (!_isContentReady(child)) return false;
      }
    } else if (content is ClippedHistoryContent) {
      for (final item in content.history) {
        if (!_isContentReady(item)) return false;
      }
    } else if (content is ShapeStickerContent) {
      return _isContentReady(content.child);
    } else if (content is OffsetContent) {
      return _isContentReady(content.child);
    } else if (content is ClippedContent) {
      return _isContentReady(content.child);
    }
    return true;
  }

  Future<void> _prepareCanvasImages(DrawingController canvas) async {
    for (final layer in canvas.layers) {
      if (!layer.isVisible || layer.isGuide || layer.name == 'Stencil Guide') {
        continue;
      }
      final effectiveHistory = layer.getEffectiveHistory();
      for (final item in effectiveHistory) {
        await _prepareContentImages(item);
      }
    }
  }

  Future<void> _prepareContentImages(PaintContent content) async {
    if (content is ImageContent) {
      if (content.image == null &&
          content.imageUrl != null &&
          content.imageUrl!.isNotEmpty) {
        try {
          if (content.imageUrl!.startsWith('assets/')) {
            final ByteData data = await rootBundle.load(content.imageUrl!);
            final Uint8List bytes = data.buffer.asUint8List();
            final ui.Codec codec = await ui.instantiateImageCodec(
              bytes,
              targetWidth: 384,
            );
            final ui.FrameInfo fi = await codec.getNextFrame();
            content.image = fi.image;
          } else {
            final File file = File(content.imageUrl!);
            if (await file.exists()) {
              final Uint8List bytes = await file.readAsBytes();
              final ui.Codec codec = await ui.instantiateImageCodec(
                bytes,
                targetWidth: 384,
              );
              final ui.FrameInfo fi = await codec.getNextFrame();
              content.image = fi.image;
            }
          }
        } catch (e) {
          debugPrint('Error preparing preview image: $e');
        }
      }
    } else if (content is FillContent) {
      if (content.image == null &&
          content.cachedBase64Image != null &&
          content.cachedBase64Image!.isNotEmpty) {
        try {
          final Uint8List bytes = base64Decode(content.cachedBase64Image!);
          final ui.Codec codec = await ui.instantiateImageCodec(
            bytes,
            targetWidth: 384,
          );
          final ui.FrameInfo fi = await codec.getNextFrame();
          content.image = fi.image;
        } catch (e) {
          debugPrint('Error preparing preview fill image: $e');
        }
      }
    } else if (content is ShapeStickerContent) {
      await _prepareContentImages(content.child);
    } else if (content is OffsetContent) {
      await _prepareContentImages(content.child);
    } else if (content is ClippedContent) {
      await _prepareContentImages(content.child);
    } else if (content is GroupContent) {
      for (final child in content.children) {
        await _prepareContentImages(child);
      }
    } else if (content is ClippedHistoryContent) {
      for (final child in content.history) {
        await _prepareContentImages(child);
      }
    }
  }

  void _evictCanvasImages(DrawingController canvas) {
    for (final layer in canvas.layers) {
      for (final content in layer.history) {
        _evictContentImages(content);
      }
    }
  }

  void _evictContentImages(PaintContent content) {
    if (content is ImageContent &&
        content.imageUrl != null &&
        content.image != null) {
      final imgToDispose = content.image;
      content.image = null;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        try {
          imgToDispose?.dispose();
        } catch (_) {}
      });
    } else if (content is FillContent &&
        content.cachedBase64Image != null &&
        content.image != null) {
      final imgToDispose = content.image;
      content.image = null;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        try {
          imgToDispose?.dispose();
        } catch (_) {}
      });
    } else if (content is ShapeStickerContent) {
      _evictContentImages(content.child);
    } else if (content is OffsetContent) {
      _evictContentImages(content.child);
    } else if (content is ClippedContent) {
      _evictContentImages(content.child);
    } else if (content is GroupContent) {
      for (final child in content.children) {
        _evictContentImages(child);
      }
    } else if (content is ClippedHistoryContent) {
      for (final child in content.history) {
        _evictContentImages(child);
      }
    }
  }

  void _requestFramePreload(int centerIndex) {
    if (!mounted || widget.canvases.isEmpty) return;

    // 1. Sliding window eviction: evict frames trailing behind centerIndex by > 6 frames
    if (widget.canvases.length > 25) {
      final List<int> toEvict = [];
      for (final idx in _activeLoadedIndices) {
        if (idx <= 2) continue; // Keep initial editor frames in memory
        final int dist =
            (idx - centerIndex + widget.canvases.length) %
            widget.canvases.length;
        if (dist > 22 && dist < widget.canvases.length - 6) {
          toEvict.add(idx);
        }
      }
      for (final idx in toEvict) {
        _activeLoadedIndices.remove(idx);
        _evictCanvasImages(widget.canvases[idx]);
      }
    }

    // 2. Preload upcoming 20 frames with up to 4 parallel decodes:
    for (int step = 0; step <= 20; step++) {
      final int idx = (centerIndex + step) % widget.canvases.length;
      if (_isCanvasReady(widget.canvases[idx])) {
        _activeLoadedIndices.add(idx);
        continue;
      }
      if (_loadingIndices.contains(idx)) continue;
      if (_loadingIndices.length >= 4) break; // Maximum 4 parallel decodes

      _loadingIndices.add(idx);
      _prepareCanvasImages(widget.canvases[idx])
          .then((_) {
            _loadingIndices.remove(idx);
            _activeLoadedIndices.add(idx);
            if (mounted) {
              if (_currentFrameIndex == idx) {
                setState(() {});
              }
              // Continue feeding the preloading pipeline (not in background;
              // resume restarts it).
              if (!_pausedForBackground) {
                _requestFramePreload(_currentFrameIndex);
              }
            }
          })
          .catchError((_) {
            _loadingIndices.remove(idx);
          });
    }
  }

  void _startPlayback() {
    _playbackTimer?.cancel();
    _playbackTimer = null;
    if (widget.canvases.isEmpty) return;
    // Don't restart in the background (e.g. FPS changed just before leaving);
    // resume handles it.
    if (_pausedForBackground) return;

    if (_audioDriven) {
      _startAudioDriven(_currentFrameIndex);
      return;
    }
    _audio?.stopAll();

    final int intervalMs = (1000 / _fps).round();
    _playbackTimer = Timer.periodic(Duration(milliseconds: intervalMs), (
      timer,
    ) {
      if (!mounted) return;

      final nextIndex = (_currentFrameIndex + 1) % widget.canvases.length;
      _requestFramePreload(nextIndex);

      // Only advance if the next frame is ready. If decoding is in progress, hold the current frame
      // for 1 tick so the user never sees a blank white screen.
      if (_isCanvasReady(widget.canvases[nextIndex])) {
        setState(() {
          _currentFrameIndex = nextIndex;
        });
      }
    });
  }

  /// Plays the project audio from [fromFrame] and lets the audio clock pick
  /// the frame, so picture and sound never drift apart. If a frame isn't
  /// decoded yet the previous one stays on screen while the sound continues.
  void _startAudioDriven(int fromFrame) {
    final AudioPlaybackService? audio = _audio;
    final AudioProjectState? state = widget.audioState;
    if (audio == null || state == null || !mounted) return;
    final int animMs = _animationMs;
    if (animMs <= 0) return;
    final int startMs = _frameStartMs(fromFrame).clamp(0, animMs - 1);

    audio.playTracks(
      state: state,
      startMs: startMs,
      maxTimelineMs: animMs,
      onPositionUpdate: (int ms) {
        if (!mounted || _pausedForBackground || !_audioDriven) return;
        if (ms >= animMs) {
          _loopAudio();
          return;
        }
        final int target = (ms * _fps / 1000).floor().clamp(
          0,
          widget.canvases.length - 1,
        );
        _requestFramePreload(target);
        if (target != _currentFrameIndex &&
            _isCanvasReady(widget.canvases[target])) {
          setState(() => _currentFrameIndex = target);
        }
      },
      onPlaybackComplete: _loopAudio,
    );
  }

  /// Animation reached its end: restart frames and sound together.
  void _loopAudio() {
    if (_audioRestarting || !mounted || !_audioDriven) return;
    _audioRestarting = true;
    scheduleMicrotask(() {
      _audioRestarting = false;
      if (!mounted || _pausedForBackground || !_audioDriven) return;
      if (_currentFrameIndex != 0 && _isCanvasReady(widget.canvases[0])) {
        setState(() => _currentFrameIndex = 0);
      }
      _startAudioDriven(0);
    });
  }

  void _toggleAudioMuted() {
    HapticFeedback.selectionClick();
    setState(() => _audioMuted = !_audioMuted);
    widget.onAudioMutedChanged?.call(_audioMuted);
    _startPlayback();
  }

  void _stopAndGoBack() {
    _audio?.stopAll();
    Navigator.pop(context, _fps);
  }

  Widget _buildSoundToggle() {
    final bool on = !_audioMuted;
    return Padding(
      padding: const EdgeInsetsDirectional.only(end: 12),
      child: Center(
        child: Material(
          color: on
              ? ColorConstants.accent.withValues(alpha: 0.12)
              : const Color(0xFFF1F5F9),
          borderRadius: BorderRadius.circular(18),
          child: InkWell(
            key: const ValueKey('preview_sound_toggle'),
            borderRadius: BorderRadius.circular(18),
            onTap: _toggleAudioMuted,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    on ? Icons.volume_up_rounded : Icons.volume_off_rounded,
                    size: 18,
                    color: on ? ColorConstants.accent : const Color(0xFF64748B),
                  ),
                  const SizedBox(width: 5),
                  Text(
                    context.tr(on ? 'previewSoundOn' : 'previewSoundOff'),
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: on
                          ? ColorConstants.accent
                          : const Color(0xFF64748B),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFFAFAFA),
      appBar: AppBar(
        leading: AppBackButton(onPressed: _stopAndGoBack),
        title: Text(
          context.tr('previewAnimation'),
          style: const TextStyle(
            color: ColorConstants.darkText,
            fontWeight: FontWeight.bold,
            fontSize: 18,
          ),
        ),
        backgroundColor: ColorConstants.background,
        elevation: 0.5,
        actions: [if (_hasAudio) _buildSoundToggle()],
      ),
      body: SafeArea(
        child: Column(
          children: [
            const SizedBox(height: 24),
            // Custom Horizontal FPS Picker
            Center(
              child: Container(
                width: 260,
                height: 56,
                decoration: BoxDecoration(
                  color: const Color(0xFFF0F0F0),
                  borderRadius: BorderRadius.circular(28),
                ),
                child: PageView.builder(
                  controller: _fpsPageController,
                  onPageChanged: (index) {
                    setState(() {
                      _fps = index + 1;
                    });
                    _startPlayback();
                  },
                  itemCount: 30, // 1 to 30 FPS
                  itemBuilder: (context, index) {
                    final value = index + 1;
                    final isSelected = value == _fps;

                    return GestureDetector(
                      onTap: () {
                        _fpsPageController.animateToPage(
                          index,
                          duration: const Duration(milliseconds: 300),
                          curve: Curves.easeInOut,
                        );
                      },
                      child: Center(
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            vertical: 4,
                            horizontal: 8,
                          ),
                          decoration: isSelected
                              ? const BoxDecoration(
                                  border: Border(
                                    bottom: BorderSide(
                                      color: ColorConstants.darkText,
                                      width: 2,
                                    ),
                                  ),
                                )
                              : null,
                          child: Text(
                            '$value fps',
                            style: TextStyle(
                              fontSize: isSelected ? 18 : 14,
                              fontWeight: isSelected
                                  ? FontWeight.bold
                                  : FontWeight.normal,
                              color: isSelected
                                  ? ColorConstants.darkText
                                  : Colors.black38,
                            ),
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
            ),
            const SizedBox(height: 24),

            // Animation Canvas view
            Expanded(
              child: Center(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16.0),
                  child: widget.aspectRatio != null
                      ? AspectRatio(
                          aspectRatio: widget.aspectRatio!,
                          child: _buildPlayerCanvas(),
                        )
                      : _buildPlayerCanvas(),
                ),
              ),
            ),
            const SizedBox(height: 16),

            // Status message
            GestureDetector(
              onTap: _stopAndGoBack,
              child: Text(
                context.tr('tapOnScreenToStop'),
                style: TextStyle(
                  color: Colors.grey[500],
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
            const SizedBox(height: 32),
          ],
        ),
      ),
    );
  }

  Widget _buildPlayerCanvas() {
    if (widget.canvases.isEmpty) {
      return Container(
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: Colors.black12),
        ),
        child: Center(child: Text(context.tr('noFramesToAnimate'))),
      );
    }

    final activeController = widget.canvases[_currentFrameIndex];

    return GestureDetector(
      onTap: _stopAndGoBack,
      child: Container(
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: Colors.black12),
          boxShadow: const [
            BoxShadow(
              color: Colors.black12,
              blurRadius: 8,
              offset: Offset(0, 4),
            ),
          ],
        ),
        clipBehavior: Clip.antiAlias,
        child: Stack(
          fit: StackFit.expand,
          children: [
            // Shared Global Background
            Container(
              color: PatternBackgroundHelper.getBaseColor(
                widget.globalBackground.pattern,
                widget.globalBackground.color,
              ),
            ),
            if (widget.globalBackground.image != null)
              Positioned.fill(
                child: Opacity(
                  opacity: widget.globalBackground.imageOpacity,
                  child: SafeThumbnailWidget(
                    image: widget.globalBackground.image!,
                    fit: BoxFit.cover,
                  ),
                ),
              ),
            if (widget.globalBackground.pattern != null &&
                widget.globalBackground.pattern != 'none')
              Positioned.fill(
                child: CustomPaint(
                  painter: PreviewPatternPainter(
                    widget.globalBackground.pattern!,
                  ),
                ),
              ),

            // Canvas Vector & Image Paint Content
            Positioned.fill(
              child: CustomPaint(painter: FramePainter(activeController)),
            ),

            // Frame Indicator Badge
            Positioned(
              bottom: 12,
              left: 12,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: Colors.black54,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  context.tr('frameIndexLabel', {
                    'current': '${_currentFrameIndex + 1}',
                    'total': '${widget.canvases.length}',
                  }),
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class FramePainter extends CustomPainter {
  final DrawingController controller;
  const FramePainter(this.controller);

  @override
  void paint(Canvas canvas, Size size) {
    final Size originalSize =
        (controller.drawConfig.value.size != null &&
            !controller.drawConfig.value.size!.isEmpty)
        ? controller.drawConfig.value.size!
        : size;

    if (originalSize.isEmpty) return;

    final double scaleX = size.width / originalSize.width;
    final double scaleY = size.height / originalSize.height;

    canvas.save();
    canvas.scale(scaleX, scaleY);

    canvas.saveLayer(Offset.zero & originalSize, Paint());
    for (int i = controller.layers.length - 1; i >= 0; i--) {
      final layer = controller.layers[i];
      if (!layer.isVisible || layer.isGuide || layer.name == 'Stencil Guide')
        continue;

      canvas.saveLayer(
        Offset.zero & originalSize,
        Paint()
          ..blendMode = layer.blendMode
          ..color = Colors.white.withValues(
            alpha: layer.opacity.clamp(0.0, 1.0),
          ),
      );

      layer.drawHistory(canvas, originalSize, true);

      canvas.restore();
    }
    canvas.restore();
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant FramePainter oldDelegate) => true;
}
