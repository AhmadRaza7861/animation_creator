import 'dart:async';
import 'dart:math';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'helper/safe_value_notifier.dart';
import 'helper/stroke_stabilizer.dart';
import 'paint_contents/freehand_line.dart' as brush_base;
import 'paint_contents/eraser.dart';
import 'paint_contents/eraser_hole.dart';
import 'paint_contents/delete_content.dart';
import 'paint_contents/paint_content.dart';
import 'paint_contents/empty_content.dart';
import 'paint_contents/simple_line.dart';
import 'paint_contents/smooth_line.dart';
import 'paint_contents/fill.dart';
import 'paint_contents/layer_data.dart';
import 'paint_extension/ex_paint.dart';
import 'helper/flood_fill.dart';
import 'helper/layer_compositor.dart';
import 'helper/raster_alpha_lock.dart';
import 'paint_contents/eyedropper.dart';
import 'paint_contents/blur.dart';
import 'paint_contents/smudge.dart';
import 'paint_contents/lasso.dart';
import 'paint_contents/stroke_recolor.dart';
import 'paint_contents/shape_fill.dart';
import 'paint_contents/shape_sticker.dart';
import 'paint_contents/image.dart';
import 'paint_contents/clipped.dart';
import 'paint_contents/group.dart';
import 'ruler/ruler_config.dart';
import 'ruler/mirror_content.dart';
import 'ruler/radial_content.dart';
import 'paint_contents/circle.dart';
import 'paint_contents/rectangle.dart';
import 'paint_contents/straight_line.dart';
import 'draw_path/draw_path.dart';

/// 绘制配置类
///
/// 包含绘制相关的所有配置参数，如画笔样式、颜色、粗细、画板旋转角度等
///
/// Drawing Configuration Class
///
/// Contains all configuration parameters related to drawing, such as brush style,
/// color, thickness, board rotation angle, etc.
class DrawConfig {
  DrawConfig({
    required this.contentType,
    this.angle = 0,
    this.fingerCount = 0,
    this.size,
    this.blendMode = BlendMode.srcOver,
    this.color = Colors.black,
    this.colorFilter,
    this.filterQuality = FilterQuality.high,
    this.imageFilter,
    this.invertColors = false,
    this.isAntiAlias = false,
    this.maskFilter,
    this.shader,
    this.strokeCap = StrokeCap.round,
    this.strokeJoin = StrokeJoin.round,
    this.strokeWidth = 10,
    this.strength = 0.5,
    this.tolerance = 0.15,
    this.style = PaintingStyle.stroke,
  });

  DrawConfig.def({
    required this.contentType,
    this.angle = 0,
    this.fingerCount = 0,
    this.size,
    this.blendMode = BlendMode.srcOver,
    this.color = Colors.black,
    this.colorFilter,
    this.filterQuality = FilterQuality.high,
    this.imageFilter,
    this.invertColors = false,
    this.isAntiAlias = false,
    this.maskFilter,
    this.shader,
    this.strokeCap = StrokeCap.round,
    this.strokeJoin = StrokeJoin.round,
    this.strokeWidth = 10,
    this.strength = 0.5,
    this.tolerance = 0.15,
    this.style = PaintingStyle.stroke,
  });

  /// 旋转的角度（0:0°, 1:90°, 2:180°, 3:270°）
  ///
  /// Rotation angle (0:0°, 1:90°, 2:180°, 3:270°)
  final int angle;

  /// 绘制内容类型
  ///
  /// Type of drawing content
  final Type contentType;

  /// 当前触摸的手指数量
  ///
  /// Number of fingers currently touching
  final int fingerCount;

  /// 画板尺寸
  ///
  /// Board size
  final Size? size;

  /// 混合模式
  ///
  /// Blend mode for painting
  final BlendMode blendMode;

  /// 画笔颜色
  ///
  /// Brush color
  final Color color;

  /// 颜色滤镜
  ///
  /// Color filter
  final ColorFilter? colorFilter;

  /// 滤镜质量
  ///
  /// Filter quality
  final FilterQuality filterQuality;

  /// 图像滤镜
  ///
  /// Image filter
  final ui.ImageFilter? imageFilter;

  /// 是否反转颜色
  ///
  /// Whether to invert colors
  final bool invertColors;

  /// 是否启用抗锯齿
  ///
  /// Whether anti-aliasing is enabled
  final bool isAntiAlias;

  /// 遮罩滤镜
  ///
  /// Mask filter
  final MaskFilter? maskFilter;

  /// 着色器
  ///
  /// Shader
  final Shader? shader;

  /// 线帽样式
  ///
  /// Stroke cap style
  final StrokeCap strokeCap;

  /// 线条连接样式
  ///
  /// Stroke join style
  final StrokeJoin strokeJoin;

  /// 线条粗细
  ///
  /// Stroke width
  final double strokeWidth;

  /// 强度参数（用于涂抹/模糊工具的力度）
  ///
  /// Strength parameter (for Smudge/Blur tool intensity)
  final double strength;

  /// 容差参数（用于油漆桶工具的边界检测）
  ///
  /// Color tolerance parameter (for Paint Bucket boundary detection)
  final double tolerance;

  /// 绘制样式（填充或描边）
  ///
  /// Painting style (fill or stroke)
  final PaintingStyle style;

  /// 根据当前配置生成Paint对象
  ///
  /// Generate Paint object based on current configuration
  Paint get paint => Paint()
    ..blendMode = blendMode
    ..color = color
    ..colorFilter = colorFilter
    ..filterQuality = filterQuality
    ..imageFilter = imageFilter
    ..invertColors = invertColors
    ..isAntiAlias = isAntiAlias
    ..maskFilter = maskFilter
    ..shader = shader
    ..strokeCap = strokeCap
    ..strokeJoin = strokeJoin
    ..strokeWidth = strokeWidth
    ..style = style;

  DrawConfig copyWith({
    Type? contentType,
    BlendMode? blendMode,
    Color? color,
    ColorFilter? colorFilter,
    FilterQuality? filterQuality,
    ui.ImageFilter? imageFilter,
    bool? invertColors,
    bool? isAntiAlias,
    MaskFilter? maskFilter,
    Shader? shader,
    StrokeCap? strokeCap,
    StrokeJoin? strokeJoin,
    double? strokeWidth,
    double? strength,
    double? tolerance,
    PaintingStyle? style,
    int? angle,
    int? fingerCount,
    Size? size,
  }) {
    return DrawConfig(
      contentType: contentType ?? this.contentType,
      angle: angle ?? this.angle,
      blendMode: blendMode ?? this.blendMode,
      color: color ?? this.color,
      colorFilter: colorFilter ?? this.colorFilter,
      filterQuality: filterQuality ?? this.filterQuality,
      imageFilter: imageFilter ?? this.imageFilter,
      invertColors: invertColors ?? this.invertColors,
      isAntiAlias: isAntiAlias ?? this.isAntiAlias,
      maskFilter: maskFilter ?? this.maskFilter,
      shader: shader ?? this.shader,
      strokeCap: strokeCap ?? this.strokeCap,
      strokeJoin: strokeJoin ?? this.strokeJoin,
      strokeWidth: strokeWidth ?? this.strokeWidth,
      strength: strength ?? this.strength,
      tolerance: tolerance ?? this.tolerance,
      style: style ?? this.style,
      fingerCount: fingerCount ?? this.fingerCount,
      size: size ?? this.size,
    );
  }
}

/// 全局工具状态管理
/// Global Tool State Management
class GlobalToolState extends ChangeNotifier {
  static final GlobalToolState instance = GlobalToolState._();

  GlobalToolState._() {
    toolConfig = SafeValueNotifier<DrawConfig>(
      DrawConfig.def(contentType: FreehandLine),
    );
    rulerConfig = SafeValueNotifier<RulerConfig>(RulerConfig());
    paintContent = FreehandLine()..paint = toolConfig.value.paint;
  }

  late final SafeValueNotifier<DrawConfig> toolConfig;
  late final SafeValueNotifier<RulerConfig> rulerConfig;
  late PaintContent paintContent;

  double lastEraserWidth = 20.0;
  double lastBrushWidth = 10.0;
  String? activeBrushPresetId;
  String? activeTipLabel;

  void setStyle({
    BlendMode? blendMode,
    Color? color,
    ColorFilter? colorFilter,
    FilterQuality? filterQuality,
    ui.ImageFilter? imageFilter,
    bool? invertColors,
    bool? isAntiAlias,
    MaskFilter? maskFilter,
    Shader? shader,
    StrokeCap? strokeCap,
    StrokeJoin? strokeJoin,
    double? strokeWidth,
    double? strength,
    double? tolerance,
    PaintingStyle? style,
  }) {
    if (strokeWidth != null) {
      if (toolConfig.value.contentType == Eraser) {
        lastEraserWidth = strokeWidth;
      } else {
        lastBrushWidth = strokeWidth;
      }
    }
    toolConfig.value = toolConfig.value.copyWith(
      blendMode: blendMode,
      color: color,
      colorFilter: colorFilter,
      filterQuality: filterQuality,
      imageFilter: imageFilter,
      invertColors: invertColors,
      isAntiAlias: isAntiAlias,
      maskFilter: maskFilter,
      shader: shader,
      strokeCap: strokeCap,
      strokeJoin: strokeJoin,
      strokeWidth: strokeWidth,
      strength: strength,
      tolerance: tolerance,
      style: style,
    );
  }

  void setPaintContent(PaintContent content) {
    Type newType = content.runtimeType;

    if (content is! FreehandLine &&
        content is! SmoothLine &&
        content is! SimpleLine) {
      rulerConfig.value = rulerConfig.value.copyWith(type: RulerType.none);
    }

    toolConfig.value = toolConfig.value.copyWith(contentType: newType);
    content.paint = toolConfig.value.paint;
    paintContent = content;
  }

  void resetToDefaultBrush() {
    activeBrushPresetId = null;
    activeTipLabel = null;
    rulerConfig.value = rulerConfig.value.copyWith(type: RulerType.none);
    setPaintContent(FreehandLine());
  }
}

/// 绘制控制器
///
/// 管理画板的所有状态和操作，包括绘制内容、历史记录、撤销/重做等功能
/// 提供完整的绘图生命周期 management，支持图片导出、JSON序列化等高级功能
///
/// Drawing Controller
///
/// Manages all states and operations of the drawing board, including drawing content,
/// history, undo/redo functions. Provides complete drawing lifecycle management,
/// supports image export, JSON serialization and other advanced features.
class DrawingController extends ChangeNotifier {
  DrawingController({
    DrawConfig? config,
    PaintContent? content,
    this.maxHistorySteps = 100,
  }) {
    final defaultLayer = LayerData(id: 'layer_0', name: 'Background');
    layers = [defaultLayer];
    activeLayer = SafeValueNotifier<LayerData?>(defaultLayer);

    realPainter = RePaintNotifier();
    painter = RePaintNotifier();
    drawConfig = SafeValueNotifier<DrawConfig>(
      config ??
          DrawConfig.def(
            contentType: GlobalToolState.instance.toolConfig.value.contentType,
          ),
    );
    _syncFromGlobal();
    rulerConfig = GlobalToolState.instance.rulerConfig;

    GlobalToolState.instance.toolConfig.addListener(_onGlobalToolChange);
  }

  String? get activeBrushPresetId =>
      GlobalToolState.instance.activeBrushPresetId;
  set activeBrushPresetId(String? value) {
    if (GlobalToolState.instance.activeBrushPresetId != value) {
      GlobalToolState.instance.activeBrushPresetId = value;
      notifyListeners();
    }
  }

  String? get activeTipLabel => GlobalToolState.instance.activeTipLabel;
  set activeTipLabel(String? value) {
    GlobalToolState.instance.activeTipLabel = value;
  }

  void _syncFromGlobal() {
    final global = GlobalToolState.instance.toolConfig.value;
    drawConfig.value = drawConfig.value.copyWith(
      contentType: global.contentType,
      blendMode: global.blendMode,
      color: global.color,
      colorFilter: global.colorFilter,
      filterQuality: global.filterQuality,
      imageFilter: global.imageFilter,
      invertColors: global.invertColors,
      isAntiAlias: global.isAntiAlias,
      maskFilter: global.maskFilter,
      shader: global.shader,
      strokeCap: global.strokeCap,
      strokeJoin: global.strokeJoin,
      strokeWidth: global.strokeWidth,
      strength: global.strength,
      style: global.style,
    );
  }

  void _onGlobalToolChange() {
    _syncFromGlobal();
  }

  /// 所有图层
  late List<LayerData> layers;

  /// 当前活跃图层通知器
  late SafeValueNotifier<LayerData?> activeLayer;

  /// 历史记录最大步数，防止内存无限增长
  /// 默认 100 步，可根据需求调整
  ///
  /// Maximum number of history steps to prevent unlimited memory growth
  /// Default is 100 steps, adjustable based on needs
  final int maxHistorySteps;

  /// 原始触摸起点，用于维持平行或同心尺子绘制
  Offset? _startPointRaw;

  /// 原始触摸的最后一个点，用于插值处理（如防切角）
  Offset? _lastPointRaw;

  /// Brush stabilizer strength (0 = off, 1 = strongest), shared by every
  /// frame's controller because it is a user preference, not canvas state.
  static double stabilizerStrength = 0.0;

  /// Fill (paint bucket) colour tolerance used by flood fill, 0.0–0.5.
  /// 0.15 is the long-standing default. Set from the fill threshold slider.
  static double fillTolerance = defaultFillTolerance;
  static const double defaultFillTolerance = 0.15;
  static const double maxFillTolerance = 0.5;

  static final Stopwatch _stabilizerClock = Stopwatch()..start();

  final StrokeStabilizer _stabilizer = StrokeStabilizer();

  /// True while the current stroke is being stabilized.
  bool _stabilizing = false;

  /// Last real (unsmoothed) finger position, used to finish the stroke
  /// exactly where the finger lifted.
  Offset? _lastFingerRaw;

  @visibleForTesting
  bool get isStabilizingStroke => _stabilizing;

  /// Only freehand-style tools are stabilized. Fill, eyedropper, shapes,
  /// lasso, text and stickers keep their exact behaviour.
  static bool isStabilizableContent(PaintContent? c) {
    return c is FreehandLine ||
        c is brush_base.FreehandLine ||
        c is SmoothLine ||
        c is SimpleLine ||
        c is Eraser ||
        c is SmudgeContent ||
        c is BlurContent;
  }

  static int _stabilizerMicros(Duration? timeStamp) =>
      timeStamp?.inMicroseconds ?? _stabilizerClock.elapsedMicroseconds;

  void _resetStabilizer() {
    _stabilizing = false;
    _lastFingerRaw = null;
    _stabilizer.reset();
  }

  /// 绘制开始点
  ///
  /// Starting point of drawing
  Offset? _startPoint;

  /// 画板数据Key，用于获取RenderObject导出图片
  ///
  /// Board data key for getting RenderObject to export images
  late GlobalKey painterKey = GlobalKey();

  /// NEW KEY: 用于获取画板内容快照（不含背景），用于模糊/涂抹工具
  late GlobalKey drawingLayerKey = GlobalKey();

  /// 拦截绘制内容回调，如果返回 true则该内容不会被添加到画板历史记录中
  ///
  /// Intercept draw content callback, if returns true, the content will not be added to board history
  bool Function(PaintContent content)? interceptDraw;

  /// Active sticker delegation callbacks
  VoidCallback? onUndo;
  VoidCallback? onRedo;
  bool Function()? onCanUndo;
  bool Function()? onCanRedo;

  /// 绘制配置通知器
  /// Drawing configuration notifier
  late SafeValueNotifier<DrawConfig> drawConfig;

  /// 尺子配置通知器
  /// Ruler configuration notifier
  late SafeValueNotifier<RulerConfig> rulerConfig;

  /// 最后一次设置的绘制内容模板
  ///
  /// Last set drawing content template
  PaintContent get _paintContent => GlobalToolState.instance.paintContent;

  /// 获取当前绘制内容模板
  ///
  /// Get current drawing content template
  PaintContent get currentContent => _paintContent;

  /// 当前正在绘制的内容（实时）
  ///
  /// Currently drawing content (real-time)
  PaintContent? drawingContent;

  /// 橡皮擦绘制内容
  ///
  /// Eraser drawing content
  PaintContent? eraserContent;

  /// Cached compiled vector picture data for high-speed, crisp display list rendering
  ui.Picture? cachedPicture;

  /// Per-layer incremental raster backing images so Impeller Vulkan draws 1 quad
  /// for committed layer history instead of re-executing all strokes O(N^2).
  final Map<String, _LayerRasterEntry> _layerRasterCache =
      <String, _LayerRasterEntry>{};
  int _rasterBakeEpoch = 0;
  Timer? _snapshotDebounceTimer;
  bool _isLifecyclePaused = false;

  /// Pauses background offscreen GPU bakes and debounced snapshot updates while
  /// the Android Activity is backgrounding or tearing down its surface, so
  /// `1.raster` doesn't receive new `toImage` jobs right before
  /// `Shell::OnPlatformViewDestroyed`.
  void setLifecyclePaused(bool paused) {
    if (_isLifecyclePaused == paused) return;
    _isLifecyclePaused = paused;
    if (paused) {
      _snapshotDebounceTimer?.cancel();
      _snapshotDebounceTimer = null;
      _hasPendingSnapshotUpdate = false;
      _pendingAdditionalDraw = null;
      _rasterBakeEpoch++;
      _activeBakeEpoch++;
      _isBakingActive = false;
      for (final _LayerRasterEntry entry in _layerRasterCache.values) {
        entry.baking = false;
      }
    }
  }

  // Incremental offscreen backing for long continuous active strokes (`_UpPainter`).
  ui.Image? _activeBakedImage;
  int _activeBakedUpToSample = 0;
  PaintContent? _activeBakedContentRef;
  Size? _activeBakedSize;
  double _activeBakedWidth = 0;
  int _activeBakedColor = 0;
  int _activeBakeEpoch = 0;
  bool _isBakingActive = false;

  void _clearActiveStrokeBacking() {
    _activeBakeEpoch++;
    try {
      _activeBakedImage?.dispose();
    } catch (_) {}
    _activeBakedImage = null;
    _activeBakedUpToSample = 0;
    _activeBakedContentRef = null;
    _activeBakedSize = null;
    _activeBakedWidth = 0;
    _activeBakedColor = 0;
    _isBakingActive = false;
  }

  /// Renders the active [drawingContent], compositing progressively baked
  /// offscreen prefix dabs `[0.._activeBakedUpToSample)` as 1 GPU quad so
  /// long non-stop strokes maintain O(1) GPU raster cost on mobile GPUs.
  void drawActiveContentCached(Canvas canvas, Size size, PaintContent active) {
    if (!active.supportsActiveRangeBaking ||
        active.paint.blendMode != BlendMode.srcOver ||
        size.isEmpty) {
      active.draw(canvas, size, false);
      return;
    }

    final int curColor = active.paint.color.toARGB32();
    final double curWidth = active.paint.strokeWidth;
    final bool validBase =
        _activeBakedImage != null &&
        _activeBakedContentRef == active &&
        _activeBakedSize == size &&
        _activeBakedWidth == curWidth &&
        _activeBakedColor == curColor &&
        _activeBakedUpToSample > 0 &&
        _activeBakedUpToSample <= active.committedSampleCount;

    if (!validBase &&
        _activeBakedImage != null &&
        (_activeBakedContentRef != active ||
            _activeBakedSize != size ||
            _activeBakedWidth != curWidth ||
            _activeBakedColor != curColor)) {
      _clearActiveStrokeBacking();
    }

    if (validBase) {
      final ui.Image img = _activeBakedImage!;
      canvas.drawImageRect(
        img,
        Rect.fromLTWH(0, 0, img.width.toDouble(), img.height.toDouble()),
        Offset.zero & size,
        _cachedLayerImagePaint,
      );
      active.drawLiveFromSample(canvas, size, _activeBakedUpToSample);
    } else {
      active.draw(canvas, size, false);
    }

    final int frozen = active.committedSampleCount;
    final int nextTarget = (frozen ~/ 48) * 48;
    final int startSample = validBase ? _activeBakedUpToSample : 0;
    if (nextTarget > startSample && !_isBakingActive && !_isLifecyclePaused) {
      _scheduleActiveStrokeBake(active, size, startSample, nextTarget);
    }
  }

  void _scheduleActiveStrokeBake(
    PaintContent active,
    Size size,
    int startSample,
    int targetSample,
  ) {
    if (!_mounted ||
        _isLifecyclePaused ||
        size.isEmpty ||
        targetSample <= startSample)
      return;
    _isBakingActive = true;

    final double dpr = ui.PlatformDispatcher.instance.views.isNotEmpty
        ? ui.PlatformDispatcher.instance.views.first.devicePixelRatio
        : 1.5;
    final double maxDim = max(size.width, size.height);
    double bakeRatio = dpr.clamp(1.0, 2.0);
    if (maxDim * bakeRatio > 1280.0) {
      bakeRatio = (1280.0 / maxDim).clamp(0.5, 2.0);
    }
    final int targetW = (size.width * bakeRatio).round().clamp(1, 1280);
    final int targetH = (size.height * bakeRatio).round().clamp(1, 1280);
    final int epoch = _activeBakeEpoch;
    final int curColor = active.paint.color.toARGB32();
    final double curWidth = active.paint.strokeWidth;

    final ui.PictureRecorder rec = ui.PictureRecorder();
    final Canvas recCanvas = Canvas(
      rec,
      Rect.fromLTWH(0, 0, targetW.toDouble(), targetH.toDouble()),
    );
    recCanvas.scale(targetW / size.width, targetH / size.height);

    if (startSample > 0 &&
        _activeBakedImage != null &&
        _activeBakedContentRef == active &&
        _activeBakedSize == size) {
      final ui.Image prev = _activeBakedImage!;
      recCanvas.drawImageRect(
        prev,
        Rect.fromLTWH(0, 0, prev.width.toDouble(), prev.height.toDouble()),
        Offset.zero & size,
        _cachedLayerImagePaint,
      );
    }
    active.drawCommittedRange(recCanvas, size, startSample, targetSample);

    final ui.Picture pic = rec.endRecording();
    pic
        .toImage(targetW, targetH)
        .then((ui.Image img) {
          try {
            pic.dispose();
          } catch (_) {}

          final bool stillValid =
              _mounted &&
              epoch == _activeBakeEpoch &&
              drawingContent == active &&
              active.paint.strokeWidth == curWidth &&
              active.paint.color.toARGB32() == curColor &&
              targetSample <= active.committedSampleCount;

          if (!stillValid) {
            try {
              img.dispose();
            } catch (_) {}
            _isBakingActive = false;
            return;
          }

          final ui.Image? oldImg = _activeBakedImage;
          _activeBakedImage = img;
          _activeBakedUpToSample = targetSample;
          _activeBakedContentRef = active;
          _activeBakedSize = size;
          _activeBakedWidth = curWidth;
          _activeBakedColor = curColor;
          _isBakingActive = false;

          if (oldImg != null && oldImg != img) {
            try {
              oldImg.dispose();
            } catch (_) {}
          }
          if (drawingContent == active) {
            _refresh();
          }

          // Immediately schedule next chunk if user kept scribbling fast during bake.
          final int frozen = active.committedSampleCount;
          final int nextTarget = (frozen ~/ 48) * 48;
          if (nextTarget > targetSample) {
            _scheduleActiveStrokeBake(active, size, targetSample, nextTarget);
          }
        })
        .catchError((_) {
          try {
            pic.dispose();
          } catch (_) {}
          _isBakingActive = false;
        });
  }

  /// True when [layer] has a valid baked image matching [size] covering `[0..upTo)`
  /// and no unbaked Eraser/clear items in `[upTo..currentIndex)`.
  bool canDrawLayerWithoutSaveLayer(LayerData layer, Size size) {
    final int count = layer.currentIndex.clamp(0, layer.history.length);
    if (count == 0) return true;
    final _LayerRasterEntry? entry = _layerRasterCache[layer.id];
    final int startIdx =
        (entry != null &&
            entry.image != null &&
            entry.size == size &&
            entry.upToIndex > 0 &&
            entry.upToIndex <= count &&
            layer.canAppendRangeCleanly(entry.upToIndex, count))
        ? entry.upToIndex
        : 0;
    for (int i = startIdx; i < count; i++) {
      final item = layer.history[i];
      if (item is Eraser || item is EraserHole) {
        return false;
      }
      // srcATop needs the layer isolated from the layers below it.
      if (isAlphaLockedContent(item)) {
        return false;
      }
    }
    return true;
  }

  /// True while a stroke is being drawn on an alpha-locked layer. Like the
  /// eraser, it must be composited onto the active layer live, so the
  /// painters render the active layer together with the stroke.
  bool get isAlphaLockStrokeActive {
    final PaintContent? active = drawingContent;
    return active != null && isAlphaLockedContent(active);
  }

  /// While a paint stroke (brush, eraser, smudge, blur) is in progress on a
  /// layer that belongs to a clip group, that group's index range. The
  /// surface painter then draws the group plus every layer above it and the
  /// deep painter only the layers below, so clipping and stacking stay exact
  /// during the stroke. Null otherwise (selection, fill and eyedropper keep
  /// the regular path).
  ({int top, int base})? get liveClipGroup {
    if (eraserContent == null) {
      final PaintContent? d = drawingContent;
      if (d == null || d is Lasso || d is Eyedropper || d is FillContent) {
        return null;
      }
    }
    final LayerData? active = activeLayer.value;
    if (active == null) return null;
    final int index = layers.indexOf(active);
    if (index < 0) return null;
    return clipGroupRange(layers, index);
  }

  /// How the two painters split the layers during a stroke: the surface
  /// painter draws `layers[0..base]` live (the active layer, or its whole
  /// clip group, plus every layer above it) and the deep painter only the
  /// layers below `base`. Needed for clip groups and for modifier strokes
  /// (eraser, alpha-locked brush, smudge, blur), whose live result stands in
  /// for the active layer and so must stay under the layers above it.
  ({int top, int base})? get liveStrokeSplit {
    final ({int top, int base})? group = liveClipGroup;
    if (group != null) return group;
    final PaintContent? d = drawingContent;
    final bool modifier = eraserContent != null ||
        d is SmudgeContent ||
        d is BlurContent ||
        isAlphaLockStrokeActive;
    if (!modifier) return null;
    final LayerData? active = activeLayer.value;
    if (active == null) return null;
    final int index = layers.indexOf(active);
    if (index < 0) return null;
    return (top: index, base: index);
  }

  /// Called when a fill tap is ignored because the active layer's alpha lock
  /// forbids adding pixels there, so the UI can explain why nothing happened.
  VoidCallback? onAlphaLockFillBlocked;

  static final Paint _cachedLayerImagePaint = Paint()
    ..isAntiAlias = true
    ..filterQuality = FilterQuality.low;

  /// 缓存的图片数据，用于优化橡皮擦性能
  ///
  /// Cached image data for optimizing eraser performance
  ui.Image? cachedImage;
  Uint8List? cachedRgbaData;
  int? cachedRgbaWidth;
  int? cachedRgbaHeight;

  /// Disposes only the top-level composite picture & smudge cache while preserving
  /// valid per-layer raster images for O(1) incremental appends.
  void _invalidateCompositePictureOnly() {
    try {
      cachedPicture?.dispose();
    } catch (_) {}
    cachedPicture = null;
    try {
      cachedImage?.dispose();
    } catch (_) {}
    cachedImage = null;
    cachedRgbaData = null;
    cachedRgbaWidth = null;
    cachedRgbaHeight = null;
    lastRenderedSize = null;
    lastTotalIndex = -1;

    final Map<String, LayerData> byId = <String, LayerData>{
      for (final l in layers) l.id: l,
    };
    final List<String> toRemove = <String>[];
    _layerRasterCache.forEach((String id, _LayerRasterEntry entry) {
      final LayerData? layer = byId[id];
      if (layer == null ||
          entry.upToIndex > layer.currentIndex ||
          (entry.upToIndex > 0 &&
              !layer.canAppendRangeCleanly(
                entry.upToIndex,
                layer.currentIndex,
              ))) {
        try {
          entry.image?.dispose();
        } catch (_) {}
        entry.image = null;
        entry.upToIndex = 0;
        toRemove.add(id);
      }
    });
    for (final String id in toRemove) {
      _layerRasterCache.remove(id);
    }
  }

  /// 清除栅格与图层快照缓存
  void _invalidateRasterCache() {
    _rasterBakeEpoch++;
    _clearActiveStrokeBacking();
    try {
      cachedPicture?.dispose();
    } catch (_) {}
    cachedPicture = null;
    try {
      cachedImage?.dispose();
    } catch (_) {}
    cachedImage = null;
    cachedRgbaData = null;
    cachedRgbaWidth = null;
    cachedRgbaHeight = null;
    lastRenderedSize = null;
    lastTotalIndex = -1;

    for (final _LayerRasterEntry entry in _layerRasterCache.values) {
      try {
        entry.image?.dispose();
      } catch (_) {}
      entry.image = null;
      entry.upToIndex = 0;
      entry.baking = false;
    }
    _layerRasterCache.clear();
  }

  bool _layerHasPendingImages(LayerData layer) {
    final int count = layer.currentIndex.clamp(0, layer.history.length);
    for (int i = 0; i < count; i++) {
      if (_isContentPendingImage(layer.history[i])) return true;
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
    } else if (content is GroupContent) {
      return content.children.any(_isContentPendingImage);
    } else if (content is ClippedContent) {
      return _isContentPendingImage(content.child);
    } else if (content is OffsetContent) {
      return _isContentPendingImage(content.child);
    } else if (content is MirrorContent) {
      return _isContentPendingImage(content.child);
    } else if (content is QuadMirrorContent) {
      return _isContentPendingImage(content.child);
    } else if (content is RadialContent) {
      return _isContentPendingImage(content.child);
    }
    return false;
  }

  /// Renders [layer] using its cached incremental `ui.Image` when available,
  /// only drawing trailing unbaked strokes [upToIndex..currentIndex).
  void drawLayerCached(Canvas canvas, Size size, LayerData layer, bool deeper) {
    final int count = layer.currentIndex.clamp(0, layer.history.length);
    if (count == 0) return;

    if (size.isEmpty || _layerHasPendingImages(layer)) {
      layer.drawHistory(canvas, size, deeper);
      return;
    }

    final _LayerRasterEntry? entry = _layerRasterCache[layer.id];
    final bool canUseCachedBase =
        entry != null &&
        entry.image != null &&
        entry.size == size &&
        entry.upToIndex > 0 &&
        entry.upToIndex <= count &&
        layer.canAppendRangeCleanly(entry.upToIndex, count);

    if (canUseCachedBase) {
      final ui.Image img = entry.image!;
      canvas.drawImageRect(
        img,
        Rect.fromLTWH(0, 0, img.width.toDouble(), img.height.toDouble()),
        Offset.zero & size,
        _cachedLayerImagePaint,
      );
      if (count > entry.upToIndex) {
        layer.drawRawRange(canvas, size, deeper, entry.upToIndex, count);
        if (!entry.baking) {
          _scheduleLayerBake(layer, size);
        }
      }
      return;
    }

    layer.drawHistory(canvas, size, deeper);
    if (entry == null || !entry.baking) {
      _scheduleLayerBake(layer, size);
    }
  }

  bool _shouldBakeLayer(LayerData layer, int count) {
    if (count >= 4) return true;
    for (int i = 0; i < count; i++) {
      final PaintContent item = layer.history[i];
      if (item is BlurContent ||
          item is SmudgeContent ||
          item is FillContent ||
          item is ShapeStickerContent ||
          item is ClippedHistoryContent ||
          item is GroupContent ||
          item.supportsActiveRangeBaking) {
        return true;
      }
    }
    return false;
  }

  void _scheduleLayerBake(LayerData layer, Size size) {
    if (!_mounted || _isLifecyclePaused || size.isEmpty) return;
    final int count = layer.currentIndex.clamp(0, layer.history.length);
    if (count == 0 || !_shouldBakeLayer(layer, count)) return;

    final _LayerRasterEntry entry = _layerRasterCache.putIfAbsent(
      layer.id,
      _LayerRasterEntry.new,
    );
    if (entry.baking) return;

    final double dpr = ui.PlatformDispatcher.instance.views.isNotEmpty
        ? ui.PlatformDispatcher.instance.views.first.devicePixelRatio
        : 1.5;
    final double maxDim = max(size.width, size.height);
    double bakeRatio = dpr.clamp(1.0, 2.0);
    if (maxDim * bakeRatio > 1280.0) {
      bakeRatio = (1280.0 / maxDim).clamp(0.5, 2.0);
    }
    final int targetW = (size.width * bakeRatio).round().clamp(1, 1280);
    final int targetH = (size.height * bakeRatio).round().clamp(1, 1280);

    final int epoch = _rasterBakeEpoch;
    final int targetCount = count;
    final bool incremental =
        entry.image != null &&
        entry.size == size &&
        entry.upToIndex > 0 &&
        entry.upToIndex < targetCount &&
        layer.canAppendRangeCleanly(entry.upToIndex, targetCount);
    final int bakedStart = incremental ? entry.upToIndex : 0;

    bool hasEraser = false;
    for (int i = bakedStart; i < targetCount; i++) {
      final item = layer.history[i];
      if (item is Eraser || item is EraserHole) {
        hasEraser = true;
        break;
      }
    }

    entry.baking = true;

    final ui.PictureRecorder rec = ui.PictureRecorder();
    final Canvas recCanvas = Canvas(
      rec,
      Rect.fromLTWH(0, 0, targetW.toDouble(), targetH.toDouble()),
    );
    recCanvas.scale(targetW / size.width, targetH / size.height);

    if (hasEraser) {
      recCanvas.saveLayer(Offset.zero & size, Paint());
    }

    if (incremental) {
      final ui.Image baseImg = entry.image!;
      recCanvas.drawImageRect(
        baseImg,
        Rect.fromLTWH(
          0,
          0,
          baseImg.width.toDouble(),
          baseImg.height.toDouble(),
        ),
        Offset.zero & size,
        _cachedLayerImagePaint,
      );
      layer.drawRawRange(recCanvas, size, true, bakedStart, targetCount);
    } else {
      layer.drawHistory(recCanvas, size, true);
    }

    if (hasEraser) {
      recCanvas.restore();
    }

    final ui.Picture pic = rec.endRecording();
    pic
        .toImage(targetW, targetH)
        .then((ui.Image img) {
          try {
            pic.dispose();
          } catch (_) {}

          final _LayerRasterEntry? curEntry = _layerRasterCache[layer.id];
          final bool stillValid =
              _mounted &&
              epoch == _rasterBakeEpoch &&
              layers.contains(layer) &&
              targetCount <= layer.currentIndex &&
              curEntry != null &&
              (!incremental ||
                  (curEntry.upToIndex == bakedStart && curEntry.size == size));

          if (!stillValid) {
            try {
              img.dispose();
            } catch (_) {}
            if (curEntry != null) {
              curEntry.baking = false;
            }
            return;
          }

          final ui.Image? oldImg = curEntry.image;
          curEntry.image = img;
          curEntry.upToIndex = targetCount;
          curEntry.size = size;
          curEntry.baking = false;

          if (oldImg != null && oldImg != img) {
            try {
              oldImg.dispose();
            } catch (_) {}
          }

          // Release per-stroke Picture chunks now safely baked into the layer texture.
          for (
            int i = bakedStart;
            i < targetCount && i < layer.history.length;
            i++
          ) {
            layer.history[i].clearRenderCache();
          }

          // Replace any heavy unbaked composite Picture with the newly baked 1-quad texture!
          try {
            cachedPicture?.dispose();
          } catch (_) {}
          cachedPicture = null;
          lastRenderedSize = null;
          lastTotalIndex = -1;
          _refreshDeep();

          if (layer.currentIndex > targetCount) {
            _scheduleLayerBake(layer, size);
          }
        })
        .catchError((_) {
          try {
            pic.dispose();
          } catch (_) {}
          final _LayerRasterEntry? curEntry = _layerRasterCache[layer.id];
          if (curEntry != null) {
            curEntry.baking = false;
          }
        });
  }

  /// Callback to obtain the canvas background image/template if present
  ui.Image? Function()? backgroundSnapshotProvider;

  /// Optional background image for the board
  ui.Image? backgroundImage;

  /// Opacity for the background image
  double backgroundImageOpacity = 1.0;

  /// 同步生成当前画板的快照图片（0ms延迟，用于模糊和涂抹工具）
  /// The active layer alone, unscaled by its opacity/blend, at the same pixel
  /// size as [generateSnapshotSync]. Smudge and blur edit only this layer
  /// (their result replaces the layer's pixels), so they must not start
  /// from a composite of every layer.
  ui.Image? generateActiveLayerSnapshotSync([Size? customSize]) {
    final LayerData? layer = activeLayer.value;
    final Size? size = customSize ?? drawConfig.value.size;
    if (layer == null || size == null || size.isEmpty) return null;
    final double pixelRatio =
        ui.PlatformDispatcher.instance.views.first.devicePixelRatio;
    final int w = (size.width * pixelRatio).round();
    final int h = (size.height * pixelRatio).round();
    if (w <= 0 || h <= 0) return null;
    final ui.PictureRecorder recorder = ui.PictureRecorder();
    final Canvas c = Canvas(
      recorder,
      Rect.fromLTWH(0, 0, w.toDouble(), h.toDouble()),
    );
    c.scale(pixelRatio);
    c.saveLayer(Offset.zero & size, Paint());
    layer.drawHistory(c, size, true);
    c.restore();
    final ui.Picture picture = recorder.endRecording();
    final ui.Image img = picture.toImageSync(w, h);
    picture.dispose();
    return img;
  }

  /// Identifies the active layer's exact pixel state, so cached RGBA data
  /// is only reused for the same layer with the same history.
  Object? _activeLayerPixelKey() {
    final LayerData? layer = activeLayer.value;
    if (layer == null) return null;
    final int idx = layer.currentIndex.clamp(0, layer.history.length);
    final Object? last = idx > 0 ? layer.history[idx - 1] : null;
    return (layer.id, idx, layer.history.length, identityHashCode(last));
  }

  Object? _cachedRgbaKey;

  bool _cachedRgbaMatches(ui.Image snapshot) =>
      cachedRgbaData != null &&
      cachedRgbaWidth == snapshot.width &&
      cachedRgbaHeight == snapshot.height &&
      _cachedRgbaKey != null &&
      _cachedRgbaKey == _activeLayerPixelKey();

  ui.Image? generateSnapshotSync([Size? customSize]) {
    final Size? size = customSize ?? drawConfig.value.size;
    if (size == null || size.isEmpty || size.width <= 0 || size.height <= 0)
      return null;
    final double pixelRatio =
        ui.PlatformDispatcher.instance.views.first.devicePixelRatio;
    final int targetWidth = (size.width * pixelRatio).round();
    final int targetHeight = (size.height * pixelRatio).round();
    if (targetWidth <= 0 || targetHeight <= 0) return null;

    final ui.PictureRecorder recorder = ui.PictureRecorder();
    final Canvas tempCanvas = Canvas(
      recorder,
      Rect.fromLTWH(0, 0, targetWidth.toDouble(), targetHeight.toDouble()),
    );
    tempCanvas.scale(pixelRatio);

    tempCanvas.saveLayer(Offset.zero & size, Paint());

    // 1. Draw all layers (bottom to top) on transparent canvas
    compositeLayers(
      tempCanvas,
      Offset.zero & size,
      layers,
      drawContent: (c, layer) => layer.drawHistory(c, size, true),
    );

    // 2. Draw active overlay stickers / text / shapes if present
    activeOverlayPainter?.call(tempCanvas, size);

    tempCanvas.restore();

    final ui.Picture picture = recorder.endRecording();
    return picture.toImageSync(targetWidth, targetHeight);
  }

  /// 预先准备画板快照（当切换到模糊/涂抹工具时调用）
  void prepareSnapshot() {
    if (drawConfig.value.size != null) {
      final ui.Image? snapshot =
          generateActiveLayerSnapshotSync(drawConfig.value.size);
      if (snapshot != null) {
        if (cachedImage != null && cachedImage != snapshot) {
          try {
            cachedImage?.dispose();
          } catch (_) {}
        }
        cachedImage = snapshot;
        final Object? key = _activeLayerPixelKey();
        snapshot.toByteData(format: ui.ImageByteFormat.rawRgba).then((
          ByteData? data,
        ) {
          // Drop the result if the layer changed while it was read.
          if (data != null && key == _activeLayerPixelKey()) {
            cachedRgbaData = data.buffer.asUint8List();
            cachedRgbaWidth = snapshot.width;
            cachedRgbaHeight = snapshot.height;
            _cachedRgbaKey = key;
          }
        });
      }
    }
  }

  /// 上次渲染的历史总索引，用于避免 _DeepPainter 使用静态跨实例缓存
  int lastTotalIndex = -1;

  /// 上次渲染的尺寸，用于 _DeepPainter 缓存比对
  Size? lastRenderedSize;

  /// 画布背景颜色
  /// Canvas background color
  Color backgroundColor = Colors.white;

  /// 实时快照图片，反映由于绘制或贴纸操作引起的即时变化
  ///
  /// Real-time snapshot image, reflecting immediate changes from drawing or stickers
  final SafeValueNotifier<ui.Image?> realTimeSnapshot =
      SafeValueNotifier<ui.Image?>(null);

  /// 当前controller是否已挂载
  ///
  /// Whether the controller is currently mounted
  bool _mounted = true;

  /// 获取绘制历史记录
  ///
  /// Get drawing history
  List<PaintContent> get getHistory => activeLayer.value?.history ?? [];

  /// 表层画布刷新通知器
  ///
  /// Surface canvas repaint notifier
  RePaintNotifier? painter;

  /// 底层画布刷新通知器
  ///
  /// Deep layer canvas repaint notifier
  RePaintNotifier? realPainter;

  /// 检查当前活跃图层是否被锁定
  ///
  /// Check if the currently active layer is locked
  bool get isCurrentLayerLocked => activeLayer.value?.isLocked ?? false;

  /// 是否绘制了有效内容（用于判断点击与绘制）
  ///
  /// Whether valid content has been drawn (for distinguishing click from drawing)
  bool _isDrawingValidContent = false;
  bool get isDrawingValidContent => _isDrawingValidContent;

  /// 实时覆盖层绘制钩子（用于未栅格化的贴纸、文本、形状等）
  /// Real-time overlay painter hook (e.g. for active stickers / text / shapes)
  void Function(Canvas canvas, Size size)? activeOverlayPainter;

  /// 获取当前步骤索引
  ///
  /// Get current step index
  int get currentIndex => activeLayer.value?.currentIndex ?? 0;

  /// 获取所有图层的总历史索引，用于缓存验证
  int get totalCurrentIndex =>
      layers.fold(0, (sum, layer) => sum + layer.currentIndex);

  /// 获取当前画笔颜色
  ///
  /// Get current brush color
  Color get getColor => drawConfig.value.color;

  bool _isNavigating = false;
  bool _isZooming = false;
  bool _isPanning = false;
  int _pointerCount = 0;

  /// Whether the canvas is currently being navigated (pinch-to-zoom, pan, rotate).
  /// When true, all drawing, shape creation, lasso, eraser, and editing actions are disabled.
  bool get isNavigating => _isNavigating;
  set isNavigating(bool val) {
    if (_isNavigating != val) {
      _isNavigating = val;
      if (val && hasPaintingContent) {
        cancelDraw();
      }
      notifyListeners();
    }
  }

  /// Whether pinch-to-zoom is actively modifying canvas scale
  bool get isZooming => _isZooming;
  set isZooming(bool val) {
    if (_isZooming != val) {
      _isZooming = val;
      if (val && hasPaintingContent) {
        cancelDraw();
      }
      notifyListeners();
    }
  }

  /// Whether 2-finger panning is actively moving canvas
  bool get isPanning => _isPanning;
  set isPanning(bool val) {
    if (_isPanning != val) {
      _isPanning = val;
      if (val && hasPaintingContent) {
        cancelDraw();
      }
      notifyListeners();
    }
  }

  /// Number of active pointers currently on the canvas
  int get pointerCount => _pointerCount;

  /// Update comprehensive navigation state in one call
  void setNavigationState({
    required bool isNavigating,
    bool isZooming = false,
    bool isPanning = false,
    int pointerCount = 0,
  }) {
    bool changed = false;
    if (_isNavigating != isNavigating) {
      _isNavigating = isNavigating;
      changed = true;
    }
    if (_isZooming != isZooming) {
      _isZooming = isZooming;
      changed = true;
    }
    if (_isPanning != isPanning) {
      _isPanning = isPanning;
      changed = true;
    }
    if (_pointerCount != pointerCount) {
      _pointerCount = pointerCount;
      drawConfig.value = drawConfig.value.copyWith(fingerCount: pointerCount);
      changed = true;
    }
    if (isNavigating && hasPaintingContent) {
      cancelDraw();
    }
    if (changed) {
      notifyListeners();
    }
  }

  /// 能否开始绘制（严格单指触摸，且绝无缩放/平移/导航手势活动时）
  ///
  /// Whether drawing can start (strictly exactly one finger and no zoom/pan/navigation active)
  bool get couldStartDraw =>
      _pointerCount <= 1 &&
      drawConfig.value.fingerCount <= 1 &&
      !_isNavigating &&
      !_isZooming &&
      !_isPanning;

  /// 能否进行绘制（严格单指触摸，且绝无缩放/平移/导航手势活动时）
  ///
  /// Whether drawing is allowed (strictly exactly one finger and no zoom/pan/navigation active)
  bool get couldDrawing =>
      _pointerCount <= 1 &&
      drawConfig.value.fingerCount <= 1 &&
      !_isNavigating &&
      !_isZooming &&
      !_isPanning;

  /// 是否有正在绘制的内容
  ///
  /// Whether there is content being drawn
  bool get hasPaintingContent =>
      drawingContent != null || eraserContent != null;

  /// 获取绘制开始点
  ///
  /// Get drawing start point
  Offset? get startPoint => _startPoint;

  /// Content was moved from outside (canvas resize): forget every raster
  /// cache built for the old layout and adopt [newSize].
  void resetAfterContentShift(Size newSize) {
    _invalidateRasterCache();
    drawConfig.value = drawConfig.value.copyWith(size: newSize);
    updateSnapshot();
  }

  /// Set drawing board size
  void setBoardSize(Size? size) {
    final Size? oldSize = drawConfig.value.size;
    drawConfig.value = drawConfig.value.copyWith(size: size);
    if (size != null &&
        !size.isEmpty &&
        (oldSize != size || realTimeSnapshot.value == null)) {
      updateSnapshot();
    }
  }

  /// Explicitly clear and nullify the drawing board size, forcing LayoutConstraints to regenerate metrics.
  void clearBoardSize() {
    drawConfig.value = DrawConfig(
      contentType: drawConfig.value.contentType,
      angle: drawConfig.value.angle,
      blendMode: drawConfig.value.blendMode,
      color: drawConfig.value.color,
      colorFilter: drawConfig.value.colorFilter,
      filterQuality: drawConfig.value.filterQuality,
      imageFilter: drawConfig.value.imageFilter,
      invertColors: drawConfig.value.invertColors,
      isAntiAlias: drawConfig.value.isAntiAlias,
      maskFilter: drawConfig.value.maskFilter,
      shader: drawConfig.value.shader,
      strokeCap: drawConfig.value.strokeCap,
      strokeJoin: drawConfig.value.strokeJoin,
      strokeWidth: drawConfig.value.strokeWidth,
      style: drawConfig.value.style,
      size: null, // Wipe the size clean!
    );
  }

  /// Scales all content across all layers by scaleX and scaleY.
  /// Used when adapting coordinate spaces across different screen geometries.
  void scaleContent(double scaleX, double scaleY) {
    if (scaleX <= 0 || scaleY <= 0) return;
    final double strokeScale = (scaleX + scaleY) / 2.0;
    for (final layer in layers) {
      for (final content in layer.history) {
        _scalePaintContent(content, scaleX, scaleY, strokeScale);
      }
    }
  }

  static void _scalePaintContent(
    PaintContent content,
    double scaleX,
    double scaleY,
    double strokeScale,
  ) {
    if (content is StraightLine) {
      if (content.startPoint != null) {
        content.startPoint = Offset(
          content.startPoint!.dx * scaleX,
          content.startPoint!.dy * scaleY,
        );
      }
      if (content.endPoint != null) {
        content.endPoint = Offset(
          content.endPoint!.dx * scaleX,
          content.endPoint!.dy * scaleY,
        );
      }
      content.paint = content.paint.copyWith(
        strokeWidth: (content.paint.strokeWidth * strokeScale).clamp(1.0, 50.0),
      );
    } else if (content is Circle) {
      content.center = Offset(
        content.center.dx * scaleX,
        content.center.dy * scaleY,
      );
      content.radius = content.radius * scaleX;
      content.startPoint = Offset(
        content.startPoint.dx * scaleX,
        content.startPoint.dy * scaleY,
      );
      content.endPoint = Offset(
        content.endPoint.dx * scaleX,
        content.endPoint.dy * scaleY,
      );
      content.paint = content.paint.copyWith(
        strokeWidth: (content.paint.strokeWidth * strokeScale).clamp(1.0, 50.0),
      );
    } else if (content is SmoothLine) {
      content.points = content.points
          .map((p) => Offset(p.dx * scaleX, p.dy * scaleY))
          .toList();
      content.strokeWidthList = content.strokeWidthList
          .map((sw) => (sw * strokeScale).clamp(1.0, 50.0))
          .toList();
      content.paint = content.paint.copyWith(
        strokeWidth: (content.paint.strokeWidth * strokeScale).clamp(1.0, 50.0),
      );
    } else if (content is Rectangle) {
      if (content.startPoint != null) {
        content.startPoint = Offset(
          content.startPoint!.dx * scaleX,
          content.startPoint!.dy * scaleY,
        );
      }
      if (content.endPoint != null) {
        content.endPoint = Offset(
          content.endPoint!.dx * scaleX,
          content.endPoint!.dy * scaleY,
        );
      }
      content.paint = content.paint.copyWith(
        strokeWidth: (content.paint.strokeWidth * strokeScale).clamp(1.0, 50.0),
      );
    } else if (content is SimpleLine) {
      if (content.startPoint != null) {
        content.startPoint = Offset(
          content.startPoint!.dx * scaleX,
          content.startPoint!.dy * scaleY,
        );
      }
      if (content.endPoint != null) {
        content.endPoint = Offset(
          content.endPoint!.dx * scaleX,
          content.endPoint!.dy * scaleY,
        );
      }
      content.paint = content.paint.copyWith(
        strokeWidth: (content.paint.strokeWidth * strokeScale).clamp(1.0, 50.0),
      );
    } else if (content is FreehandLine) {
      if (content.points != null) {
        content.points = content.points!
            .map((p) => Offset(p.dx * scaleX, p.dy * scaleY))
            .toList();
        final newPath = DrawPath();
        for (int i = 0; i < content.points!.length; i++) {
          final pt = content.points![i];
          if (i == 0) {
            newPath.moveTo(pt.dx, pt.dy);
          } else {
            newPath.lineTo(pt.dx, pt.dy);
          }
        }
        content.path = newPath;
      }
      content.paint = content.paint.copyWith(
        strokeWidth: (content.paint.strokeWidth * strokeScale).clamp(1.0, 50.0),
      );
    }
  }

  /// 更新手指计数
  void updatePointerCount(int count) {
    _pointerCount = count;
    drawConfig.value = drawConfig.value.copyWith(fingerCount: count);
    if (count >= 2) {
      _isNavigating = true;
      if (hasPaintingContent) {
        cancelDraw();
      }
    } else {
      _isNavigating = false;
      _isZooming = false;
      _isPanning = false;
    }
    notifyListeners();
  }

  /// 增加手指计数（手指按下时调用）
  ///
  /// Increment finger count (called when finger is pressed down)
  void addFingerCount(Offset offset) {
    final int newCount = drawConfig.value.fingerCount + 1;
    _pointerCount = newCount;
    drawConfig.value = drawConfig.value.copyWith(fingerCount: newCount);
    if (newCount >= 2) {
      _isNavigating = true;
      if (hasPaintingContent) {
        cancelDraw();
      }
    }
    notifyListeners();
  }

  /// 减少手指计数（手指抬起时调用）
  ///
  /// Decrement finger count (called when finger is released)
  void reduceFingerCount(Offset offset) {
    if (drawConfig.value.fingerCount <= 0) {
      _pointerCount = 0;
      _isNavigating = false;
      _isZooming = false;
      _isPanning = false;
      return;
    }

    final int newCount = drawConfig.value.fingerCount - 1;
    _pointerCount = newCount;
    drawConfig.value = drawConfig.value.copyWith(fingerCount: newCount);
    if (newCount <= 1) {
      _isNavigating = false;
      _isZooming = false;
      _isPanning = false;
    }
    notifyListeners();
  }

  /// 重置手指计数
  ///
  /// Reset finger count and navigation state
  void resetFingerCount() {
    _pointerCount = 0;
    _isNavigating = false;
    _isZooming = false;
    _isPanning = false;
    if (drawConfig.value.fingerCount != 0) {
      drawConfig.value = drawConfig.value.copyWith(fingerCount: 0);
    }
    notifyListeners();
  }

  /// 设置绘制样式
  ///
  /// Set drawing style
  void setStyle({
    BlendMode? blendMode,
    Color? color,
    ColorFilter? colorFilter,
    FilterQuality? filterQuality,
    ui.ImageFilter? imageFilter,
    bool? invertColors,
    bool? isAntiAlias,
    MaskFilter? maskFilter,
    Shader? shader,
    StrokeCap? strokeCap,
    StrokeJoin? strokeJoin,
    double? strokeMiterLimit,
    double? strokeWidth,
    double? strength,
    double? tolerance,
    PaintingStyle? style,
  }) {
    GlobalToolState.instance.setStyle(
      blendMode: blendMode,
      color: color,
      colorFilter: colorFilter,
      filterQuality: filterQuality,
      imageFilter: imageFilter,
      invertColors: invertColors,
      isAntiAlias: isAntiAlias,
      maskFilter: maskFilter,
      shader: shader,
      strokeCap: strokeCap,
      strokeJoin: strokeJoin,
      strokeWidth: strokeWidth,
      strength: strength,
      tolerance: tolerance,
      style: style,
    );
  }

  /// 设置绘制内容类型（如SimpleLine、Eraser等）
  ///
  /// Set drawing content type (such as SimpleLine, Eraser, etc.)
  void setPaintContent(PaintContent content) {
    GlobalToolState.instance.setPaintContent(content);
    if (content is BlurContent || content is SmudgeContent) {
      prepareSnapshot();
    }
  }

  /// Safely releases native GPU image textures and render caches associated with a PaintContent
  static void disposeContentResources(PaintContent content) {
    content.clearRenderCache();
    if (content is FillContent) {
      final img = content.image;
      content.image = null;
      try {
        img?.dispose();
      } catch (_) {}
    } else if (content is SmudgeContent) {
      content.releaseWorkingBuffers();
      final img = content.image;
      content.image = null;
      try {
        img?.dispose();
      } catch (_) {}
    } else if (content is BlurContent) {
      content.releaseWorkingBuffers();
      final img = content.image;
      content.image = null;
      try {
        img?.dispose();
      } catch (_) {}
    } else if (content is ImageContent) {
      final img = content.image;
      content.image = null;
      try {
        img?.dispose();
      } catch (_) {}
    } else if (content is ShapeStickerContent) {
      disposeContentResources(content.child);
    } else if (content is OffsetContent) {
      disposeContentResources(content.child);
    } else if (content is ClippedContent) {
      disposeContentResources(content.child);
    } else if (content is MirrorContent) {
      disposeContentResources(content.child);
    } else if (content is QuadMirrorContent) {
      disposeContentResources(content.child);
    } else if (content is RadialContent) {
      disposeContentResources(content.child);
    } else if (content is GroupContent) {
      for (final child in content.children) {
        disposeContentResources(child);
      }
    } else if (content is ClippedHistoryContent) {
      for (final child in content.history) {
        disposeContentResources(child);
      }
    }
  }

  void _discardHistoryRange(LayerData layer, int start, int end) {
    if (end > start && start >= 0 && end <= layer.history.length) {
      final discarded = layer.history.sublist(start, end);
      layer.history.removeRange(start, end);
      for (final c in discarded) {
        disposeContentResources(c);
      }
    }
  }

  /// 添加一条绘制内容到历史记录
  ///
  /// Add a drawing content to history
  void addContent(PaintContent content) {
    if (activeLayer.value == null ||
        !activeLayer.value!.isVisible ||
        activeLayer.value!.isLocked)
      return;
    final LayerData layer = activeLayer.value!;

    final int hisLen = layer.history.length;
    if (hisLen > layer.currentIndex) {
      _discardHistoryRange(layer, layer.currentIndex, hisLen);
      if (layer.sessionStartIndex > layer.currentIndex) {
        layer.sessionStartIndex = layer.currentIndex;
      }
    }
    layer.history.add(content);
    layer.currentIndex++;
    _invalidateRasterCache();
    _refreshDeep();
    updateSnapshot();
    notifyListeners();
  }

  /// 将填充内容插入到线条下方（保持线条在填充层之上）
  ///
  /// Insert fill content underneath stroke outlines on the active layer
  void insertFillContent(FillContent content) {
    if (activeLayer.value == null ||
        !activeLayer.value!.isVisible ||
        activeLayer.value!.isLocked)
      return;
    final LayerData layer = activeLayer.value!;

    final int hisLen = layer.history.length;
    if (hisLen > layer.currentIndex) {
      _discardHistoryRange(layer, layer.currentIndex, hisLen);
      if (layer.sessionStartIndex > layer.currentIndex) {
        layer.sessionStartIndex = layer.currentIndex;
      }
    }

    // Find the insert position: before non-fill drawing contents (so strokes stay on top)
    int insertIndex = layer.currentIndex;
    while (insertIndex > 0 && layer.history[insertIndex - 1] is! FillContent) {
      insertIndex--;
    }

    layer.history.insert(insertIndex, content);
    layer.currentIndex++;
    _invalidateRasterCache();
    _refreshDeep();
    updateSnapshot();
    notifyListeners();
  }

  /// 将内容插入到历史记录底层（作为背景/底层参考），不破坏已有绘制
  ///
  /// Insert content at the base of history (underneath existing drawings)
  void insertContentAsBase(PaintContent content) {
    if (activeLayer.value == null ||
        !activeLayer.value!.isVisible ||
        activeLayer.value!.isLocked)
      return;
    final LayerData layer = activeLayer.value!;

    layer.history.insert(0, content);
    layer.currentIndex++;
    _invalidateRasterCache();
    _refreshDeep();
    updateSnapshot();
    notifyListeners();
  }

  /// Sets or updates a dedicated Video Layer for this frame.
  ///
  /// Video frames are isolated on a dedicated 'Video Layer' at the bottom of the layer stack
  /// and locked by default to protect the video reference from accidental brush/eraser modifications.
  /// An active, unlocked 'Drawing' layer is positioned above it, enabling rotoscoping, tracing,
  /// and drawing directly over the video frames.
  void setVideoLayer(
    PaintContent content, {
    bool updateCanvasSnapshot = true,
    bool notify = true,
  }) {
    // 1. Check if a video layer already exists
    LayerData? videoLayer;
    for (final l in layers) {
      if (l.name == 'Video Layer' || l.id.startsWith('video_layer_')) {
        videoLayer = l;
        break;
      }
    }

    if (videoLayer != null) {
      final oldContents = List<PaintContent>.from(videoLayer.history);
      videoLayer.history = [content];
      for (final c in oldContents) {
        if (c != content) {
          disposeContentResources(c);
        }
      }
      videoLayer.currentIndex = 1;
      videoLayer.isLocked = true;
      videoLayer.isVisible = true;
    } else {
      // 2. Create new dedicated Video Layer
      videoLayer = LayerData(
        id: 'video_layer_${DateTime.now().microsecondsSinceEpoch}',
        name: 'Video Layer',
        isLocked: true,
        isVisible: true,
        history: [content],
        currentIndex: 1,
      );

      // Append at the bottom of the layer stack (rendered first)
      layers.add(videoLayer);
    }

    // 3. Ensure an active unlocked Drawing layer exists on top
    LayerData? drawingLayer;
    for (final l in layers) {
      if (l != videoLayer && !l.isLocked) {
        drawingLayer = l;
        break;
      }
    }

    if (drawingLayer == null) {
      drawingLayer = LayerData(
        id: 'layer_${DateTime.now().microsecondsSinceEpoch + 1}',
        name: 'Drawing',
        isLocked: false,
        isVisible: true,
      );
      layers.insert(0, drawingLayer); // Top layer in UI & render order
    }

    // Set drawing layer as active
    activeLayer.value = drawingLayer;

    // Refresh rendering and invalidate caches
    _invalidateRasterCache();
    _refreshDeep();
    if (updateCanvasSnapshot) {
      updateSnapshot();
    }
    if (notify) {
      notifyListeners();
    }
  }

  /// 检查画板是否包含除视频/背景/辅助线之外的用户绘制笔迹
  /// Check if canvas contains user drawing strokes beyond video/background/guide layers
  bool get hasUserDrawings {
    for (final layer in layers) {
      if (layer.isGuide ||
          layer.name == 'Video Layer' ||
          layer.id.startsWith('video_layer_')) {
        continue;
      }
      final effectiveHistory = layer.getEffectiveHistory();
      if (effectiveHistory.any((c) => c is! EmptyContent)) return true;
    }
    return false;
  }

  /// 批量添加多条绘制内容
  ///
  /// Add multiple drawing contents in batch
  void addContents(List<PaintContent> contents) {
    if (activeLayer.value == null ||
        !activeLayer.value!.isVisible ||
        activeLayer.value!.isLocked)
      return;
    final LayerData layer = activeLayer.value!;

    final int hisLen = layer.history.length;
    if (hisLen > layer.currentIndex) {
      _discardHistoryRange(layer, layer.currentIndex, hisLen);
      if (layer.sessionStartIndex > layer.currentIndex) {
        layer.sessionStartIndex = layer.currentIndex;
      }
    }
    layer.history.addAll(contents);
    layer.currentIndex += contents.length;
    _invalidateRasterCache();
    _refreshDeep();
    updateSnapshot();
    notifyListeners();
  }

  /// 批量移除绘制内容（例如提取到选择工具中）
  ///
  /// Remove items from history (e.g. for extracting to a selection)
  void removeContents(Iterable<PaintContent> contents) {
    if (contents.isEmpty ||
        activeLayer.value == null ||
        !activeLayer.value!.isVisible ||
        activeLayer.value!.isLocked)
      return;
    final LayerData layer = activeLayer.value!;

    final int hisLen = layer.history.length;
    if (hisLen > layer.currentIndex) {
      _discardHistoryRange(layer, layer.currentIndex, hisLen);
    }

    // 移除指定的内容
    // Remove specified contents
    layer.history.removeWhere((content) => contents.contains(content));

    layer.currentIndex = layer.history.length;
    if (layer.sessionStartIndex > layer.currentIndex) {
      layer.sessionStartIndex = layer.currentIndex;
    }
    _invalidateRasterCache();
    _refreshDeep();
    updateSnapshot();
    notifyListeners();
  }

  /// 旋转画布（每次旋转90度）
  ///
  /// Rotate canvas (rotate 90 degrees each time)
  void turn() {
    drawConfig.value = drawConfig.value.copyWith(
      angle: (drawConfig.value.angle + 1) % 4,
    );
  }

  /// Tool used for the stroke being started instead of the selected one
  /// (stylus eraser end / side button). Only read inside [startDraw].
  PaintContent? _strokeToolOverride;

  /// Starts one stroke with [tool] without changing the selected tool, so
  /// the toolbar, ruler and next strokes are untouched.
  void startDrawWithTool(
    PaintContent tool,
    Offset startPointRaw, [
    double? pressure,
    Duration? timeStamp,
  ]) {
    _strokeToolOverride = tool;
    try {
      startDraw(startPointRaw, pressure, timeStamp);
    } finally {
      _strokeToolOverride = null;
    }
  }

  /// 开始绘制
  ///
  /// Start drawing
  void startDraw(
    Offset startPointRaw, [
    double? pressure,
    Duration? timeStamp,
  ]) {
    _resetStabilizer();
    final PaintContent tool = _strokeToolOverride ?? _paintContent;
    if (activeLayer.value == null ||
        !activeLayer.value!.isVisible ||
        activeLayer.value!.isLocked) {
      return;
    }

    if (activeLayer.value!.currentIndex == 0 && tool is Eraser) {
      return;
    }

    _clearActiveStrokeBacking();
    _startPointRaw = startPointRaw;
    _lastPointRaw = startPointRaw;
    final Offset startPoint = rulerConfig.value.projectPoint(
      startPointRaw,
      null,
    );
    _startPoint = startPoint;

    PaintContent? newContent;

    if (tool is Eraser) {
      newContent = tool.copy();
      newContent.paint = drawConfig.value.paint.copyWith();
      newContent.startDraw(startPoint);
      eraserContent = newContent;
      try {
        cachedImage?.dispose();
      } catch (_) {}
      cachedImage = null;
      _refresh();
      _refreshDeep();
    } else if (tool is Eyedropper) {
      newContent = tool.copy();
      newContent.paint = drawConfig.value.paint;
      newContent.startDraw(startPoint);
      _takeSnapshot(startPoint, forEyedropper: true);
      drawingContent = newContent;
    } else if (tool is BlurContent) {
      newContent = tool.copy();
      final blur = newContent as BlurContent;
      blur.strength = drawConfig.value.strength;
      blur.paint = drawConfig.value.paint.copyWith();
      blur.onRepaint = () {
        _refresh();
      };
      blur.alphaLock =
          (activeLayer.value?.alphaLock ?? false) ? RasterAlphaLock() : null;
      final Size? canvasSize = drawConfig.value.size;
      if (canvasSize != null) {
        blur.canvasSize = canvasSize;
        final ui.Image? snapshot = generateActiveLayerSnapshotSync(canvasSize);
        if (snapshot != null) {
          blur.setImageData(snapshot, canvasSize);
          if (_cachedRgbaMatches(snapshot)) {
            blur.setRgbaData(
              cachedRgbaData!,
              cachedRgbaWidth!,
              cachedRgbaHeight!,
              canvasSize,
            );
          }
        }
      }
      blur.startDrawWithPressure(startPoint, pressure ?? 1.0);
      drawingContent = blur;
      try {
        cachedImage?.dispose();
      } catch (_) {}
      cachedImage = null;
      _refresh();
      _refreshDeep();
    } else if (tool is SmudgeContent) {
      newContent = tool.copy();
      final smudge = newContent as SmudgeContent;
      smudge.strength = drawConfig.value.strength;
      smudge.paint = drawConfig.value.paint.copyWith();
      smudge.onRepaint = () {
        _refresh();
      };
      smudge.alphaLock =
          (activeLayer.value?.alphaLock ?? false) ? RasterAlphaLock() : null;
      final Size? canvasSize = drawConfig.value.size;
      if (canvasSize != null) {
        smudge.canvasSize = canvasSize;
        final ui.Image? snapshot = generateActiveLayerSnapshotSync(canvasSize);
        if (snapshot != null) {
          smudge.setImageData(snapshot, canvasSize);
          if (_cachedRgbaMatches(snapshot)) {
            smudge.setRgbaData(
              cachedRgbaData!,
              cachedRgbaWidth!,
              cachedRgbaHeight!,
              canvasSize,
            );
          }
        }
      }
      smudge.startDrawWithPressure(startPoint, pressure ?? 1.0);
      drawingContent = smudge;
      try {
        cachedImage?.dispose();
      } catch (_) {}
      cachedImage = null;
      _refresh();
      _refreshDeep();
    } else if (tool is FillContent) {
      newContent = tool.copy();
      newContent.paint = drawConfig.value.paint.copyWith();
      newContent.startDraw(startPoint);
      drawingContent = newContent;
      _isDrawingValidContent = true;
    } else {
      newContent = tool.copy();
      newContent.paint = drawConfig.value.paint;
      if (activeLayer.value!.alphaLock && newContent is! Lasso) {
        // Marks the stroke as alpha-locked (see isAlphaLockedContent).
        newContent.paint = newContent.paint.copyWith(
          blendMode: BlendMode.srcATop,
        );
      }
      newContent.startDraw(startPoint);
      drawingContent = newContent;
      if (isAlphaLockedContent(newContent) || liveClipGroup != null) {
        // Like the eraser: the deep painter must drop the active layer so
        // the surface painter can composite it with the live stroke.
        _refresh();
        _refreshDeep();
      }
    }

    if (stabilizerStrength > 0.0 && isStabilizableContent(newContent)) {
      _stabilizing = true;
      _lastFingerRaw = startPointRaw;
      _stabilizer.begin(
        startPointRaw,
        stabilizerStrength,
        _stabilizerMicros(timeStamp),
        pressure,
      );
    }

    // Wrap in MirrorContent if mirroring
    if (rulerConfig.value.type == RulerType.mirror &&
        newContent is! Eyedropper) {
      if (newContent == eraserContent) {
        eraserContent = MirrorContent(
          newContent,
          rulerConfig.value.center,
          rulerConfig.value.angle,
        );
      } else {
        drawingContent = MirrorContent(
          newContent,
          rulerConfig.value.center,
          rulerConfig.value.angle,
        );
      }
    } else if (rulerConfig.value.type == RulerType.quadMirror &&
        newContent is! Eyedropper) {
      if (newContent == eraserContent) {
        eraserContent = QuadMirrorContent(
          newContent,
          rulerConfig.value.center,
          rulerConfig.value.angle,
        );
      } else {
        drawingContent = QuadMirrorContent(
          newContent,
          rulerConfig.value.center,
          rulerConfig.value.angle,
        );
      }
    }
  }

  /// 执行填充操作
  Future<void> _drawFill(Offset startPoint) async {
    try {
      final Size? size = drawConfig.value.size;
      if (size == null || size.isEmpty || size.width <= 0 || size.height <= 0) {
        return;
      }

      // Alpha lock: a fill may only recolour pixels the active layer already
      // has, never add new ones.
      final bool alphaLocked = activeLayer.value?.alphaLock ?? false;

      // 1. Priority 1: Check if user tapped inside any closed shape on the active layer
      if (activeLayer.value != null &&
          activeLayer.value!.isVisible &&
          !activeLayer.value!.isLocked) {
        final LayerData layer = activeLayer.value!;
        final PaintContent? hitShape = _findHitClosedShape(layer, startPoint);
        if (hitShape != null) {
          final Color newColor = drawConfig.value.color;
          final Color? oldColor =
              hitShape.fillColor ??
              (hitShape is ShapeStickerContent
                  ? hitShape.child.fillColor
                  : null);

          // An unfilled shape interior is transparent: filling it would add
          // pixels, which alpha lock forbids. Recolouring a filled one is fine.
          if (alphaLocked && oldColor == null) {
            onAlphaLockFillBlocked?.call();
            return;
          }

          hitShape.fillColor = newColor;
          if (hitShape is ShapeStickerContent) {
            hitShape.child.fillColor = newColor;
          }

          final int hitIdx = layer.history.indexOf(hitShape);
          final ShapeFillContent shapeFillContent = ShapeFillContent(
            targetShape: hitShape,
            oldFillColor: oldColor,
            newFillColor: newColor,
            targetIndex: hitIdx,
          );
          addContent(shapeFillContent);
          return;
        }

        // Priority 1.5: If user tapped directly on a SimpleLine (straight vector line),
        // recolor it immediately in O(1) without requiring rasterization.
        final PaintContent? hitStroke = _findHitContent(layer, startPoint);
        if (hitStroke is SimpleLine) {
          final Color newColor = drawConfig.value.color;
          if (hitStroke.paint.color != newColor) {
            final Color oldColor = hitStroke.paint.color;
            hitStroke.paint.color = newColor;
            final int hitIdx = layer.history.indexOf(hitStroke);
            final StrokeRecolorContent recolorContent = StrokeRecolorContent(
              targetItem: hitStroke,
              oldColor: oldColor,
              newColor: newColor,
              targetIndex: hitIdx,
            );
            addContent(recolorContent);
          }
          return;
        }
      }

      final int width = size.width.round();
      final int height = size.height.round();
      if (width <= 0 || height <= 0) return;

      // 2. Perform high-precision flood fill (handles enclosed fills, narrow/small loops, and raster/stroke recoloring)
      final ui.PictureRecorder recorder = ui.PictureRecorder();
      final Canvas canvas = Canvas(
        recorder,
        Rect.fromLTWH(0, 0, width.toDouble(), height.toDouble()),
      );

      canvas.saveLayer(Offset.zero & size, Paint());

      compositeLayers(
        canvas,
        Offset.zero & size,
        layers,
        drawContent: (c, layer) => layer.drawHistory(c, size, true),
      );

      canvas.restore();

      final ui.Picture picture = recorder.endRecording();
      final ui.Image snapshotImage;
      try {
        snapshotImage = await picture.toImage(width, height);
      } finally {
        try {
          picture.dispose();
        } catch (_) {}
      }

      final FloodFillResult? fillResult;
      try {
        fillResult = await FloodFill.fillWithResult(
          image: snapshotImage,
          startPoint: startPoint,
          fillColor: drawConfig.value.color,
          tolerance: fillTolerance,
        );
      } finally {
        try {
          snapshotImage.dispose();
        } catch (_) {}
      }

      if (fillResult != null) {
        // Underneath fills cover transparent pixels only; under alpha lock
        // they would be invisible, so skip them (no empty undo step).
        if (alphaLocked && fillResult.isUnderneath) {
          onAlphaLockFillBlocked?.call();
          return;
        }

        if (!fillResult.isUnderneath) {
          // This is a stroke re-color operation (e.g. open stroke tapped). If it's a vector stroke on the active layer,
          // re-color the vector stroke directly so vector undo/redo and clean rendering are preserved.
          if (activeLayer.value != null &&
              activeLayer.value!.isVisible &&
              !activeLayer.value!.isLocked) {
            final LayerData layer = activeLayer.value!;
            final PaintContent? hitStroke = _findHitContent(layer, startPoint);
            if (hitStroke != null) {
              final Color newColor = drawConfig.value.color;
              if (hitStroke.paint.color != newColor) {
                final Color oldColor = hitStroke.paint.color;
                hitStroke.paint.color = newColor;
                final int hitIdx = layer.history.indexOf(hitStroke);
                final StrokeRecolorContent recolorContent =
                    StrokeRecolorContent(
                      targetItem: hitStroke,
                      oldColor: oldColor,
                      newColor: newColor,
                      targetIndex: hitIdx,
                    );
                addContent(recolorContent);
                return;
              }
              return;
            }
          }
        }

        final FillContent content = FillContent.data(
          image: fillResult.image,
          // The flood region comes from all layers composited; the srcATop
          // marker clips the recolour to this layer's own pixels.
          paint: alphaLocked
              ? drawConfig.value.paint.copyWith(blendMode: BlendMode.srcATop)
              : drawConfig.value.paint.copyWith(),
          isUnderneath: fillResult.isUnderneath,
        );
        addContent(content);
      }
    } catch (e, stack) {
      debugPrint('Error in _drawFill: $e\n$stack');
    }
  }

  PaintContent? _findHitClosedShape(LayerData layer, Offset pt) {
    final int count = layer.currentIndex.clamp(0, layer.history.length);
    for (int i = count - 1; i >= 0; i--) {
      final item = layer.history[i];
      if (item is FillContent ||
          item is Eyedropper ||
          item is StrokeRecolorContent ||
          item is ShapeFillContent) {
        continue;
      }
      if (item.containsPoint(pt)) {
        return item;
      }
    }
    return null;
  }

  PaintContent? _findHitContent(LayerData layer, Offset pt) {
    final int count = layer.currentIndex.clamp(0, layer.history.length);
    for (int i = count - 1; i >= 0; i--) {
      final item = layer.history[i];
      if (item is FillContent ||
          item is Eyedropper ||
          item is StrokeRecolorContent ||
          item is ShapeFillContent)
        continue;
      if (_isPointOnContent(item, pt)) {
        return item;
      }
    }
    return null;
  }

  bool _isPointOnContent(PaintContent item, Offset pt) {
    final double baseWidth = item.paint.strokeWidth > 0
        ? item.paint.strokeWidth
        : 4.0;
    final double hitR = (baseWidth * 0.5 + 8.0);
    final double hitRSq = hitR * hitR;

    if (item is SimpleLine) {
      if (item.startPoint != null && item.endPoint != null) {
        return _distToSegmentSq(pt, item.startPoint!, item.endPoint!) <= hitRSq;
      }
    } else if (item is SmoothLine) {
      if (item.points.length == 1) {
        final double d = (pt - item.points.first).distanceSquared;
        return d <= hitRSq;
      }
      for (int i = 0; i < item.points.length - 1; i++) {
        final double w = i < item.strokeWidthList.length
            ? item.strokeWidthList[i]
            : baseWidth;
        final double r = (w * 0.5 + 8.0);
        if (_distToSegmentSq(pt, item.points[i], item.points[i + 1]) <= r * r) {
          return true;
        }
      }
      return false;
    } else if (item is FreehandLine) {
      final List<Offset>? pts = item.points;
      if (pts != null && pts.isNotEmpty) {
        if (pts.length == 1) {
          return (pt - pts.first).distanceSquared <= hitRSq;
        }
        for (int i = 0; i < pts.length - 1; i++) {
          if (_distToSegmentSq(pt, pts[i], pts[i + 1]) <= hitRSq) {
            return true;
          }
        }
        return false;
      }
    }

    // General path-based hit testing for all other shapes and brush lines
    final Path path = item.getPath();
    final Rect bounds = path.getBounds();
    if (bounds.isEmpty) return false;

    if (!bounds.inflate(hitR).contains(pt)) {
      return false;
    }

    if (item.paint.style == PaintingStyle.fill) {
      if (path.contains(pt)) return true;
    }

    // Stroke hit testing along path metrics
    for (final metric in path.computeMetrics()) {
      final double len = metric.length;
      if (len <= 0) continue;
      const double step = 5.0;
      for (double d = 0; d <= len; d += step) {
        final ui.Tangent? t = metric.getTangentForOffset(d);
        if (t != null) {
          final double dx = pt.dx - t.position.dx;
          final double dy = pt.dy - t.position.dy;
          if (dx * dx + dy * dy <= hitRSq) {
            return true;
          }
        }
      }
    }
    return false;
  }

  static double _distToSegmentSq(Offset p, Offset a, Offset b) {
    final double dx = b.dx - a.dx;
    final double dy = b.dy - a.dy;
    final double l2 = dx * dx + dy * dy;
    if (l2 == 0) {
      final double px = p.dx - a.dx;
      final double py = p.dy - a.dy;
      return px * px + py * py;
    }
    final double t = (((p.dx - a.dx) * dx + (p.dy - a.dy) * dy) / l2).clamp(
      0.0,
      1.0,
    );
    final double projX = a.dx + t * dx;
    final double projY = a.dy + t * dy;
    final double diffX = p.dx - projX;
    final double diffY = p.dy - projY;
    return diffX * diffX + diffY * diffY;
  }

  /// 准备画板快照并提取颜色
  ///
  /// Prepare UI snapshot for Eyedropper, Blur, and Smudge
  Future<void> _takeSnapshot(
    Offset startPoint, {
    bool forEyedropper = false,
  }) async {
    try {
      final BuildContext? context = forEyedropper
          ? painterKey.currentContext
          : drawingLayerKey.currentContext;
      if (context == null) return;

      final RenderObject? renderObject = context.findRenderObject();
      if (renderObject is! RenderRepaintBoundary) return;

      final ui.Image image = await renderObject.toImage(pixelRatio: 1.0);

      if (forEyedropper) {
        final ByteData? data;
        try {
          data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
          if (data == null) return;

          // 验证当前工具仍然是吸管
          if (drawingContent is Eyedropper) {
            (drawingContent as Eyedropper).setImageData(
              data.buffer.asUint8List(),
              image.width,
              image.height,
            );
            _refresh(); // 刷新绘制，展示预览
          }
        } finally {
          try {
            image.dispose();
          } catch (_) {}
        }
      } else {
        // Blur and Smudge use the whole snapshot image
        // Unwrap MirrorContent if present
        PaintContent? targetContent = drawingContent;
        if (targetContent is MirrorContent) {
          targetContent = targetContent.child;
        }

        if (targetContent is BlurContent) {
          targetContent.setImageData(image);
          _refresh();
        } else if (targetContent is SmudgeContent) {
          targetContent.setImageData(image);
          _refresh();
        }
      }
    } catch (e, stack) {
      debugPrint('获取画板快照失败: $e\n$stack');
    }
  }

  /// 获取画板完整图像（包含背景和所有内容）
  /// [backgroundColor] 背景颜色
  /// [maxDimension] 输出图片的最大边长，用于控制内存占用
  /// [additionalDraw] 如果提供，将在绘制完历史内容后调用，用于绘制贴纸等额外内容
  ///
  /// Capture full image of the drawing board (including background and all content)
  /// [backgroundColor] background color
  /// [maxDimension] maximum side length of the output image to control memory usage
  /// [additionalDraw] if provided, will be called after drawing history content
  Future<ui.Image?> captureFullImage({
    Color backgroundColor = Colors.white,
    double maxDimension = 2048.0,
    void Function(Canvas canvas, Size size)? additionalDraw,
    ui.Image? backgroundImage,
    double backgroundImageOpacity = 1.0,
    ui.Image? templateImage,
  }) async {
    final Size? size = drawConfig.value.size;
    if (size == null || size.isEmpty) return null;

    final double scale = maxDimension / max(size.width, size.height);
    final Size renderSize = size * scale;

    final ui.PictureRecorder recorder = ui.PictureRecorder();
    final Canvas canvas = Canvas(recorder, Offset.zero & renderSize);

    canvas.scale(scale);

    // Draw background
    canvas.drawRect(Offset.zero & size, Paint()..color = backgroundColor);

    // Draw background image if provided
    if (backgroundImage != null) {
      canvas.saveLayer(
        Offset.zero & size,
        Paint()..color = Colors.white.withValues(alpha: backgroundImageOpacity),
      );
      paintImage(
        canvas: canvas,
        rect: Offset.zero & size,
        image: backgroundImage,
        fit: BoxFit.cover,
      );
      canvas.restore();
    }

    // Draw template image if provided
    if (templateImage != null) {
      canvas.saveLayer(Offset.zero & size, Paint());
      paintImage(
        canvas: canvas,
        rect: Offset.zero & size,
        image: templateImage,
        fit: BoxFit.contain,
      );
      canvas.restore();
    }

    // Draw all layers
    compositeLayers(
      canvas,
      Offset.zero & size,
      layers,
      drawContent: (c, layer) {
        layer.drawHistory(c, size, false);

        // If this is the active layer and we are erasing, apply it here
        if (layer == activeLayer.value && eraserContent != null) {
          eraserContent?.draw(c, size, false);
        }

        // Alpha-locked strokes must composite inside their own layer.
        if (layer == activeLayer.value && isAlphaLockStrokeActive) {
          drawContentHonoringAlphaLock(drawingContent!, c, size, false);
        }
      },
    );

    // Active drawing (non-eraser)
    if (drawingContent != null &&
        eraserContent == null &&
        !isAlphaLockStrokeActive) {
      drawingContent?.draw(canvas, size, false);
    }

    // Stickers and other additional content
    if (additionalDraw != null) {
      additionalDraw(canvas, size);
    }

    final ui.Picture picture = recorder.endRecording();
    try {
      return await picture.toImage(
        renderSize.width.toInt(),
        renderSize.height.toInt(),
      );
    } finally {
      try {
        picture.dispose();
      } catch (_) {}
    }
  }

  /// 更新实时快照
  /// [additionalDraw] 如果提供，将在绘制完历史和实时内容后调用，用于绘制贴纸等额外内容
  ///
  /// Update real-time snapshot
  /// [additionalDraw] if provided, will be called after drawing history and real-time content
  bool _isUpdatingSnapshot = false;
  bool _hasPendingSnapshotUpdate = false;
  void Function(Canvas, Size)? _pendingAdditionalDraw;
  bool _pendingIncludeBackground = false;

  void _scheduleSnapshotUpdate() {
    if (!_mounted || _isLifecyclePaused) return;
    _snapshotDebounceTimer?.cancel();
    _snapshotDebounceTimer = Timer(const Duration(milliseconds: 90), () {
      _snapshotDebounceTimer = null;
      if (_mounted && !_isLifecyclePaused) {
        updateSnapshot();
      }
    });
  }

  void updateSnapshot({
    void Function(Canvas canvas, Size size)? additionalDraw,
    bool includeBackground = false,
  }) {
    _snapshotDebounceTimer?.cancel();
    _snapshotDebounceTimer = null;
    if (!_mounted || _isLifecyclePaused) return;
    final drawOverlay = additionalDraw ?? activeOverlayPainter;

    if (_isUpdatingSnapshot) {
      _hasPendingSnapshotUpdate = true;
      _pendingAdditionalDraw = drawOverlay;
      _pendingIncludeBackground = includeBackground;
      return;
    }

    final Size? size = drawConfig.value.size;
    if (size == null || size.isEmpty) return;

    _isUpdatingSnapshot = true;

    // Use a fixed resolution for the snapshot to ensure performance
    const double snapshotSize = 256.0;
    final double scale = snapshotSize / size.longestSide;
    final Size renderSize = size * scale;

    final ui.PictureRecorder recorder = ui.PictureRecorder();
    final Canvas canvas = Canvas(recorder, Offset.zero & renderSize);

    canvas.scale(scale);

    // Draw background if requested
    if (includeBackground) {
      canvas.drawRect(Offset.zero & size, Paint()..color = Colors.white);
    }

    // Deep layer (History)
    // To support BlendMode.clear efficiently, we wrap in a layer
    canvas.saveLayer(Offset.zero & size, Paint());

    // Deep layer (History) and Active drawing
    final activeLayer = this.activeLayer.value;

    compositeLayers(
      canvas,
      Offset.zero & size,
      layers,
      drawContent: (c, layer) {
        drawLayerCached(c, size, layer, false);

        // If this is the active layer, apply any active drawing or eraser
        if (layer == activeLayer) {
          if (drawingContent != null) {
            drawContentHonoringAlphaLock(drawingContent!, c, size, false);
          }
          if (eraserContent != null) {
            eraserContent?.draw(c, size, false);
          }
        }
      },
    );

    // Active sticker or additional overlay
    if (drawOverlay != null) {
      drawOverlay(canvas, size);
    }

    canvas.restore();

    final ui.Picture picture = recorder.endRecording();
    picture
        .toImage(renderSize.width.toInt(), renderSize.height.toInt())
        .then((img) {
          try {
            picture.dispose();
          } catch (_) {}
          if (!_mounted) {
            try {
              img.dispose();
            } catch (_) {}
            return;
          }
          final oldSnapshot = realTimeSnapshot.value;
          realTimeSnapshot.value = img;
          if (oldSnapshot != null && oldSnapshot != img) {
            try {
              oldSnapshot.dispose();
            } catch (_) {}
          }
          _isUpdatingSnapshot = false;
          if (_hasPendingSnapshotUpdate) {
            _hasPendingSnapshotUpdate = false;
            final pendingDraw = _pendingAdditionalDraw;
            final pendingBg = _pendingIncludeBackground;
            _pendingAdditionalDraw = null;
            updateSnapshot(
              additionalDraw: pendingDraw,
              includeBackground: pendingBg,
            );
          }
        })
        .catchError((e) {
          try {
            picture.dispose();
          } catch (_) {}
          _isUpdatingSnapshot = false;
          if (_hasPendingSnapshotUpdate) {
            _hasPendingSnapshotUpdate = false;
            final pendingDraw = _pendingAdditionalDraw;
            final pendingBg = _pendingIncludeBackground;
            _pendingAdditionalDraw = null;
            updateSnapshot(
              additionalDraw: pendingDraw,
              includeBackground: pendingBg,
            );
          }
        });
  }

  /// 取消绘制（不保存当前绘制内容）
  ///
  /// Cancel drawing (do not save current drawing content)
  void cancelDraw() {
    _resetStabilizer();
    _clearActiveStrokeBacking();
    _startPoint = null;
    _startPointRaw = null;
    _lastPointRaw = null;
    drawingContent = null;
    eraserContent = null;
    _pendingAdditionalDraw = null;
    _isDrawingValidContent = false;
    // A modifier / clip-group stroke made the deep painter skip layers; bring
    // them back (cheap when its cached picture is still valid).
    _refresh();
    _refreshDeep();
    notifyListeners();
  }

  /// 正在绘制（手指移动过程）
  ///
  /// Drawing in progress (finger moving process)
  void drawing(
    Offset nowPaintRaw, [
    double? pressure,
    Duration? timeStamp,
  ]) {
    if (!hasPaintingContent) {
      return;
    }

    if (drawingContent is FillContent) {
      if (_startPoint != null && (nowPaintRaw - _startPoint!).distance > 15.0) {
        cancelDraw();
        return;
      }
    }

    if (_stabilizing) {
      _lastFingerRaw = nowPaintRaw;
      nowPaintRaw = _stabilizer.filter(
        nowPaintRaw,
        _stabilizerMicros(timeStamp),
      );
      pressure = _stabilizer.filterPressure(pressure ?? 1.0);
    }

    _applyStrokePoint(nowPaintRaw, pressure);

    if (eraserContent != null) {
      _refresh();
      _refreshDeep();
    } else if (drawingContent is! SmudgeContent &&
        drawingContent is! BlurContent) {
      _refresh();
    }
  }

  /// Feeds one (already stabilized, if enabled) raw point into the active
  /// stroke through the ruler projection. Does not trigger a repaint.
  void _applyStrokePoint(Offset nowPaintRaw, double? pressure) {
    final List<Offset> route = rulerConfig.value.projectRoute(
      nowPaintRaw,
      _startPointRaw,
      _lastPointRaw,
    );
    _lastPointRaw = nowPaintRaw;

    _isDrawingValidContent = true;

    for (final Offset pt in route) {
      if (eraserContent != null) {
        eraserContent?.drawing(pt);
      } else if (drawingContent is SmudgeContent) {
        (drawingContent as SmudgeContent).drawingWithPressure(
          pt,
          pressure ?? 1.0,
        );
      } else if (drawingContent is BlurContent) {
        (drawingContent as BlurContent).drawingWithPressure(
          pt,
          pressure ?? 1.0,
        );
      } else {
        drawingContent?.drawing(pt);
      }
    }
  }

  /// Glides a stabilized stroke to the finger's lift point so the line never
  /// ends short of where the user lifted. Repaints once for the whole tail.
  void _finishStabilizedStroke() {
    final Offset? target = _lastFingerRaw;
    if (!_stabilizing || target == null || !_isDrawingValidContent) return;
    final double pressure = _stabilizer.pressure;
    final List<Offset> tail = _stabilizer.catchUp(target);
    if (tail.isEmpty) return;
    for (final Offset p in tail) {
      _applyStrokePoint(p, pressure);
    }
    if (eraserContent != null) {
      _refresh();
      _refreshDeep();
    } else if (drawingContent is! SmudgeContent &&
        drawingContent is! BlurContent) {
      _refresh();
    }
  }

  /// 结束绘制（手指抬起，保存绘制内容）
  ///
  /// End drawing (finger released, save drawing content)
  void endDraw() {
    if (!hasPaintingContent) {
      _resetStabilizer();
      return;
    }

    _finishStabilizedStroke();
    _resetStabilizer();

    if (!_isDrawingValidContent) {
      // 清理绘制内容
      _clearActiveStrokeBacking();
      _startPoint = null;
      _lastPointRaw = null;
      drawingContent = null;
      eraserContent = null;
      // See cancelDraw: restore layers the deep painter skipped.
      _refresh();
      _refreshDeep();
      return;
    }

    _isDrawingValidContent = false;

    final Offset? fillPt = _startPoint;
    _startPoint = null;
    _lastPointRaw = null;

    if (activeLayer.value != null &&
        activeLayer.value!.isVisible &&
        !activeLayer.value!.isLocked) {
      final LayerData currentLayer = activeLayer.value!;
      final int hisLen = currentLayer.history.length;

      final bool hadFutureTrim = hisLen > currentLayer.currentIndex;
      if (hadFutureTrim) {
        _discardHistoryRange(currentLayer, currentLayer.currentIndex, hisLen);
        if (currentLayer.sessionStartIndex > currentLayer.currentIndex) {
          currentLayer.sessionStartIndex = currentLayer.currentIndex;
        }
      }

      if (eraserContent != null) {
        currentLayer.history.add(eraserContent!);
        currentLayer.currentIndex = currentLayer.history.length;
        eraserContent = null;
        _trimHistoryIfNeeded(currentLayer);
        if (hadFutureTrim) {
          _invalidateRasterCache();
        } else {
          _invalidateCompositePictureOnly();
        }
      }

      if (drawingContent != null) {
        bool intercepted = false;

        if (drawingContent is FillContent) {
          intercepted = true;
          drawingContent = null;
          if (fillPt != null &&
              !_isNavigating &&
              !_isZooming &&
              !_isPanning &&
              _pointerCount <= 1 &&
              !isCurrentLayerLocked) {
            _drawFill(fillPt);
          }
        } else if (drawingContent is Eyedropper) {
          intercepted = true;
          final Color? color = (drawingContent as Eyedropper).pickedColor;
          drawingContent = null;
          if (color != null &&
              !_isNavigating &&
              !_isZooming &&
              !_isPanning &&
              _pointerCount <= 1) {
            setStyle(color: color);
          }
        } else if (drawingContent is Lasso) {
          intercepted = true;
          interceptDraw?.call(drawingContent!);
        } else if (interceptDraw != null) {
          intercepted = interceptDraw!(drawingContent!);
        }

        final PaintContent? committedItem = drawingContent;
        final bool isSmudge = committedItem is SmudgeContent;
        final bool isBlur = committedItem is BlurContent;
        if (!intercepted) {
          if (committedItem is SmudgeContent) {
            committedItem.finalizeStroke();
            if (committedItem.rgbaData != null &&
                committedItem.rgbaWidth != null &&
                committedItem.rgbaHeight != null) {
              cachedRgbaData = Uint8List.fromList(committedItem.rgbaData!);
              cachedRgbaWidth = committedItem.rgbaWidth;
              cachedRgbaHeight = committedItem.rgbaHeight;
            }
          } else if (committedItem is BlurContent) {
            committedItem.commitSnapshot();
            if (committedItem.rgbaData != null &&
                committedItem.rgbaWidth != null &&
                committedItem.rgbaHeight != null) {
              cachedRgbaData = Uint8List.fromList(committedItem.rgbaData!);
              cachedRgbaWidth = committedItem.rgbaWidth;
              cachedRgbaHeight = committedItem.rgbaHeight;
            }
          }
          currentLayer.history.add(committedItem!);
          currentLayer.currentIndex = currentLayer.history.length;

          // Release heavy working pixel buffers from all earlier raster states in layer history
          if (isSmudge || isBlur) {
            for (int i = 0; i < currentLayer.history.length - 1; i++) {
              final item = currentLayer.history[i];
              if (item is SmudgeContent) {
                item.releaseWorkingBuffers();
              } else if (item is BlurContent) {
                item.releaseWorkingBuffers();
              }
            }
          }
        }
        drawingContent = null;
        _clearActiveStrokeBacking();

        // 修剪历史记录，防止内存无限增长
        _trimHistoryIfNeeded(currentLayer);
        if (isSmudge || isBlur) {
          // Keep the committed pixels for the next smudge/blur stroke on this
          // layer (keyed to the layer state, so they are never reused for a
          // different layer or after any other edit).
          final Uint8List? keepRgba = intercepted ? null : cachedRgbaData;
          final int? keepW = cachedRgbaWidth;
          final int? keepH = cachedRgbaHeight;
          _invalidateRasterCache();
          if (keepRgba != null) {
            cachedRgbaData = keepRgba;
            cachedRgbaWidth = keepW;
            cachedRgbaHeight = keepH;
            _cachedRgbaKey = _activeLayerPixelKey();
          }
        } else if (!intercepted) {
          if (hadFutureTrim ||
              committedItem is FillContent ||
              committedItem is DeleteContent ||
              committedItem is StrokeRecolorContent ||
              committedItem is ShapeFillContent) {
            _invalidateRasterCache();
          } else {
            _invalidateCompositePictureOnly();
          }
        }
      }
    } else {
      eraserContent = null;
      drawingContent = null;
      _clearActiveStrokeBacking();
    }

    _refresh();
    _refreshDeep();
    _scheduleSnapshotUpdate();
    notifyListeners();
  }

  /// 限制可撤销步数（不删除画面内容）
  ///
  /// Caps how far back undo can go, WITHOUT deleting anything.
  ///
  /// A layer's `history` is not just an undo log — it IS the drawing:
  /// rendering replays `history[0..currentIndex)`. Removing old entries used
  /// to erase the user's earliest strokes from the canvas (and from the saved
  /// project) once a layer passed [maxHistorySteps] strokes. Instead, raise
  /// the undo floor (`sessionStartIndex`) so only the last [maxHistorySteps]
  /// actions are undoable while every stroke stays on the canvas.
  void _trimHistoryIfNeeded(LayerData layer) {
    final int floor = layer.currentIndex - maxHistorySteps;
    if (floor > layer.sessionStartIndex) {
      layer.sessionStartIndex = floor;
    }
  }

  /// 撤销上一步操作
  ///
  /// Undo the last operation
  void undo() {
    if (onUndo != null) {
      onUndo!();
      return;
    }
    final LayerData? layer = activeLayer.value;
    if (layer == null || layer.isLocked) return;

    _invalidateRasterCache();
    if (layer.currentIndex > layer.sessionStartIndex) {
      final int lastIndex = layer.currentIndex - 1;
      final item = layer.history[lastIndex];
      if (item is StrokeRecolorContent) {
        item.revert();
      } else if (item is ShapeFillContent) {
        item.revert();
      }
      layer.currentIndex = lastIndex;
      _refreshDeep();
      updateSnapshot();
      notifyListeners();
    }
  }

  /// 检查是否可以撤销
  ///
  /// Check if undo is available
  /// Returns true if possible
  bool canUndo() {
    if (onCanUndo != null) {
      return onCanUndo!();
    }
    final LayerData? layer = activeLayer.value;
    if (layer == null || layer.isLocked) return false;
    return layer.currentIndex > layer.sessionStartIndex;
  }

  /// 重做上一步撤销的操作
  ///
  /// Redo the last undone operation
  void redo() {
    if (onRedo != null) {
      onRedo!();
      return;
    }
    final LayerData? layer = activeLayer.value;
    if (layer == null || layer.isLocked) return;

    _invalidateRasterCache();
    if (layer.currentIndex < layer.history.length) {
      final item = layer.history[layer.currentIndex];
      if (item is StrokeRecolorContent) {
        item.apply();
      } else if (item is ShapeFillContent) {
        item.apply();
      }
      layer.currentIndex = layer.currentIndex + 1;
      _refreshDeep();
      updateSnapshot();
      notifyListeners();
    }
  }

  /// 检查是否可以重做
  ///
  /// Check if redo is available
  /// Returns true if possible
  bool canRedo() {
    if (onCanRedo != null) {
      return onCanRedo!();
    }
    final LayerData? layer = activeLayer.value;
    if (layer == null || layer.isLocked) return false;
    return layer.currentIndex < layer.history.length;
  }

  /// 清空画布所有内容
  ///
  /// Clear all content on the canvas
  void clear() {
    final LayerData? layer = activeLayer.value;
    if (layer == null || layer.isLocked) return;

    _invalidateRasterCache();
    final oldContents = List<PaintContent>.from(layer.history);
    layer.history.clear();
    for (final c in oldContents) {
      disposeContentResources(c);
    }
    layer.currentIndex = 0;
    layer.sessionStartIndex = 0;
    _refreshDeep();
    updateSnapshot();
    notifyListeners();
  }

  /// 检查是否可以清空
  ///
  /// Check if clear is available
  /// Returns true if possible
  bool canClear() {
    final LayerData? layer = activeLayer.value;
    if (layer == null || layer.isLocked) return false;
    return layer.history.isNotEmpty;
  }

  /// 获取当前活跃图层的有效历史记录（排除被DeleteContent删除的内容）
  /// Get effective history of the active layer (excluding items hidden by DeleteContent)
  List<PaintContent> getEffectiveHistory() {
    return activeLayer.value?.getEffectiveHistory() ?? <PaintContent>[];
  }

  /// 剪贴板，用于存储复制的内容
  ///
  /// Clipboard for storing copied content
  PaintContent? clipboard;

  /// 复制选择内容
  ///
  /// Copy selected content
  void copySelection(PaintContent content) {
    clipboard = content.copy();
    notifyListeners();
  }

  /// 剪切选择内容
  ///
  /// Cut selected content
  void cutSelection(PaintContent content) {
    copySelection(content);
    // The UI layer handles removing the active sticker after calling this.
  }

  /// 获取剪贴板内容（支持连续粘贴，每次粘贴由 UI 控制偏移）
  ///
  /// Get clipboard content
  PaintContent? getPastedContent() {
    if (clipboard == null) return null;
    return clipboard!.copy();
  }

  /// 获取完整的画板图片数据（包含背景）
  ///
  /// Get complete board image data (including background)
  Future<ByteData?> getImageData({
    ui.ImageByteFormat format = ui.ImageByteFormat.png,
    double? pixelRatio,
  }) async {
    try {
      final BuildContext? context = painterKey.currentContext;
      if (context == null) {
        debugPrint('画板未挂载，无法获取图片数据');
        return null;
      }

      final RenderObject? renderObject = context.findRenderObject();
      if (renderObject is! RenderRepaintBoundary) {
        debugPrint('渲染对象类型错误，期望 RenderRepaintBoundary');
        return null;
      }

      final double ratio = pixelRatio ?? View.of(context).devicePixelRatio;
      final ui.Image image = await renderObject.toImage(pixelRatio: ratio);
      try {
        return await image.toByteData(format: format);
      } finally {
        try {
          image.dispose();
        } catch (_) {}
      }
    } catch (e, stack) {
      debugPrint('获取图片数据失败: $e\n$stack');
      return null;
    }
  }

  /// 获取表层图片数据（仅绘制内容，不含背景）
  /// 更快速，使用缓存的图片数据
  ///
  /// Get surface image data (drawing content only, no background)
  /// Faster, uses cached image data
  Future<ByteData?> getSurfaceImageData({
    ui.ImageByteFormat format = ui.ImageByteFormat.png,
  }) async {
    try {
      final ui.Image? image = cachedImage;
      if (image == null) {
        debugPrint('缓存图片不存在，请先进行绘制或使用 getImageData()');
        return null;
      }
      return await image.toByteData(format: format);
    } catch (e, stack) {
      debugPrint('获取表层图片数据失败: $e\n$stack');
      return null;
    }
  }

  /// 获取画板内容的JSON列表
  ///
  /// Get JSON list of board content
  Future<List<Map<String, dynamic>>> getJsonList() async {
    // Collect JSON for all layers.
    // To remain partly compatible, we'll serialize ALL contents from all layers if we want.
    // However, for a true save system, we need to save the layers themselves.
    // For now we just return all contents from all layers inside a single list.
    final List<Map<String, dynamic>> out = [];
    for (final layer in layers) {
      int latestRasterIndex = -1;
      for (int j = layer.history.length - 1; j >= 0; j--) {
        if (layer.history[j] is SmudgeContent ||
            layer.history[j] is BlurContent) {
          latestRasterIndex = j;
          break;
        }
      }
      for (int j = 0; j < layer.history.length; j++) {
        final content = layer.history[j];
        if (content is! ImageContent &&
            (j == latestRasterIndex ||
                (content is! SmudgeContent && content is! BlurContent))) {
          await content.prepareExport();
        }
        out.add(content.toJson());
      }
    }
    return out;
  }

  /// 获取所有图层及其完整状态的JSON列表
  ///
  /// Get JSON list of all layers and their full state including history
  Future<List<Map<String, dynamic>>> getLayersConfig() async {
    final List<Map<String, dynamic>> out = [];
    // Yield to the event loop every ~8 ms. One frame can hold thousands of
    // strokes plus nested lasso stickers (ShapeSticker → ClippedHistory →
    // earlier stickers …); serialising it in one go blocked Android's main
    // thread (shared with Dart) and caused "Input dispatching timed out" ANRs.
    // `layers` is snapshotted because it may change during a yield; each
    // layer's history is already snapshotted via sublist below.
    final Stopwatch sliceTimer = Stopwatch()..start();
    for (final layer in List<LayerData>.of(layers)) {
      final List<Map<String, dynamic>> historyJson = [];
      final activeHistory = layer.history.sublist(
        0,
        layer.currentIndex.clamp(0, layer.history.length),
      );

      // Find latest raster content index (SmudgeContent or BlurContent)
      int latestRasterIndex = -1;
      for (int j = activeHistory.length - 1; j >= 0; j--) {
        if (activeHistory[j] is SmudgeContent ||
            activeHistory[j] is BlurContent) {
          latestRasterIndex = j;
          break;
        }
      }

      for (int j = 0; j < activeHistory.length; j++) {
        final content = activeHistory[j];
        // Only the latest raster snapshot needs base64 export!
        // Shadowed intermediate raster states do not need to bloat the JSON file.
        // ImageContent has its file path and does not need to decode images for export!
        if (content is! ImageContent &&
            (j == latestRasterIndex ||
                (content is! SmudgeContent && content is! BlurContent))) {
          await content.prepareExport();
        }
        historyJson.add(content.toJson());
        if (sliceTimer.elapsedMilliseconds >= 8) {
          await Future<void>.delayed(Duration.zero);
          sliceTimer.reset();
        }
      }
      out.add({
        'id': layer.id,
        'name': layer.name,
        'isVisible': layer.isVisible,
        'isLocked': layer.isLocked,
        'isGuide': layer.isGuide,
        // Only written when on, so existing projects serialise unchanged.
        if (layer.alphaLock) 'alphaLock': true,
        if (layer.clipToBelow) 'clipToBelow': true,
        'opacity': layer.opacity,
        'blendMode': layer.blendMode.index,
        'currentIndex': activeHistory.length,
        'history': historyJson,
      });
    }
    return out;
  }

  /// 强制刷新所有图层（在数据恢复后或图片水合后调用）
  ///
  /// Force refresh all layers (call after data restoration or image hydration)
  void forceRefreshLayers() {
    _invalidateRasterCache();
    _refreshDeep();
    _refresh();
  }

  /// 刷新表层画板（实时绘制层）
  ///
  /// Refresh surface board (real-time drawing layer)
  void _refresh() {
    painter?._refresh();
  }

  /// 刷新底层画板（历史记录层）
  ///
  /// Refresh deep layer board (history layer)
  void _refreshDeep() {
    realPainter?._refresh();
  }

  /// 销毁控制器，释放资源
  ///
  /// Dispose controller and release resources
  @override
  void dispose() {
    if (!_mounted) {
      return;
    }

    _snapshotDebounceTimer?.cancel();
    _snapshotDebounceTimer = null;
    _rasterBakeEpoch++;
    _clearActiveStrokeBacking();

    GlobalToolState.instance.toolConfig.removeListener(_onGlobalToolChange);

    final oldSnapshot = realTimeSnapshot.value;
    realTimeSnapshot.value = null;
    oldSnapshot?.dispose();

    cachedImage?.dispose();
    cachedImage = null;
    cachedPicture?.dispose();
    cachedPicture = null;
    for (final _LayerRasterEntry entry in _layerRasterCache.values) {
      try {
        entry.image?.dispose();
      } catch (_) {}
      entry.image = null;
    }
    _layerRasterCache.clear();

    for (final layer in layers) {
      for (final content in layer.history) {
        disposeContentResources(content);
      }
      layer.history.clear();
    }

    realTimeSnapshot.dispose();
    drawConfig.dispose();
    realPainter?.dispose();
    painter?.dispose();

    _mounted = false;

    super.dispose();
  }

  /// 刷新画板并通知监听者
  ///
  /// Refresh board and notify listeners
  void refresh() {
    cachedPicture?.dispose();
    cachedPicture = null;
    cachedImage?.dispose();
    cachedImage = null;
    painter?._refresh();
    notifyListeners();
  }
}

/// 画布刷新通知器
///
/// 用于控制CustomPainter的重绘
///
/// Canvas Repaint Notifier
///
/// Used to control repainting of CustomPainter
class RePaintNotifier extends ChangeNotifier {
  void _refresh() {
    notifyListeners();
  }
}

/// 绘制控制器提供者
///
/// 通过InheritedWidget共享DrawingController到子组件树
///
/// Drawing Controller Provider
///
/// Shares DrawingController to the widget tree via InheritedWidget
class DrawingControllerProvider extends InheritedWidget {
  const DrawingControllerProvider({
    super.key,
    required this.controller,
    required super.child,
  });

  final DrawingController controller;

  static DrawingController? maybeOf(BuildContext context) {
    return context
        .dependOnInheritedWidgetOfExactType<DrawingControllerProvider>()
        ?.controller;
  }

  @override
  bool updateShouldNotify(DrawingControllerProvider oldWidget) => false;
}

class _LayerRasterEntry {
  ui.Image? image;
  int upToIndex = 0;
  Size? size;
  bool baking = false;
}
