import 'package:flutter/painting.dart';
import '../draw_path/draw_path.dart';
import '../paint_extension/ex_offset.dart';
import '../paint_extension/ex_paint.dart';
import 'blur.dart';
import 'empty_content.dart';
import 'image.dart';
import 'paint_content.dart';
import 'paint_content_decoder.dart';
import 'smudge.dart';

/// Content wrapper that applies an offset to its child
class OffsetContent extends PaintContent {
  OffsetContent(this.child, this.shiftOffset) : super.paint(child.paint);

  final PaintContent child;
  final Offset shiftOffset;

  @override
  String get contentType => 'OffsetContent';

  @override
  void startDraw(Offset startPoint) {}

  @override
  void drawing(Offset nowPoint) {}

  @override
  void draw(Canvas canvas, Size size, bool deeper) {
    canvas.save();
    canvas.translate(shiftOffset.dx, shiftOffset.dy);
    child.draw(canvas, size, deeper);
    canvas.restore();
  }

  factory OffsetContent.fromJson(Map<String, dynamic> data) {
    final childData = data['child'] as Map<String, dynamic>;
    final child = decodePaintContent(childData['type'] as String, childData);
    final shiftOffset = jsonToOffset(data['shiftOffset'] as Map<String, dynamic>);
    return OffsetContent(child ?? EmptyContent(), shiftOffset);
  }

  @override
  OffsetContent copy() => OffsetContent(child.copy(), shiftOffset);

  @override
  Path getPath() => child.getPath().shift(shiftOffset);

  @override
  Map<String, dynamic> toContentJson() => {
    'child': child.toJson(),
    'shiftOffset': shiftOffset.toJson(),
  };

  @override
  Future<void> prepareExport() async {
    await child.prepareExport();
  }
}

/// Content wrapper that clips vector history to a specific path
class ClippedHistoryContent extends PaintContent {
  ClippedHistoryContent(
    this.history,
    this.clipPath,
    this.clipRect, {
    this.canvasSize,
    Paint? paint,
  }) : super.paint(paint ?? Paint());

  factory ClippedHistoryContent.fromJson(Map<String, dynamic> data) {
    final List<PaintContent> historyList = [];
    final List<dynamic> historyData = data['history'] as List<dynamic>? ?? [];
    
    for (final item in historyData) {
      if (item is Map<String, dynamic>) {
        final content = decodePaintContent(item['type'] as String, item);
        if (content != null) {
          historyList.add(content);
        }
      }
    }

    final double l = (data['clipRect_left'] as num?)?.toDouble() ?? 0;
    final double t = (data['clipRect_top'] as num?)?.toDouble() ?? 0;
    final double r = (data['clipRect_right'] as num?)?.toDouble() ?? 0;
    final double b = (data['clipRect_bottom'] as num?)?.toDouble() ?? 0;

    final double? csv = (data['canvasSize_width'] as num?)?.toDouble();
    final double? csh = (data['canvasSize_height'] as num?)?.toDouble();
    final Size? canvasSize = (csv != null && csh != null) ? Size(csv, csh) : null;

    return ClippedHistoryContent(
      historyList,
      DrawPath.fromJson(data['clipPath'] as Map<String, dynamic>),
      Rect.fromLTRB(l, t, r, b),
      canvasSize: canvasSize,
      paint: jsonToPaint(data['paint'] as Map<String, dynamic>),
    );
  }

  final List<PaintContent> history;
  final DrawPath clipPath;
  final Rect clipRect;
  final Size? canvasSize;

  @override
  String get contentType => 'ClippedHistoryContent';

  @override
  void startDraw(Offset startPoint) {}

  @override
  void drawing(Offset nowPoint) {}

  @override
  void draw(Canvas canvas, Size size, bool deeper) {
    canvas.save();
    
    // Shift the clip path to local sticker coordinates
    final Path localClipPath = clipPath.path.shift(Offset(-clipRect.topLeft.dx, -clipRect.topLeft.dy));
    
    // Create an isolated layer so BlendMode.clear (Eraser) within the history
    // only clears the strokes drawn on this sticker and not the UI background.
    // Using null for bounds and applying clip inside the layer is more robust on web.
    canvas.saveLayer(null, Paint());
    
    // Apply the local clipping path inside the layer
    canvas.clipPath(localClipPath);
    
    // Shift canvas to render global history elements relative to local 0,0
    canvas.translate(-clipRect.topLeft.dx, -clipRect.topLeft.dy);
    
    // Render the history elements with full canvas dimensions so ImageContent and TextContent
    // render in their original global canvas coordinates before being clipped.
    final Size renderCanvasSize = (canvasSize != null && canvasSize!.width > 0 && canvasSize!.height > 0)
        ? canvasSize!
        : (size.width > 0 && size.height > 0 ? size : const Size(100000, 100000));

    int rasterIndex = -1;
    for (int j = history.length - 1; j >= 0; j--) {
      if (history[j] is SmudgeContent || history[j] is BlurContent) {
        rasterIndex = j;
        break;
      }
    }

    final int startIdx = rasterIndex >= 0 ? rasterIndex : 0;
    for (int j = startIdx; j < history.length; j++) {
      history[j].draw(canvas, renderCanvasSize, deeper);
    }
    
    // Restore saveLayer
    canvas.restore();

    // Restore save
    canvas.restore();
  }

  @override
  ClippedHistoryContent copy() => ClippedHistoryContent(
    history.map((e) => e.copy()).toList(), 
    clipPath.copy(), 
    clipRect, 
    canvasSize: canvasSize,
    paint: paint.copyWith(),
  );

  @override
  Path getPath() {
    return Path()..addRect(Rect.fromLTWH(0, 0, clipRect.width, clipRect.height));
  }

  @override
  Map<String, dynamic> toContentJson() {
    List<Map<String, dynamic>>? historyJson = _historyJsonCache;
    if (historyJson == null) {
      historyJson = history.map((e) => e.toJson()).toList();
      // Cache only once prepareExport() has run, so raster snapshots inside
      // are already encoded. A lasso selection's history is a private copy
      // that never changes after creation, so the JSON stays valid.
      if (_exportPrepared) _historyJsonCache = historyJson;
    }
    return {
      'history': List<Map<String, dynamic>>.of(historyJson),
      'clipPath': clipPath.toJson(),
      'clipRect_left': clipRect.left,
      'clipRect_top': clipRect.top,
      'clipRect_right': clipRect.right,
      'clipRect_bottom': clipRect.bottom,
      'canvasSize_width': canvasSize?.width,
      'canvasSize_height': canvasSize?.height,
      'paint': paint.toJson(),
    };
  }

  /// Serialised [history], filled on the first toContentJson() after
  /// prepareExport(). Nested lasso stickers (sticker → clipped history →
  /// older sticker → …) were re-serialised in full on every autosave; one
  /// such frame blocked Android's main thread long enough to cause ANRs.
  List<Map<String, dynamic>>? _historyJsonCache;
  bool _exportPrepared = false;

  @override
  Future<void> prepareExport() async {
    // Already prepared and serialised: nothing inside can have changed.
    if (_historyJsonCache != null) return;
    int latestRasterIndex = -1;
    for (int j = history.length - 1; j >= 0; j--) {
      if (history[j] is SmudgeContent || history[j] is BlurContent) {
        latestRasterIndex = j;
        break;
      }
    }
    for (int j = 0; j < history.length; j++) {
      if (j == latestRasterIndex || (history[j] is! SmudgeContent && history[j] is! BlurContent)) {
        await history[j].prepareExport();
      }
    }
    _exportPrepared = true;
  }
}

/// Content wrapper that clips the rendering of its child to a specific path
class ClippedContent extends PaintContent {
  ClippedContent(this.child, this.clipPath) : super.paint(child.paint);

  final PaintContent child;
  final Path clipPath;

  @override
  String get contentType => 'ClippedContent';

  @override
  void startDraw(Offset startPoint) {}

  @override
  void drawing(Offset nowPoint) {}

  @override
  void draw(Canvas canvas, Size size, bool deeper) {
    canvas.save();
    canvas.clipPath(clipPath);
    child.draw(canvas, size, deeper);
    canvas.restore();
  }

  factory ClippedContent.fromJson(Map<String, dynamic> data) {
    final childData = data['child'] as Map<String, dynamic>;
    final child = decodePaintContent(childData['type'] as String, childData);
    return ClippedContent(child ?? EmptyContent(), Path());
  }

  @override
  ClippedContent copy() => ClippedContent(child.copy(), Path.from(clipPath));

  @override
  Path getPath() {
    final Rect childBounds = child.getPath().getBounds();
    final Rect clipBounds = clipPath.getBounds();
    if (!childBounds.overlaps(clipBounds)) {
      return Path();
    }
    return Path()..addRect(childBounds.intersect(clipBounds));
  }

  @override
  Map<String, dynamic> toContentJson() => {
    'child': child.toJson(),
  };

  @override
  Future<void> prepareExport() async {
    await child.prepareExport();
  }
}
