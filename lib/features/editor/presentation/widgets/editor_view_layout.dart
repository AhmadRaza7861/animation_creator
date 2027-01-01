import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../../../../package_code/src/helper/board_view_math.dart';

/// Sizes of the editor's bars, and the view that fits the artwork between them.
///
/// Strokes are stored in canvas pixels, so the canvas itself must NEVER be
/// laid out at a different size when bars move or are hidden. The canvas keeps
/// [designSize] at all times; only the view (pan / zoom) changes.
class EditorViewLayout {
  EditorViewLayout._();

  static const double topBar = 56.0;
  static const double frameStrip = 80.0;
  static const double bottomBar = 64.0;
  static const double optionsRow = 40.0;

  /// Everything below the canvas while the tools are visible.
  static const double bottomInset = frameStrip + bottomBar + optionsRow;

  /// Height the original toolbar (72) and frame strip (80) took. The canvas
  /// size has always been derived from this, so it must stay as it is.
  static const double _originalBottomBars = 152.0;

  /// The area the canvas size is derived from, for a full editor of [box].
  static Size designSize(Size box) => Size(
    box.width,
    math.max(50.0, box.height - topBar - _originalBottomBars),
  );

  /// The largest canvas of [ratio] inside [area].
  static Size canvasSize(Size area, double ratio) =>
      area.width / area.height > ratio
      ? Size(area.height * ratio, area.height)
      : Size(area.width, area.width / ratio);

  /// The part of [box] that is not covered by bars.
  static Rect visibleRect(Size box, {required bool toolsHidden}) {
    final double top = toolsHidden ? 0.0 : topBar;
    final double bottom = toolsHidden ? bottomBar : bottomInset;
    return Rect.fromLTRB(
      0,
      top,
      box.width,
      math.max(top + 1.0, box.height - bottom),
    );
  }

  /// The resting view: the whole canvas, centred in the visible area.
  static Matrix4 homeView(Size box, double ratio, {required bool toolsHidden}) {
    final Size canvas = canvasSize(designSize(box), ratio);
    final Rect visible = visibleRect(box, toolsHidden: toolsHidden);
    double scale = math.min(
      visible.width / canvas.width,
      visible.height / canvas.height,
    );
    if ((scale - 1.0).abs() < 1e-6) scale = 1.0;
    final Offset from = box.center(Offset.zero);
    final Offset to = visible.center;
    return Matrix4.identity()
      ..translateByDouble(
        to.dx - from.dx * scale,
        to.dy - from.dy * scale,
        0,
        1,
      )
      ..scaleByDouble(scale, scale, 1, 1);
  }

  /// Whether two views look the same.
  static bool sameView(Matrix4 a, Matrix4 b) =>
      (BoardViewMath.angleOf(a) - BoardViewMath.angleOf(b)).abs() < 1e-3 &&
      (BoardViewMath.scaleOf(a) - BoardViewMath.scaleOf(b)).abs() < 1e-3 &&
      (BoardViewMath.translationOf(a) - BoardViewMath.translationOf(b))
              .distance <
          0.5;
}

/// Places a floating panel at [position], kept inside the free area.
class FloatingPanelLayout extends SingleChildLayoutDelegate {
  const FloatingPanelLayout({
    required this.position,
    required this.bottomInset,
  });

  final Offset position;
  final double bottomInset;

  static const double _gap = 8.0;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) =>
      BoxConstraints(
        maxWidth: constraints.maxWidth,
        maxHeight: math.max(0.0, constraints.maxHeight - bottomInset - _gap),
      );

  @override
  Offset getPositionForChild(Size size, Size childSize) => Offset(
    position.dx
        .clamp(0.0, math.max(0.0, size.width - childSize.width))
        .toDouble(),
    position.dy
        .clamp(
          0.0,
          math.max(0.0, size.height - bottomInset - _gap - childSize.height),
        )
        .toDouble(),
  );

  @override
  bool shouldRelayout(FloatingPanelLayout old) =>
      old.position != position || old.bottomInset != bottomInset;
}
