import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import 'drawing_controller.dart';
import '../../core/services/stylus_prefs.dart';
import '../paint_contents.dart';
import 'helper/layer_compositor.dart';
import 'paint_contents/layer_data.dart'
    show LayerData, drawContentHonoringAlphaLock, isAlphaLockedContent;

/// 绘图板组件
///
/// 负责处理用户触摸交互并将绘制请求传递给DrawingController
/// 内置手掌拒绝功能，支持实时绘制和历史记录分层渲染
///
/// Painter Widget
///
/// Handles user touch interactions and passes drawing requests to DrawingController
/// Built-in palm rejection, supports real-time drawing and layered rendering of history
class Painter extends StatefulWidget {
  const Painter({
    super.key,
    required this.drawingController,
    this.clipBehavior = Clip.antiAlias,
    this.onPointerDown,
    this.onPointerMove,
    this.onPointerUp,
    this.enablePalmRejection = false,
    this.isDrawingEnabled = true,
    this.isOnionEnabled = false,
    this.onionColorMode = false,
    this.onionLoop = false,
    this.onionBefore = 1,
    this.onionAfter = 0,
    this.onionOpacity = 0.4,
    this.onionSkip = 0,
    this.allControllers,
    this.currentIndex = 0,
  });

  /// 绘制控制器
  ///
  /// Drawing controller
  final DrawingController drawingController;

  /// 手指按下回调
  ///
  /// Callback when pointer is pressed down
  final void Function(PointerDownEvent pde)? onPointerDown;

  /// 手指移动回调
  ///
  /// Callback when pointer is moving
  final void Function(PointerMoveEvent pme)? onPointerMove;

  /// 手指抬起回调
  ///
  /// Callback when pointer is released
  final void Function(PointerUpEvent pue)? onPointerUp;

  /// 边缘裁剪方式
  ///
  /// Clip behavior
  final Clip clipBehavior;

  /// 启用手掌拒绝功能，防止手掌误触
  ///
  /// Enable palm rejection to prevent accidental palm touches
  final bool enablePalmRejection;

  /// 是否允许绘制
  ///
  /// Whether drawing is enabled
  final bool isDrawingEnabled;

  final bool isOnionEnabled;
  final bool onionColorMode;
  final bool onionLoop;
  final int onionBefore;
  final int onionAfter;
  final double onionOpacity;
  final int onionSkip;
  final List<DrawingController>? allControllers;
  final int currentIndex;

  @override
  State<Painter> createState() => _PainterState();
}

class _PainterState extends State<Painter> {
  /// Active pointers on the painter surface
  final Set<int> _activePointers = <int>{};

  /// 最近一次触摸的时间戳，用于手掌拒绝检测
  ///
  /// Timestamp of the last touch, used for palm rejection detection
  DateTime? _lastTouchTime;

  /// 处理手指按下事件
  ///
  /// Handle pointer down event
  void _onPointerDown(PointerDownEvent pde) {
    // Stylus-only: fingers never draw and never cancel a pen stroke.
    if (StylusPrefs.ignoresForDrawing(pde)) return;
    _activePointers.add(pde.pointer);

    if (_activePointers.length >= 2 ||
        !widget.drawingController.couldStartDraw) {
      if (widget.drawingController.hasPaintingContent) {
        widget.drawingController.cancelDraw();
      }
      return;
    }

    if (widget.isDrawingEnabled) {
      // 手掌拒绝检测
      if (widget.enablePalmRejection &&
          StylusPrefs.palmRejection.value &&
          !StylusPrefs.isStylus(pde)) {
        // 检测触摸面积过大（可能是手掌）
        // size 值通常在 0-20 之间，手掌通常 > 15
        if (pde.size > 15.0) {
          _activePointers.remove(pde.pointer);
          return;
        }

        // 检测是否在短时间内有多个触摸点（可能是手掌和手指同时触摸）
        final DateTime now = DateTime.now();
        if (_lastTouchTime != null) {
          final Duration difference = now.difference(_lastTouchTime!);
          if (difference.inMilliseconds < 100) {
            // 100ms 内有多次触摸，可能是手掌，拒绝
            _activePointers.remove(pde.pointer);
            return;
          }
        }
        _lastTouchTime = now;
      }

      if (StylusPrefs.wantsEraser(pde)) {
        widget.drawingController.startDrawWithTool(
          Eraser(),
          pde.localPosition,
          pde.pressure,
          pde.timeStamp,
        );
      } else {
        widget.drawingController.startDraw(
          pde.localPosition,
          pde.pressure,
          pde.timeStamp,
        );
      }
    }

    widget.onPointerDown?.call(pde);
  }

  /// 处理手指移动事件
  ///
  /// Handle pointer move event
  void _onPointerMove(PointerMoveEvent pme) {
    // Pointers that were ignored or palm-rejected never move the stroke.
    if (!_activePointers.contains(pme.pointer)) return;
    if (_activePointers.length >= 2 || !widget.drawingController.couldDrawing) {
      if (widget.drawingController.hasPaintingContent) {
        widget.drawingController.cancelDraw();
      }
      return;
    }

    if (widget.drawingController.hasPaintingContent) {
      widget.drawingController.drawing(
        pme.localPosition,
        pme.pressure,
        pme.timeStamp,
      );
    }
    widget.onPointerMove?.call(pme);
  }

  /// 处理手指抬起事件
  ///
  /// Handle pointer up event
  void _onPointerUp(PointerUpEvent pue) {
    // An ignored / palm-rejected pointer lifting must not end another stroke.
    if (!_activePointers.remove(pue.pointer)) return;

    if (widget.drawingController.hasPaintingContent) {
      if (widget.drawingController.isNavigating ||
          widget.drawingController.isZooming ||
          widget.drawingController.isPanning) {
        widget.drawingController.cancelDraw();
        return;
      }

      if (!widget.drawingController.isDrawingValidContent ||
          widget.drawingController.startPoint == pue.localPosition) {
        widget.drawingController.drawing(
          pue.localPosition,
          pue.pressure,
          pue.timeStamp,
        );
      }

      widget.drawingController.endDraw();
    }
    widget.onPointerUp?.call(pue);
  }

  /// 处理手指取消事件
  ///
  /// Handle pointer cancel event
  void _onPointerCancel(PointerCancelEvent pce) {
    if (!_activePointers.remove(pce.pointer)) return;
    if (widget.drawingController.hasPaintingContent) {
      widget.drawingController.cancelDraw();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Listener(
      onPointerDown: _onPointerDown,
      onPointerMove: _onPointerMove,
      onPointerUp: _onPointerUp,
      onPointerCancel: _onPointerCancel,
      behavior: HitTestBehavior.opaque,
      child: ClipRect(
        clipBehavior: widget.clipBehavior,
        child: RepaintBoundary(
          child: CustomPaint(
            isComplex: true,
            painter: _DeepPainter(
              controller: widget.drawingController,
              isOnionEnabled: widget.isOnionEnabled,
              onionColorMode: widget.onionColorMode,
              onionLoop: widget.onionLoop,
              onionBefore: widget.onionBefore,
              onionAfter: widget.onionAfter,
              onionOpacity: widget.onionOpacity,
              onionSkip: widget.onionSkip,
              allControllers: widget.allControllers,
              currentIndex: widget.currentIndex,
            ),
            child: RepaintBoundary(
              child: CustomPaint(
                isComplex: true,
                painter: _UpPainter(controller: widget.drawingController),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 表层画板绘制器
///
/// 负责绘制当前正在进行的实时绘制内容
/// 对于橡皮擦模式，还会显示底层内容叠加橡皮擦效果
///
/// Surface Layer Painter
///
/// Responsible for drawing the current real-time drawing content
/// For eraser mode, also displays the base content with eraser effect applied
class _UpPainter extends CustomPainter {
  _UpPainter({required this.controller}) : super(repaint: controller.painter);

  final DrawingController controller;

  @override
  void paint(Canvas canvas, Size size) {
    if (!controller.hasPaintingContent) {
      return;
    }

    final ({int top, int base})? liveGroup = controller.liveStrokeSplit;
    if (liveGroup != null) {
      _paintLiveClipGroup(canvas, size, liveGroup);
      return;
    }

    final PaintContent? activeDrawing = controller.drawingContent;
    final bool isSmudgeActive = activeDrawing is SmudgeContent;
    final bool isBlurActive = activeDrawing is BlurContent;
    final bool isRasterModifierActive = isSmudgeActive || isBlurActive;
    final bool isModifierActive =
        controller.eraserContent != null ||
        isRasterModifierActive ||
        controller.isAlphaLockStrokeActive;

    if (isRasterModifierActive) {
      // 涂抹/模糊模式：SmudgeContent / BlurContent 已持有完整的修改后图层像素，直接渲染无需叠加未修改历史
      final activeLayer = controller.activeLayer.value;
      if (activeLayer == null || !activeLayer.isVisible) return;

      canvas.saveLayer(
        Offset.zero & size,
        Paint()
          ..blendMode = activeLayer.blendMode
          ..color = Colors.white.withValues(alpha: activeLayer.opacity),
      );

      if (isSmudgeActive) {
        final SmudgeContent smudge = activeDrawing;
        if (smudge.liveImage != null || smudge.image != null) {
          smudge.draw(canvas, size, false);
        } else {
          // Fallback: draw history until live image is ready
          controller.drawLayerCached(canvas, size, activeLayer, false);
        }
      } else if (isBlurActive) {
        final BlurContent blur = activeDrawing;
        if (blur.liveImage != null || blur.image != null) {
          blur.draw(canvas, size, false);
        } else {
          // Fallback: draw history until live image is ready
          controller.drawLayerCached(canvas, size, activeLayer, false);
        }
      }

      canvas.restore();
    } else if (isModifierActive) {
      // 橡皮擦模式：绘制活跃图层历史 + 叠加修改效果
      final activeLayer = controller.activeLayer.value;
      if (activeLayer == null || !activeLayer.isVisible) return;

      canvas.saveLayer(
        Offset.zero & size,
        Paint()
          ..blendMode = activeLayer.blendMode
          ..color = Colors.white.withValues(alpha: activeLayer.opacity),
      );

      controller.drawLayerCached(canvas, size, activeLayer, false);

      if (controller.eraserContent != null) {
        controller.eraserContent?.draw(canvas, size, false);
      } else if (activeDrawing != null) {
        drawContentHonoringAlphaLock(activeDrawing, canvas, size, false);
      }

      canvas.restore();
    } else {
      final activeLayer = controller.activeLayer.value;
      final PaintContent activePaintContent = controller.drawingContent!;
      if (activeLayer != null &&
          (activeLayer.opacity < 1.0 ||
              activeLayer.blendMode != BlendMode.srcOver)) {
        canvas.saveLayer(
          Offset.zero & size,
          Paint()
            ..blendMode = activeLayer.blendMode
            ..color = Colors.white.withValues(alpha: activeLayer.opacity),
        );
        controller.drawActiveContentCached(canvas, size, activePaintContent);
        canvas.restore();
      } else {
        controller.drawActiveContentCached(canvas, size, activePaintContent);
      }
    }
  }

  /// Stroke on a layer in a clip group: draw the group (with the live
  /// stroke inside the active layer) and every layer above it, so the stroke
  /// is clipped and stays under the layers above while drawing.
  void _paintLiveClipGroup(
    Canvas canvas,
    Size size,
    ({int top, int base}) group,
  ) {
    final LayerData? activeLayer = controller.activeLayer.value;
    compositeLayers(
      canvas,
      Offset.zero & size,
      controller.layers,
      bottom: group.base,
      // Untouched layers above can skip their offscreen buffer when safe;
      // the live layer always gets one (eraser/alpha-lock need isolation).
      canDrawDirect: (layer) =>
          layer != activeLayer &&
          controller.canDrawLayerWithoutSaveLayer(layer, size),
      drawContent: (c, layer) {
        if (layer == activeLayer) {
          _drawActiveLayerLive(c, size, layer);
        } else {
          controller.drawLayerCached(c, size, layer, true);
        }
      },
    );
  }

  /// The active layer's pixels including the stroke in progress (no
  /// compositing; the caller isolates the layer).
  void _drawActiveLayerLive(Canvas canvas, Size size, LayerData layer) {
    final PaintContent? active = controller.drawingContent;
    if (active is SmudgeContent &&
        (active.liveImage != null || active.image != null)) {
      active.draw(canvas, size, false);
      return;
    }
    if (active is BlurContent &&
        (active.liveImage != null || active.image != null)) {
      active.draw(canvas, size, false);
      return;
    }
    controller.drawLayerCached(canvas, size, layer, false);
    if (controller.eraserContent != null) {
      controller.eraserContent!.draw(canvas, size, false);
    } else if (active != null &&
        active is! SmudgeContent &&
        active is! BlurContent) {
      if (isAlphaLockedContent(active)) {
        drawContentHonoringAlphaLock(active, canvas, size, false);
      } else {
        controller.drawActiveContentCached(canvas, size, active);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _UpPainter oldDelegate) {
    return true;
  }
}

/// 底层画板绘制器
///
/// 负责绘制所有历史记录内容，并生成缓存图片
/// 使用缓存机制优化性能，避免重复绘制
///
/// Deep Layer Painter
///
/// Responsible for drawing all historical content and generating cached images
/// Uses caching mechanism to optimize performance and avoid redundant drawing
class _DeepPainter extends CustomPainter {
  _DeepPainter({
    required this.controller,
    this.isOnionEnabled = false,
    this.onionColorMode = false,
    this.onionLoop = false,
    this.onionBefore = 1,
    this.onionAfter = 0,
    this.onionOpacity = 0.4,
    this.onionSkip = 0,
    this.allControllers,
    required this.currentIndex,
  }) : super(repaint: controller.realPainter);

  final DrawingController controller;
  final bool isOnionEnabled;
  final bool onionColorMode;
  final bool onionLoop;
  final int onionBefore;
  final int onionAfter;
  final double onionOpacity;
  final int onionSkip;
  final List<DrawingController>? allControllers;
  final int currentIndex;

  void _drawOnionSkins(Canvas canvas, Size size) {
    final N = allControllers!.length;
    if (N <= 1) return;

    // Distance between onion frames: 1 = every neighbour, 2 = every 2nd …
    final int step = onionSkip + 1;
    final double maxOpacity = onionOpacity;

    // Draw previous frames
    for (int k = onionBefore; k >= 1; k--) {
      int prevIndex = currentIndex - k * step;
      if (onionLoop) {
        prevIndex = (prevIndex + N) % N;
      }
      if (prevIndex >= 0 && prevIndex < N && prevIndex != currentIndex) {
        double opacity = maxOpacity * (1.0 - (k - 1) / onionBefore);
        opacity = opacity.clamp(0.05, maxOpacity);
        _drawFrameSkin(canvas, size, prevIndex, opacity, isPrevious: true);
      }
    }

    // Draw future frames
    for (int k = onionAfter; k >= 1; k--) {
      int nextIndex = currentIndex + k * step;
      if (onionLoop) {
        nextIndex = nextIndex % N;
      }
      if (nextIndex >= 0 && nextIndex < N && nextIndex != currentIndex) {
        double opacity = maxOpacity * (1.0 - (k - 1) / onionAfter);
        opacity = opacity.clamp(0.05, maxOpacity);
        _drawFrameSkin(canvas, size, nextIndex, opacity, isPrevious: false);
      }
    }
  }

  void _drawFrameSkin(
    Canvas canvas,
    Size size,
    int index,
    double opacity, {
    required bool isPrevious,
  }) {
    final frameController = allControllers![index];

    Paint? layerPaint;
    if (onionColorMode) {
      final Color tintColor = isPrevious ? Colors.red : Colors.green;
      layerPaint = Paint()
        ..colorFilter = ColorFilter.mode(
          tintColor.withOpacity(opacity),
          BlendMode.srcIn,
        );
    } else {
      layerPaint = Paint()..color = Colors.white.withOpacity(opacity);
    }

    canvas.saveLayer(Offset.zero & size, layerPaint);

    compositeLayers(
      canvas,
      Offset.zero & size,
      frameController.layers,
      skip: (layer) =>
          layer.name == 'Video Layer' || layer.id.startsWith('video_layer_'),
      // Use the frame's cached raster (one image) instead of replaying every
      // stroke. With Impeller this layer is re-rasterised on every frame
      // while the user draws, so replaying a detailed neighbour frame made
      // drawing lag (~17 fps vs ~41 fps on a Galaxy A10). drawLayerCached
      // falls back to drawHistory when no cache exists yet (and bakes one)
      // or when the layer has images still loading — same output either way.
      drawContent: (c, layer) =>
          frameController.drawLayerCached(c, size, layer, true),
    );

    canvas.restore();
  }

  @override
  void paint(Canvas canvas, Size size) {
    // 1. Draw Onion Skins if enabled
    if (isOnionEnabled && allControllers != null) {
      _drawOnionSkins(canvas, size);
    }

    final PaintContent? activeDrawing = controller.drawingContent;
    final bool isModifierActive =
        controller.eraserContent != null ||
        (activeDrawing is BlurContent || activeDrawing is SmudgeContent) ||
        controller.isAlphaLockStrokeActive;

    final activeLayer = controller.activeLayer.value;

    // Stroke inside a clip group: _UpPainter draws the group and every layer
    // above it; this painter only draws the layers below the group's base.
    final ({int top, int base})? liveGroup = controller.liveStrokeSplit;
    final int firstDrawn = liveGroup == null ? 0 : liveGroup.base + 1;
    final bool skipsLayers = isModifierActive || liveGroup != null;
    bool skippedHere(LayerData layer) =>
        liveGroup == null && isModifierActive && layer == activeLayer;

    int totalContents = 0;
    for (int i = firstDrawn; i < controller.layers.length; i++) {
      final layer = controller.layers[i];
      if (!layer.isVisible) continue;
      if (skippedHere(layer)) continue; // Skipped, rendered by _UpPainter
      totalContents += layer.currentIndex;
    }

    if (totalContents == 0 && !skipsLayers) {
      return;
    }

    final bool hasPendingImages = _hasPendingImages(controller);

    // 检查缓存是否有效：尺寸相同、历史索引相同且不为空（修改器激活或有未水合图片时跳过缓存）
    final bool cacheValid =
        !skipsLayers &&
        !hasPendingImages &&
        controller.lastRenderedSize == size &&
        controller.lastTotalIndex == controller.totalCurrentIndex &&
        controller.cachedPicture != null;

    if (cacheValid) {
      canvas.drawPicture(controller.cachedPicture!);
      return;
    }

    final ui.PictureRecorder recorder = ui.PictureRecorder();
    final Canvas recCanvas = Canvas(recorder, Offset.zero & size);

    bool needsRootSaveLayer = false;
    for (int i = firstDrawn; i < controller.layers.length; i++) {
      final layer = controller.layers[i];
      if (!layer.isVisible) continue;
      if (skippedHere(layer)) continue;
      if (!controller.canDrawLayerWithoutSaveLayer(layer, size)) {
        needsRootSaveLayer = true;
        break;
      }
    }

    if (needsRootSaveLayer) {
      recCanvas.saveLayer(Offset.zero & size, Paint());
    }

    compositeLayers(
      recCanvas,
      Offset.zero & size,
      controller.layers,
      top: firstDrawn,
      // 如果当前是修改器激活状态，活跃图层由 _UpPainter 独立渲染，避免与底层重复或造成透明镂空穿透
      skip: skippedHere,
      canDrawDirect: (layer) =>
          controller.canDrawLayerWithoutSaveLayer(layer, size),
      drawContent: (c, layer) =>
          controller.drawLayerCached(c, size, layer, true),
    );

    if (needsRootSaveLayer) {
      recCanvas.restore();
    }

    final ui.Picture picture = recorder.endRecording();

    final ui.Picture? oldPicture = controller.cachedPicture;
    if (!skipsLayers && !hasPendingImages) {
      // 更新缓存版本信息
      controller.lastRenderedSize = size;
      controller.lastTotalIndex = controller.totalCurrentIndex;
      controller.cachedPicture = picture;
      if (oldPicture != null && oldPicture != picture) {
        try {
          oldPicture.dispose();
        } catch (_) {}
      }
    } else {
      controller.lastRenderedSize = null;
      controller.lastTotalIndex = -1;
      controller.cachedPicture = null;
      if (oldPicture != null) {
        try {
          oldPicture.dispose();
        } catch (_) {}
      }
    }

    canvas.drawPicture(picture);
  }

  bool _hasPendingImages(DrawingController controller) {
    for (final layer in controller.layers) {
      if (!layer.isVisible) continue;
      for (final content in layer.history) {
        if (_isContentPendingImage(content)) return true;
      }
    }
    return false;
  }

  bool _isContentPendingImage(PaintContent content) {
    if (content is ImageContent) {
      return content.image == null &&
          content.imageUrl != null &&
          content.imageUrl!.isNotEmpty;
    } else if (content is FillContent) {
      return content.image == null &&
          content.cachedBase64Image != null &&
          content.cachedBase64Image!.isNotEmpty;
    } else if (content is ShapeStickerContent) {
      return _isContentPendingImage(content.child);
    } else if (content is OffsetContent) {
      return _isContentPendingImage(content.child);
    } else if (content is ClippedContent) {
      return _isContentPendingImage(content.child);
    } else if (content is GroupContent) {
      for (final child in content.children) {
        if (_isContentPendingImage(child)) return true;
      }
    } else if (content is ClippedHistoryContent) {
      for (final item in content.history) {
        if (_isContentPendingImage(item)) return true;
      }
    }
    return false;
  }

  @override
  bool shouldRepaint(covariant _DeepPainter oldDelegate) {
    return true;
  }
}
