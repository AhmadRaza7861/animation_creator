import 'dart:convert';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';

import '../../paint_contents.dart';
import '../draw_path/draw_path.dart';
import '../drawing_controller.dart';
import '../paint_contents/freehand_line.dart' as brush;
import '../paint_contents/layer_data.dart';
import '../ruler/mirror_content.dart';
import '../ruler/radial_content.dart';

/// Canvas resize, anchored at the centre. Every point p becomes
/// `p * scale + delta` on a canvas of [newSize].
///
/// * Keep size (scale 1, like FlipaClip): drawings keep their size and move
///   to the centre. Vector parts that fall outside are kept and come back if
///   the canvas grows again.
/// * Fit ([fitScale]): the whole old canvas is scaled to fit inside the new
///   one, line widths included, and centred.
///
/// Full canvas pictures (fill, smudge, blur) are redrawn onto the new canvas.
///
/// Items keep their ids and their place in the history, so undo/redo, deleted
/// items and recolour/fill links keep working.
class CanvasShift {
  CanvasShift({
    required this.delta,
    required this.oldSize,
    required this.newSize,
    this.scale = 1.0,
  })  : _replaced = Map<PaintContent, PaintContent>.identity(),
        _done = Set<PaintContent>.identity(),
        _scaledPaints = Set<Paint>.identity();

  /// Shares the "already moved" sets with [parent], so an item reachable
  /// from two places (or two frames) is only moved once.
  CanvasShift._shared(
    CanvasShift parent, {
    required this.delta,
    required this.oldSize,
    required this.newSize,
    required this.scale,
  })  : _replaced = parent._replaced,
        _done = parent._done,
        _scaledPaints = parent._scaledPaints;

  final Offset delta;
  final Size oldSize;
  final Size newSize;

  /// Uniform size factor (1 = keep size).
  final double scale;

  final Map<PaintContent, PaintContent> _replaced;
  final Set<PaintContent> _done;
  final Set<Paint> _scaledPaints;

  bool get _scales => (scale - 1.0).abs() > 1e-9;

  /// Centre-anchored offset that moves a drawing from [from] to [to].
  static Offset centreDelta(Size from, Size to) => Offset(
        (to.width - from.width) / 2,
        (to.height - from.height) / 2,
      );

  /// Factor that makes the whole of [from] fit inside [to].
  static double fitScale(Size from, Size to) {
    if (from.width <= 0 || from.height <= 0) return 1.0;
    return math.min(to.width / from.width, to.height / from.height);
  }

  /// Offset that centres [from], scaled by [scale], on [to].
  static Offset scaledCentreDelta(Size from, Size to, double scale) => Offset(
        (to.width - from.width * scale) / 2,
        (to.height - from.height * scale) / 2,
      );

  /// Largest size with [ratio] (width / height) that fits in [box].
  static Size fit(Size box, double ratio) {
    if (box.width / box.height > ratio) {
      return Size(box.height * ratio, box.height);
    }
    return Size(box.width, box.width / ratio);
  }

  /// Moves every frame onto a [target] canvas (centre anchored); with
  /// [fitContent] the drawings are also scaled to fit. All old sizes are
  /// read first: the editor syncs a size change on one frame to the others,
  /// which would make later frames look already resized.
  static Future<void> shiftFrames(
    List<DrawingController> frames, {
    required Size target,
    required Size fallback,
    bool fitContent = false,
    bool Function()? isCancelled,
  }) async {
    final List<Size> from = <Size>[
      for (final DrawingController c in frames) c.drawConfig.value.size ?? fallback,
    ];
    CanvasShift? first;
    for (int i = 0; i < frames.length; i++) {
      if (isCancelled?.call() ?? false) return;
      final double s = fitContent ? fitScale(from[i], target) : 1.0;
      final Offset d = scaledCentreDelta(from[i], target, s);
      final CanvasShift shifter = first == null
          ? CanvasShift(delta: d, oldSize: from[i], newSize: target, scale: s)
          : CanvasShift._shared(first,
              delta: d, oldSize: from[i], newSize: target, scale: s);
      first ??= shifter;
      await shifter.shiftController(frames[i]);
    }
  }

  Future<void> shiftController(DrawingController controller) async {
    for (final LayerData layer in controller.layers) {
      await shiftLayer(layer);
    }
    controller.resetAfterContentShift(newSize);
  }

  Future<void> shiftLayer(LayerData layer) async {
    // Every entry, also redo entries past currentIndex.
    for (int i = 0; i < layer.history.length; i++) {
      layer.history[i] = await shift(layer.history[i]);
    }
  }

  /// Moves [c] once (identity tracked) and returns the item to keep, which
  /// is [c] itself or a replacement with the same id.
  Future<PaintContent> shift(PaintContent c) async {
    if (_done.contains(c)) return _replaced[c] ?? c;
    _done.add(c);
    if (_scales && _scaledPaints.add(c.paint)) {
      c.paint.strokeWidth = c.paint.strokeWidth * scale;
    }
    final PaintContent r = await _shiftOne(c);
    if (!identical(r, c)) {
      r
        ..id = c.id
        ..fillColor = c.fillColor;
      _done.add(r);
      _replaced[c] = r;
    }
    return r;
  }

  Offset _p(Offset o) => o * scale + delta;
  Offset? _pn(Offset? o) => o == null ? null : _p(o);
  List<Offset> _ps(List<Offset> pts) => <Offset>[for (final Offset o in pts) _p(o)];

  Future<PaintContent> _shiftOne(PaintContent c) async {
    final Offset d = delta;
    if (c is brush.FreehandLine) {
      c.points = _ps(c.points);
      c.clearRenderCache();
    } else if (c is FreehandLine) {
      c.path = shiftDrawPath(c.path, d, scale);
      final List<Offset>? pts = c.points;
      if (pts != null) c.points = _ps(pts);
      c.clearRenderCache();
    } else if (c is SmoothLine) {
      c.points = _ps(c.points);
      if (_scales) {
        c.strokeWidthList = <double>[for (final double w in c.strokeWidthList) w * scale];
      }
      c.clearRenderCache();
    } else if (c is SimpleLine) {
      c.startPoint = _pn(c.startPoint);
      c.endPoint = _pn(c.endPoint);
    } else if (c is StraightLine) {
      c.startPoint = _pn(c.startPoint);
      c.endPoint = _pn(c.endPoint);
    } else if (c is Rectangle) {
      c.startPoint = _pn(c.startPoint);
      c.endPoint = _pn(c.endPoint);
    } else if (c is DragShape) {
      c.startPoint = _pn(c.startPoint);
      c.endPoint = _pn(c.endPoint);
    } else if (c is Pentagon) {
      c.startPoint = _pn(c.startPoint);
      c.endPoint = _pn(c.endPoint);
    } else if (c is Heart) {
      c.startPoint = _pn(c.startPoint);
      c.endPoint = _pn(c.endPoint);
    } else if (c is CubeShape) {
      c.startPoint = _pn(c.startPoint);
      c.endPoint = _pn(c.endPoint);
    } else if (c is CylinderShape) {
      c.startPoint = _pn(c.startPoint);
      c.endPoint = _pn(c.endPoint);
    } else if (c is Circle) {
      c.center = _p(c.center);
      c.radius = c.radius * scale;
      c.startPoint = _p(c.startPoint);
      c.endPoint = _p(c.endPoint);
    } else if (c is Triangle) {
      c.startPoint = _p(c.startPoint);
      c.A = _p(c.A);
      c.B = _p(c.B);
      c.C = _p(c.C);
    } else if (c is Lasso) {
      final List<Offset>? pts = c.points;
      if (pts != null) c.points = _ps(pts);
    } else if (c is Eraser) {
      c.drawPath = shiftDrawPath(c.drawPath, d, scale);
    } else if (c is EraserHole) {
      return EraserHole(path: shiftDrawPath(c.path, d, scale), paint: c.paint);
    } else if (c is ImageContent) {
      if (c.size == Offset.zero) {
        // Drawn over the whole canvas: pin it to the old canvas area so it
        // isn't stretched to the new shape.
        c.size = Offset(oldSize.width, oldSize.height) * scale;
        c.startPoint = delta;
      } else {
        c.startPoint = _p(c.startPoint);
        c.size = c.size * scale;
      }
    } else if (c is TextContent) {
      c.offset = _p(c.offset); // centre; scaled around it
      c.scale = c.scale * scale;
    } else if (c is ShapeStickerContent) {
      c.offset = _p(c.offset); // centre; child is drawn relative to it
      c.scale = c.scale * scale;
    } else if (c is GroupContent) {
      c.boundsOffset = _p(c.boundsOffset);
      if (_scales) {
        // Children are relative to boundsOffset: scale only.
        final CanvasShift inner = CanvasShift._shared(this,
            delta: Offset.zero, oldSize: oldSize, newSize: newSize, scale: scale);
        c.children = <PaintContent>[
          for (final PaintContent child in c.children) await inner.shift(child),
        ];
      }
    } else if (c is OffsetContent) {
      final PaintContent child = await shift(c.child);
      if (!identical(child, c.child) || _scales) {
        return OffsetContent(child, c.shiftOffset * scale);
      }
    } else if (c is ClippedContent) {
      return ClippedContent(await shift(c.child), c.clipPath.transform(_matrix));
    } else if (c is ClippedHistoryContent) {
      for (int i = 0; i < c.history.length; i++) {
        c.history[i] = await shift(c.history[i]);
      }
      return ClippedHistoryContent(
        c.history,
        shiftDrawPath(c.clipPath, d, scale),
        Rect.fromPoints(_p(c.clipRect.topLeft), _p(c.clipRect.bottomRight)),
        canvasSize: c.canvasSize == null ? null : newSize,
        paint: c.paint,
      );
    } else if (c is MirrorContent) {
      return MirrorContent(await shift(c.child), _p(c.mirrorCenter), c.mirrorAngle);
    } else if (c is QuadMirrorContent) {
      return QuadMirrorContent(
          await shift(c.child), _p(c.mirrorCenter), c.mirrorAngle);
    } else if (c is RadialContent) {
      return RadialContent(
          await shift(c.child), _p(c.center), c.sectors, c.startAngle);
    } else if (c is StrokeRecolorContent) {
      c.targetItem = await shift(c.targetItem);
    } else if (c is ShapeFillContent) {
      c.targetShape = await shift(c.targetShape);
    } else if (c is FillContent) {
      final ui.Image? src = c.image ?? await _decode(c.cachedBase64Image);
      if (src != null) {
        c.image = await _shiftImage(src, oldSize);
        c.cachedBase64Image = null; // saved again from the moved image
      }
    } else if (c is SmudgeContent) {
      final ui.Image? src =
          c.liveImage ?? c.image ?? await _decode(c.cachedBase64Image);
      final ui.Image? moved =
          src == null ? null : await _shiftImage(src, c.canvasSize ?? oldSize);
      c.adoptCanvasShift(moved, d, newSize, scale);
    } else if (c is BlurContent) {
      final ui.Image? src =
          c.liveImage ?? c.image ?? await _decode(c.cachedBase64Image);
      final ui.Image? moved =
          src == null ? null : await _shiftImage(src, c.canvasSize ?? oldSize);
      c.adoptCanvasShift(moved, d, newSize, scale);
    } else if (c is DeleteContent || c is EmptyContent || c is Eyedropper) {
      // No position.
    } else {
      debugPrint('CanvasShift: ${c.runtimeType} has no position to move');
    }
    return c;
  }

  /// `p * scale + delta` as a matrix for [Path.transform].
  Float64List get _matrix => Float64List.fromList(<double>[
        scale, 0, 0, 0, //
        0, scale, 0, 0, //
        0, 0, 1, 0, //
        delta.dx, delta.dy, 0, 1,
      ]);

  /// Redraws a full-canvas picture made for [from] onto the new canvas.
  Future<ui.Image> _shiftImage(ui.Image src, Size from) async {
    final double kx = from.width > 0 ? src.width / from.width : 1.0;
    final double ky = from.height > 0 ? src.height / from.height : 1.0;
    final int w = math.max(1, (newSize.width * kx).round());
    final int h = math.max(1, (newSize.height * ky).round());
    final ui.PictureRecorder rec = ui.PictureRecorder();
    final Canvas canvas = Canvas(rec);
    canvas.translate(delta.dx * kx, delta.dy * ky);
    if (_scales) canvas.scale(scale);
    canvas.drawImage(src, Offset.zero, Paint()..filterQuality = FilterQuality.medium);
    final ui.Picture pic = rec.endRecording();
    try {
      return await pic.toImage(w, h);
    } finally {
      pic.dispose();
    }
  }

  static Future<ui.Image?> _decode(String? b64) async {
    if (b64 == null || b64.isEmpty) return null;
    try {
      final Uint8List bytes = base64Decode(b64);
      final ui.Codec codec = await ui.instantiateImageCodec(bytes);
      final ui.FrameInfo fi = await codec.getNextFrame();
      return fi.image;
    } catch (e) {
      debugPrint('CanvasShift: image decode failed: $e');
      return null;
    }
  }

  /// A copy of [p] with every point mapped to `point * s + d` (relative
  /// steps and radii are only scaled).
  static DrawPath shiftDrawPath(DrawPath p, Offset d, [double s = 1.0]) {
    final Map<String, dynamic> json = p.toJson();
    final List<dynamic> steps = json['steps'] as List<dynamic>;
    final List<Map<String, dynamic>> out = <Map<String, dynamic>>[];
    final double sc = s;
    for (final dynamic raw in steps) {
      final Map<String, dynamic> s = Map<String, dynamic>.of(raw as Map<String, dynamic>);
      final Map<String, dynamic> st = s;
      double n(Object? v) => (v as num).toDouble();
      void xy(String x, String y) {
        st[x] = n(st[x]) * sc + d.dx;
        st[y] = n(st[y]) * sc + d.dy;
      }

      void rel(List<String> keys) {
        if (sc == 1.0) return;
        for (final String k in keys) {
          st[k] = n(st[k]) * sc;
        }
      }

      Map<String, dynamic> sub(String key) =>
          st[key] = Map<String, dynamic>.of(st[key] as Map<String, dynamic>);

      switch (st['type']) {
        case 'moveTo':
        case 'lineTo':
          xy('x', 'y');
        case 'quadraticBezierTo':
        case 'conicTo':
          xy('x1', 'y1');
          xy('x2', 'y2');
        case 'cubicTo':
          xy('x1', 'y1');
          xy('x2', 'y2');
          xy('x3', 'y3');
        case 'arcTo':
          final Map<String, dynamic> r = sub('rect');
          r['left'] = n(r['left']) * sc + d.dx;
          r['right'] = n(r['right']) * sc + d.dx;
          r['top'] = n(r['top']) * sc + d.dy;
          r['bottom'] = n(r['bottom']) * sc + d.dy;
        case 'arcToPoint':
          final Map<String, dynamic> e = sub('arcEnd');
          e['dx'] = n(e['dx']) * sc + d.dx;
          e['dy'] = n(e['dy']) * sc + d.dy;
          if (sc != 1.0) {
            final Map<String, dynamic> r = sub('radius');
            r['x'] = n(r['x']) * sc;
            r['y'] = n(r['y']) * sc;
          }
        case 'relativeMoveTo':
        case 'relativeLineTo':
          rel(const <String>['dx', 'dy']);
        case 'relativeQuadraticBezierTo':
        case 'relativeConicTo':
          rel(const <String>['x1', 'y1', 'x2', 'y2']);
        case 'relativeCubicTo':
          rel(const <String>['x1', 'y1', 'x2', 'y2', 'x3', 'y3']);
        case 'relativeArcToPoint':
          if (sc != 1.0) {
            final Map<String, dynamic> e = sub('arcEndDelta');
            e['dx'] = n(e['dx']) * sc;
            e['dy'] = n(e['dy']) * sc;
            final Map<String, dynamic> r = sub('radius');
            r['x'] = n(r['x']) * sc;
            r['y'] = n(r['y']) * sc;
          }
        case 'shift':
          if (sc != 1.0) {
            final Map<String, dynamic> o = sub('offset');
            o['dx'] = n(o['dx']) * sc;
            o['dy'] = n(o['dy']) * sc;
          }
        default:
          break; // close
      }
      out.add(s);
    }
    json['steps'] = out;
    return DrawPath.fromJson(json);
  }
}
