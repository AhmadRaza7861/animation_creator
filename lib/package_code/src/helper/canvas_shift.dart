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

/// Canvas resize, anchored at the centre: every drawing keeps its size and
/// moves by [delta] onto a canvas of [newSize] (like FlipaClip). Vector parts
/// that fall outside are kept and come back if the canvas grows again; full
/// canvas pictures (fill, smudge, blur) are redrawn and cropped to the new
/// canvas.
///
/// Items keep their ids and their place in the history, so undo/redo, deleted
/// items and recolour/fill links keep working.
class CanvasShift {
  CanvasShift({
    required this.delta,
    required this.oldSize,
    required this.newSize,
  });

  final Offset delta;
  final Size oldSize;
  final Size newSize;

  final Map<PaintContent, PaintContent> _replaced =
      Map<PaintContent, PaintContent>.identity();
  final Set<PaintContent> _done = Set<PaintContent>.identity();

  /// Centre-anchored offset that moves a drawing from [from] to [to].
  static Offset centreDelta(Size from, Size to) => Offset(
        (to.width - from.width) / 2,
        (to.height - from.height) / 2,
      );

  /// Largest size with [ratio] (width / height) that fits in [box].
  static Size fit(Size box, double ratio) {
    if (box.width / box.height > ratio) {
      return Size(box.height * ratio, box.height);
    }
    return Size(box.width, box.width / ratio);
  }

  /// Moves every frame onto a [target] canvas (centre anchored). All old
  /// sizes are read first: the editor syncs a size change on one frame to
  /// the others, which would make later frames look already resized.
  static Future<void> shiftFrames(
    List<DrawingController> frames, {
    required Size target,
    required Size fallback,
    bool Function()? isCancelled,
  }) async {
    final List<Size> from = <Size>[
      for (final DrawingController c in frames) c.drawConfig.value.size ?? fallback,
    ];
    for (int i = 0; i < frames.length; i++) {
      if (isCancelled?.call() ?? false) return;
      await CanvasShift(
        delta: centreDelta(from[i], target),
        oldSize: from[i],
        newSize: target,
      ).shiftController(frames[i]);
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

  Offset _p(Offset o) => o + delta;
  Offset? _pn(Offset? o) => o == null ? null : o + delta;

  Future<PaintContent> _shiftOne(PaintContent c) async {
    final Offset d = delta;
    if (c is brush.FreehandLine) {
      c.points = <Offset>[for (final Offset o in c.points) o + d];
      c.clearRenderCache();
    } else if (c is FreehandLine) {
      c.path = shiftDrawPath(c.path, d);
      final List<Offset>? pts = c.points;
      if (pts != null) c.points = <Offset>[for (final Offset o in pts) o + d];
      c.clearRenderCache();
    } else if (c is SmoothLine) {
      c.points = <Offset>[for (final Offset o in c.points) o + d];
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
      c.startPoint = _p(c.startPoint);
      c.endPoint = _p(c.endPoint);
    } else if (c is Triangle) {
      c.startPoint = _p(c.startPoint);
      c.A = _p(c.A);
      c.B = _p(c.B);
      c.C = _p(c.C);
    } else if (c is Lasso) {
      final List<Offset>? pts = c.points;
      if (pts != null) c.points = <Offset>[for (final Offset o in pts) o + d];
    } else if (c is Eraser) {
      c.drawPath = shiftDrawPath(c.drawPath, d);
    } else if (c is EraserHole) {
      return EraserHole(path: shiftDrawPath(c.path, d), paint: c.paint);
    } else if (c is ImageContent) {
      c.startPoint = _p(c.startPoint);
    } else if (c is TextContent) {
      c.offset = _p(c.offset);
    } else if (c is ShapeStickerContent) {
      c.offset = _p(c.offset); // child is drawn relative to the sticker
    } else if (c is GroupContent) {
      c.boundsOffset = _p(c.boundsOffset); // children are relative
    } else if (c is OffsetContent) {
      final PaintContent child = await shift(c.child);
      if (!identical(child, c.child)) return OffsetContent(child, c.shiftOffset);
    } else if (c is ClippedContent) {
      return ClippedContent(await shift(c.child), c.clipPath.shift(d));
    } else if (c is ClippedHistoryContent) {
      for (int i = 0; i < c.history.length; i++) {
        c.history[i] = await shift(c.history[i]);
      }
      return ClippedHistoryContent(
        c.history,
        shiftDrawPath(c.clipPath, d),
        c.clipRect.shift(d),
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
      c.adoptCanvasShift(moved, d, newSize);
    } else if (c is BlurContent) {
      final ui.Image? src =
          c.liveImage ?? c.image ?? await _decode(c.cachedBase64Image);
      final ui.Image? moved =
          src == null ? null : await _shiftImage(src, c.canvasSize ?? oldSize);
      c.adoptCanvasShift(moved, d, newSize);
    } else if (c is DeleteContent || c is EmptyContent || c is Eyedropper) {
      // No position.
    } else {
      debugPrint('CanvasShift: ${c.runtimeType} has no position to move');
    }
    return c;
  }

  /// Redraws a full-canvas picture made for [from] onto the new canvas.
  Future<ui.Image> _shiftImage(ui.Image src, Size from) async {
    final double kx = from.width > 0 ? src.width / from.width : 1.0;
    final double ky = from.height > 0 ? src.height / from.height : 1.0;
    final int w = math.max(1, (newSize.width * kx).round());
    final int h = math.max(1, (newSize.height * ky).round());
    final ui.PictureRecorder rec = ui.PictureRecorder();
    final Canvas canvas = Canvas(rec);
    canvas.drawImage(src, Offset(delta.dx * kx, delta.dy * ky), Paint());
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

  /// A copy of [p] moved by [d] (absolute steps move, relative steps don't).
  static DrawPath shiftDrawPath(DrawPath p, Offset d) {
    final Map<String, dynamic> json = p.toJson();
    final List<dynamic> steps = json['steps'] as List<dynamic>;
    final List<Map<String, dynamic>> out = <Map<String, dynamic>>[];
    for (final dynamic raw in steps) {
      final Map<String, dynamic> s = Map<String, dynamic>.of(raw as Map<String, dynamic>);
      void xy(String x, String y) {
        s[x] = (s[x] as num).toDouble() + d.dx;
        s[y] = (s[y] as num).toDouble() + d.dy;
      }

      switch (s['type']) {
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
          final Map<String, dynamic> r =
              Map<String, dynamic>.of(s['rect'] as Map<String, dynamic>);
          r['left'] = (r['left'] as num).toDouble() + d.dx;
          r['right'] = (r['right'] as num).toDouble() + d.dx;
          r['top'] = (r['top'] as num).toDouble() + d.dy;
          r['bottom'] = (r['bottom'] as num).toDouble() + d.dy;
          s['rect'] = r;
        case 'arcToPoint':
          final Map<String, dynamic> e =
              Map<String, dynamic>.of(s['arcEnd'] as Map<String, dynamic>);
          e['dx'] = (e['dx'] as num).toDouble() + d.dx;
          e['dy'] = (e['dy'] as num).toDouble() + d.dy;
          s['arcEnd'] = e;
        default:
          break; // relative steps, close, shift
      }
      out.add(s);
    }
    json['steps'] = out;
    return DrawPath.fromJson(json);
  }
}
