import 'dart:math' as math;

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'helper/board_view_math.dart';
import '../../core/services/stylus_prefs.dart';
import 'drawing_controller.dart';

import '../paint_contents.dart';
import 'helper/ex_value_builder.dart';
import 'helper/get_size.dart';
import 'painter.dart';
import 'ruler/ruler_overlay.dart';
import '../../features/editor/presentation/widgets/grid_overlay.dart';

/// 画板组件
///
/// 提供交互式绘图功能的核心Widget，支持多种绘制内容（线条、形状等）
/// 内置缩放、旋转、平移等交互功能，支持多指手势画布变换与单指安全绘制
///
/// Drawing Board Widget
///
/// A core widget that provides interactive drawing functionality, supporting various
/// drawing content (lines, shapes, etc.). Built-in zoom, rotation, pan multi-touch interactions
/// with strict single-finger drawing safety and palm rejection.
class DrawingBoard extends StatefulWidget {
  const DrawingBoard({
    super.key,
    required this.background,
    required this.controller,
    this.onPointerDown,
    this.onPointerMove,
    this.onPointerUp,
    this.clipBehavior = Clip.antiAlias,
    this.boardClipBehavior = Clip.hardEdge,
    this.panAxis = PanAxis.free,
    this.boardBoundaryMargin,
    this.boardConstrained = false,
    this.maxScale = 20,
    this.minScale = 0.2,
    this.boardPanEnabled = true,
    this.boardScaleEnabled = true,
    this.boardRotateEnabled = true,
    this.boardScaleFactor = 200.0,
    this.onInteractionEnd,
    this.onInteractionStart,
    this.onInteractionUpdate,
    this.transformationController,
    this.alignment = Alignment.center,
    this.enablePalmRejection = false,
    this.foreground,
    this.isDrawingEnabled = true,
    this.onTwoFingerTap,
    this.indicatorTopInset = 0.0,
    this.isGridEnabled = false,
    this.gridOpacity = 0.25,
    this.gridVerticalSpacing = 80.0,
    this.gridHorizontalSpacing = 80.0,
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

  /// 画板背景控件
  final Widget background;

  /// 画板前景控件 (例如用于文字贴纸)
  final Widget? foreground;

  /// 画板控制器
  final DrawingController controller;

  /// 手指按下回调
  final void Function(PointerDownEvent pde)? onPointerDown;

  /// 手指移动回调
  final void Function(PointerMoveEvent pme)? onPointerMove;

  /// 手指抬起回调
  final void Function(PointerUpEvent pue)? onPointerUp;

  /// 边缘裁剪方式
  final Clip clipBehavior;

  /// 画板容器的裁剪方式
  final Clip boardClipBehavior;

  /// 画板平移轴向限制
  final PanAxis panAxis;

  /// 画板边界边距
  final EdgeInsets? boardBoundaryMargin;

  /// 是否限制画板尺寸
  final bool boardConstrained;

  /// 最大缩放比例
  final double maxScale;

  /// 最小缩放比例
  final double minScale;

  /// 缩放交互结束回调
  final void Function(ScaleEndDetails)? onInteractionEnd;

  /// 缩放交互开始回调
  final void Function(ScaleStartDetails)? onInteractionStart;

  /// 缩放交互更新回调
  final void Function(ScaleUpdateDetails)? onInteractionUpdate;

  /// 是否启用画板平移
  final bool boardPanEnabled;

  /// 是否启用画板缩放
  final bool boardScaleEnabled;

  /// 是否启用画板旋转
  final bool boardRotateEnabled;

  /// 画板缩放因子
  final double boardScaleFactor;

  /// 变换控制器
  final TransformationController? transformationController;

  /// 画板对齐方式
  final AlignmentGeometry alignment;

  /// 启用手掌拒绝功能
  final bool enablePalmRejection;

  /// 是否允许绘制
  final bool isDrawingEnabled;

  /// Called for a quick two-finger tap (both fingers down and up within
  /// [kTwoFingerTapMaxDuration], barely moving). Used for Undo, like
  /// Procreate/ibisPaint. Never fires during pinch-zoom or panning.
  final VoidCallback? onTwoFingerTap;

  /// Extra space above the rotation angle readout (a bar over the board).
  final double indicatorTopInset;

  static const Duration kTwoFingerTapMaxDuration = Duration(milliseconds: 300);
  static const double kTwoFingerTapMaxMove = 20.0;

  final bool isGridEnabled;
  final double gridOpacity;
  final double gridVerticalSpacing;
  final double gridHorizontalSpacing;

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
  State<DrawingBoard> createState() => _DrawingBoardState();

  /// 构建默认操作栏，包含笔刷粗细调节、撤销、重做、旋转、清空等功能
  static Widget buildDefaultActions(DrawingController controller) {
    return Material(
      color: Colors.white,
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        padding: EdgeInsets.zero,
        child: ExValueBuilder<DrawConfig>(
          valueListenable: controller.drawConfig,
          builder: (BuildContext context, DrawConfig dc, Widget? child) {
            return Row(
              children: <Widget>[
                SizedBox(
                  height: 24,
                  width: 160,
                  child: Slider(
                    value: dc.strokeWidth,
                    max: 50,
                    min: 1,
                    onChanged: (double v) =>
                        controller.setStyle(strokeWidth: v),
                  ),
                ),
                if (dc.contentType == BlurContent || dc.contentType == SmudgeContent)
                  SizedBox(
                    height: 24,
                    width: 100,
                    child: Slider(
                      value: dc.strength,
                      max: 1.0,
                      min: 0.1,
                      onChanged: (double v) =>
                          controller.setStyle(strength: v),
                    ),
                  ),
                IconButton(
                  icon: Icon(
                    CupertinoIcons.arrow_turn_up_left,
                    color: controller.canUndo() ? null : Colors.grey,
                  ),
                  onPressed: () => controller.undo(),
                ),
                IconButton(
                  icon: Icon(
                    CupertinoIcons.arrow_turn_up_right,
                    color: controller.canRedo() ? null : Colors.grey,
                  ),
                  onPressed: () => controller.redo(),
                ),
                IconButton(
                  icon: const Icon(CupertinoIcons.rotate_right),
                  onPressed: () => controller.turn(),
                ),
                IconButton(
                  icon: const Icon(CupertinoIcons.trash),
                  onPressed: () => controller.clear(),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _DrawingBoardState extends State<DrawingBoard>
    with SingleTickerProviderStateMixin {
  late TransformationController _internalTransformController;

  // Canvas rotation: a dead zone keeps pinch-zoom from tilting the canvas,
  // and on release a near-right angle snaps exactly onto it.
  double _gestureRotation = 0.0;
  bool _rotationUnlocked = false;
  late final AnimationController _snapAnim;
  Matrix4? _snapFrom;
  double _snapDelta = 0.0;
  Offset _snapPivot = Offset.zero;
  // Angle readout shown while the canvas is being rotated.
  final ValueNotifier<bool> _showAngle = ValueNotifier<bool>(false);
  final Map<int, Offset> _activePointers = <int, Offset>{};
  /// Stylus pointers currently down (stylus-only mode ignores fingers then).
  final Set<int> _stylusPointers = <int>{};
  Map<int, Offset> _lastPointers = <int, Offset>{};
  bool _isNavigating = false;

  // Two-finger tap detection (one gesture = first finger down → last up).
  final Map<int, Offset> _tapDownPositions = <int, Offset>{};
  Duration? _tapGestureStart; // event timestamps (monotonic, testable)
  int _tapMaxPointers = 0;
  bool _tapCandidate = false;

  void _tapTrackDown(PointerDownEvent e, bool isFirstPointer) {
    if (isFirstPointer) {
      _tapGestureStart = e.timeStamp;
      _tapDownPositions.clear();
      _tapMaxPointers = 0;
      _tapCandidate = true;
    }
    _tapDownPositions[e.pointer] = e.localPosition;
    if (_activePointers.length > _tapMaxPointers) {
      _tapMaxPointers = _activePointers.length;
    }
  }

  void _tapTrackMove(PointerMoveEvent e) {
    final Offset? down = _tapDownPositions[e.pointer];
    if (down != null &&
        (e.localPosition - down).distance > DrawingBoard.kTwoFingerTapMaxMove) {
      _tapCandidate = false; // a pan/zoom/stroke, not a tap
    }
  }

  void _tapTrackAllUp(Duration now) {
    final Duration? start = _tapGestureStart;
    final bool isTap = _tapCandidate &&
        _tapMaxPointers == 2 &&
        start != null &&
        now - start <= DrawingBoard.kTwoFingerTapMaxDuration;
    _tapCandidate = false;
    _tapGestureStart = null;
    if (isTap) {
      widget.onTwoFingerTap?.call();
    }
  }

  TransformationController get _effectiveTransformController =>
      widget.transformationController ?? _internalTransformController;

  @override
  void initState() {
    super.initState();
    _internalTransformController = TransformationController();
    _snapAnim = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 160),
    )..addListener(_onSnapTick);
  }

  @override
  void dispose() {
    _snapAnim.dispose();
    _showAngle.dispose();
    _internalTransformController.dispose();
    super.dispose();
  }

  void _onPointerDown(PointerDownEvent event) {
    if (StylusPrefs.stylusOnly.value) {
      if (StylusPrefs.isStylus(event)) {
        _stylusPointers.add(event.pointer);
      } else if (_stylusPointers.isNotEmpty) {
        return; // hand resting on the screen while the pen draws
      }
    }
    final bool isFirstPointer = _activePointers.isEmpty;
    _activePointers[event.pointer] = event.localPosition;
    _tapTrackDown(event, isFirstPointer);
    final int count = _activePointers.length;
    final bool canNavigateBoard =
        widget.boardPanEnabled || widget.boardScaleEnabled || widget.boardRotateEnabled;

    if (count >= 2 && canNavigateBoard) {
      if (!_isNavigating) {
        // New two-finger gesture: rotation starts locked again.
        _gestureRotation = 0.0;
        _rotationUnlocked = false;
        if (_snapAnim.isAnimating) _snapAnim.stop();
      }
      _isNavigating = true;
      widget.controller.setNavigationState(
        isNavigating: true,
        pointerCount: count,
      );
      if (widget.controller.hasPaintingContent) {
        widget.controller.cancelDraw();
      }
      _lastPointers = Map<int, Offset>.from(_activePointers);
      widget.onInteractionStart?.call(ScaleStartDetails(
        focalPoint: event.position,
        localFocalPoint: event.localPosition,
        pointerCount: count,
      ));
    } else {
      widget.controller.updatePointerCount(count);
    }
  }

  void _onPointerMove(PointerMoveEvent event) {
    final Offset? previous = _activePointers[event.pointer];
    if (previous == null) return; // ignored pointer
    _activePointers[event.pointer] = event.localPosition;
    _tapTrackMove(event);

    // Stylus-only: a single finger pans the canvas (it never draws).
    if (!_isNavigating &&
        _activePointers.length == 1 &&
        widget.boardPanEnabled &&
        StylusPrefs.ignoresForDrawing(event)) {
      final Offset d = event.localPosition - previous;
      if (d != Offset.zero) {
        _effectiveTransformController.value =
            Matrix4.translationValues(d.dx, d.dy, 0.0) * _effectiveTransformController.value;
      }
    }

    if (_isNavigating && _activePointers.length >= 2) {
      _handleMultiTouchTransform();
      widget.onInteractionUpdate?.call(ScaleUpdateDetails(
        focalPoint: event.position,
        localFocalPoint: event.localPosition,
        pointerCount: _activePointers.length,
      ));
    }
  }

  void _onPointerUp(PointerUpEvent event) {
    _stylusPointers.remove(event.pointer);
    if (_activePointers.remove(event.pointer) == null) return; // ignored pointer
    final int count = _activePointers.length;
    if (count == 0) {
      _tapTrackAllUp(event.timeStamp);
    }

    if (count == 0) {
      if (_isNavigating) _onNavigationEnded();
      _isNavigating = false;
      widget.controller.setNavigationState(
        isNavigating: false,
        isZooming: false,
        isPanning: false,
        pointerCount: 0,
      );
      _lastPointers.clear();
      widget.onInteractionEnd?.call(ScaleEndDetails(pointerCount: 0));
    } else if (count == 1) {
      if (_isNavigating) _onNavigationEnded();
      _isNavigating = false;
      widget.controller.setNavigationState(
        isNavigating: false,
        isZooming: false,
        isPanning: false,
        pointerCount: 1,
      );
      _lastPointers = Map<int, Offset>.from(_activePointers);
      widget.onInteractionEnd?.call(ScaleEndDetails(pointerCount: 1));
    } else {
      widget.controller.setNavigationState(
        isNavigating: _isNavigating,
        pointerCount: count,
      );
      _lastPointers = Map<int, Offset>.from(_activePointers);
    }
  }

  void _onPointerCancel(PointerCancelEvent event) {
    _stylusPointers.remove(event.pointer);
    if (_activePointers.remove(event.pointer) == null) return; // ignored pointer
    _tapCandidate = false; // cancelled gestures never count as taps
    final int count = _activePointers.length;

    if (count == 0) {
      if (_isNavigating) _onNavigationEnded();
      _isNavigating = false;
      widget.controller.setNavigationState(
        isNavigating: false,
        isZooming: false,
        isPanning: false,
        pointerCount: 0,
      );
      _lastPointers.clear();
      widget.onInteractionEnd?.call(ScaleEndDetails(pointerCount: 0));
    } else if (count == 1) {
      if (_isNavigating) _onNavigationEnded();
      _isNavigating = false;
      widget.controller.setNavigationState(
        isNavigating: false,
        isZooming: false,
        isPanning: false,
        pointerCount: 1,
      );
      _lastPointers = Map<int, Offset>.from(_activePointers);
      widget.onInteractionEnd?.call(ScaleEndDetails(pointerCount: 1));
    } else {
      widget.controller.setNavigationState(
        isNavigating: _isNavigating,
        pointerCount: count,
      );
      _lastPointers = Map<int, Offset>.from(_activePointers);
    }
  }

  void _handleMultiTouchTransform() {
    if (!widget.boardPanEnabled && !widget.boardScaleEnabled && !widget.boardRotateEnabled) {
      _lastPointers = Map<int, Offset>.from(_activePointers);
      return;
    }

    if (_activePointers.length < 2 || _lastPointers.length < 2) {
      _lastPointers = Map<int, Offset>.from(_activePointers);
      return;
    }

    final List<int> keys = _activePointers.keys.toList();
    final Offset p1Curr = _activePointers[keys[0]]!;
    final Offset p2Curr = _activePointers[keys[1]]!;

    final Offset p1Prev = _lastPointers[keys[0]] ?? p1Curr;
    final Offset p2Prev = _lastPointers[keys[1]] ?? p2Curr;

    final Offset centerCurr = (p1Curr + p2Curr) / 2.0;
    final Offset centerPrev = (p1Prev + p2Prev) / 2.0;

    final double distCurr = (p2Curr - p1Curr).distance;
    final double distPrev = (p2Prev - p1Prev).distance;

    double scaleDelta = 1.0;
    if (widget.boardScaleEnabled && distPrev > 2.0 && distCurr > 2.0) {
      scaleDelta = distCurr / distPrev;
    }

    double rotDelta = 0.0;
    if (widget.boardRotateEnabled) {
      final double angleCurr = math.atan2(p2Curr.dy - p1Curr.dy, p2Curr.dx - p1Curr.dx);
      final double anglePrev = math.atan2(p2Prev.dy - p1Prev.dy, p2Prev.dx - p1Prev.dx);
      rotDelta = angleCurr - anglePrev;
      while (rotDelta > math.pi) rotDelta -= 2 * math.pi;
      while (rotDelta < -math.pi) rotDelta += 2 * math.pi;
      if (!_rotationUnlocked) {
        _gestureRotation += rotDelta;
        if (_gestureRotation.abs() >= BoardViewMath.rotationDeadZone) {
          _rotationUnlocked = true;
          _showAngle.value = true;
          // Keep only the part past the dead zone (no jump, nothing lost).
          rotDelta = _gestureRotation -
              _gestureRotation.sign * BoardViewMath.rotationDeadZone;
        } else {
          rotDelta = 0.0;
        }
      }
    }

    final double scaleDiff = (scaleDelta - 1.0).abs();
    final bool isZooming = scaleDiff > 0.003;
    final double panDist = (centerCurr - centerPrev).distance;
    final bool isPanning = panDist > 0.5;

    widget.controller.setNavigationState(
      isNavigating: true,
      isZooming: isZooming,
      isPanning: isPanning,
      pointerCount: _activePointers.length,
    );

    final Matrix4 currentMatrix = _effectiveTransformController.value;

    final double curScale = math.sqrt(
      currentMatrix.storage[0] * currentMatrix.storage[0] +
      currentMatrix.storage[1] * currentMatrix.storage[1],
    );

    if (curScale * scaleDelta < widget.minScale) {
      scaleDelta = widget.minScale / (curScale > 0 ? curScale : 1.0);
    } else if (curScale * scaleDelta > widget.maxScale) {
      scaleDelta = widget.maxScale / (curScale > 0 ? curScale : 1.0);
    }

    final Matrix4 delta = Matrix4.identity()
      ..translate(centerCurr.dx, centerCurr.dy)
      ..rotateZ(rotDelta)
      ..scale(scaleDelta, scaleDelta, 1.0)
      ..translate(-centerPrev.dx, -centerPrev.dy);

    final Matrix4 newMatrix = delta * currentMatrix;
    _effectiveTransformController.value = newMatrix;

    _lastPointers = Map<int, Offset>.from(_activePointers);
  }

  /// Two-finger navigation finished: snap a near-right angle exactly onto it.
  void _onNavigationEnded() {
    final bool rotated = _rotationUnlocked;
    _rotationUnlocked = false;
    _gestureRotation = 0.0;
    if (!rotated) return;
    final Matrix4 m = _effectiveTransformController.value;
    final double delta = BoardViewMath.snapDelta(BoardViewMath.angleOf(m));
    final Size? size = context.size;
    if (delta.abs() > 1e-6 && size != null) {
      _snapFrom = m.clone();
      _snapDelta = delta;
      _snapPivot = size.center(Offset.zero);
      HapticFeedback.selectionClick();
      _snapAnim.forward(from: 0.0).whenCompleteOrCancel(_hideAngleSoon);
    } else {
      _hideAngleSoon();
    }
  }

  void _onSnapTick() {
    final Matrix4? from = _snapFrom;
    if (from == null) return;
    final double t = Curves.easeOut.transform(_snapAnim.value);
    Matrix4 m = BoardViewMath.rotateAround(from, _snapDelta * t, _snapPivot);
    if (_snapAnim.isCompleted) {
      // Remove float drift so a straight canvas is exactly straight.
      final double a = BoardViewMath.angleOf(m);
      double s = BoardViewMath.scaleOf(m);
      if ((s - 1.0).abs() < 1e-6) s = 1.0;
      final double c = math.cos(a).roundToDouble() * s;
      final double sn = math.sin(a).roundToDouble() * s;
      m = m.clone()
        ..storage[0] = c
        ..storage[1] = sn
        ..storage[4] = -sn
        ..storage[5] = c;
      if ((s - 1.0).abs() < 1e-9 &&
          sn == 0 &&
          c > 0 &&
          m.storage[12].abs() < 1e-6 &&
          m.storage[13].abs() < 1e-6) {
        m = Matrix4.identity();
      }
      _snapFrom = null;
    }
    _effectiveTransformController.value = m;
  }

  void _hideAngleSoon() {
    Future<void>.delayed(const Duration(milliseconds: 500), () {
      if (mounted && !_rotationUnlocked) _showAngle.value = false;
    });
  }

  Widget _buildAngleIndicator() {
    return Positioned(
      top: 12 + widget.indicatorTopInset,
      left: 0,
      right: 0,
      child: IgnorePointer(
        child: Center(
          child: ValueListenableBuilder<bool>(
            valueListenable: _showAngle,
            builder: (context, show, _) => AnimatedOpacity(
              opacity: show ? 1.0 : 0.0,
              duration: const Duration(milliseconds: 180),
              child: AnimatedBuilder(
                animation: _effectiveTransformController,
                builder: (context, _) => Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                  decoration: BoxDecoration(
                    color: const Color(0xCC181724),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Text(
                    '${BoardViewMath.displayDegrees(_effectiveTransformController.value)}°',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      fontFeatures: [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Listener(
      behavior: HitTestBehavior.opaque,
      onPointerDown: _onPointerDown,
      onPointerMove: _onPointerMove,
      onPointerUp: _onPointerUp,
      onPointerCancel: _onPointerCancel,
      child: ClipRect(
        clipBehavior: widget.boardClipBehavior,
        child: Stack(
          fit: StackFit.expand,
          children: <Widget>[
            AnimatedBuilder(
              animation: _effectiveTransformController,
              builder: (BuildContext context, Widget? child) {
                return Transform(
                  transform: _effectiveTransformController.value,
                  child: child,
                );
              },
              child: Align(
                alignment: widget.alignment,
                child: _buildBoard,
              ),
            ),
            if (widget.boardRotateEnabled) _buildAngleIndicator(),
          ],
        ),
      ),
    );
  }

  /// 构建画板主体，包含旋转和尺寸处理
  Widget get _buildBoard {
    return ExValueBuilder<DrawConfig>(
      valueListenable: widget.controller.drawConfig,
      shouldRebuild: (DrawConfig p, DrawConfig n) =>
          p.angle != n.angle || p.size != n.size,
      builder: (_, DrawConfig dc, Widget? child) {
        Widget c = child!;

        if (dc.size != null) {
          final bool isHorizontal = dc.angle.toDouble() % 2 == 0;
          final double max = dc.size!.longestSide;

          if (!isHorizontal) {
            c = SizedBox(width: max, height: max, child: c);
          }
        }

        return Transform.rotate(angle: dc.angle * math.pi / 2, child: c);
      },
      child: Center(
        child: RepaintBoundary(
          key: widget.controller.painterKey,
          child: Stack(
            alignment: Alignment.center,
            clipBehavior: Clip.none,
            children: <Widget>[
              _buildImage,
              RepaintBoundary(
                key: widget.controller.drawingLayerKey,
                child: Stack(
                  alignment: Alignment.center,
                  clipBehavior: Clip.none,
                  children: <Widget>[
                    _buildPainter,
                    if (widget.foreground != null) _buildForeground,
                  ],
                ),
              ),
              if (widget.isGridEnabled)
                Positioned.fill(
                  child: GridOverlay(
                    opacity: widget.gridOpacity,
                    verticalSpacing: widget.gridVerticalSpacing,
                    horizontalSpacing: widget.gridHorizontalSpacing,
                  ),
                ),
              Positioned.fill(child: RulerOverlay(controller: widget.controller)),
            ],
          ),
        ),
      ),
    );
  }

  /// 构建前景层
  Widget get _buildForeground {
    return ExValueBuilder<DrawConfig>(
      valueListenable: widget.controller.drawConfig,
      shouldRebuild: (DrawConfig p, DrawConfig n) => p.size != n.size,
      builder: (_, DrawConfig dc, Widget? child) {
        return SizedBox(
          width: dc.size?.width,
          height: dc.size?.height,
          child: child,
        );
      },
      child: widget.foreground,
    );
  }

  /// 构建背景层，并监听尺寸变化
  Widget get _buildImage => GetSize(
    onChange: (Size? size) => widget.controller.setBoardSize(size),
    child: widget.background,
  );

  /// 构建绘制层，包含实际的绘图canvas
  Widget get _buildPainter {
    return ExValueBuilder<DrawConfig>(
      valueListenable: widget.controller.drawConfig,
      shouldRebuild: (DrawConfig p, DrawConfig n) => p.size != n.size,
      builder: (_, DrawConfig dc, Widget? child) {
        return SizedBox(
          width: dc.size?.width,
          height: dc.size?.height,
          child: child,
        );
      },
      child: Painter(
        drawingController: widget.controller,
        onPointerDown: widget.onPointerDown,
        onPointerMove: widget.onPointerMove,
        onPointerUp: widget.onPointerUp,
        enablePalmRejection: widget.enablePalmRejection,
        isDrawingEnabled: widget.isDrawingEnabled,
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
    );
  }
}
