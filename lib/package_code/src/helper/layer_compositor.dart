import 'dart:ui';

import '../paint_contents/layer_data.dart';

/// Layer compositing with clipping masks.
///
/// Layer lists are top-first: `layers[0]` is the top layer and
/// `layers.last` the bottom one, so layers are drawn from the end.
///
/// A layer with [LayerData.clipToBelow] is *clipped*: it only shows where its
/// *base* — the nearest non-clipped layer below it — has pixels. Several
/// consecutive clipped layers share one base and form a *clip group*. The
/// base's opacity and blend mode apply to the whole group, and hiding the
/// base hides its clipped layers. A clipped layer with no base (all layers
/// below it are clipped too) is drawn as a normal layer.

/// Index of the base layer for the layer at [index], or null when that layer
/// is not (effectively) clipped.
int? clipBaseIndex(List<LayerData> layers, int index) {
  if (index < 0 || index >= layers.length) return null;
  if (!layers[index].clipToBelow) return null;
  for (int j = index + 1; j < layers.length; j++) {
    if (!layers[j].clipToBelow) return j;
  }
  return null;
}

/// Whether the layer at [index] is clipped to a base below it.
bool isLayerClipped(List<LayerData> layers, int index) =>
    clipBaseIndex(layers, index) != null;

/// Index range `[top, base]` (top <= base) of the clip group containing the
/// layer at [index], or null when that layer is not part of a group (it is
/// neither clipped nor the base of at least one clipped layer).
({int top, int base})? clipGroupRange(List<LayerData> layers, int index) {
  if (index < 0 || index >= layers.length) return null;
  final int base = clipBaseIndex(layers, index) ?? index;
  if (layers[base].clipToBelow) return null; // unclipped orphan chain
  int top = base;
  while (top - 1 >= 0 && layers[top - 1].clipToBelow) {
    top--;
  }
  if (top == base) return null; // nothing clipped onto it
  return (top: top, base: base);
}

Paint _layerPaint(LayerData layer) => Paint()
  ..blendMode = layer.blendMode
  ..color = Color.fromRGBO(255, 255, 255, layer.opacity.clamp(0.0, 1.0));

/// Draws `layers[top..bottom]` (inclusive, top-first indices; defaults to all)
/// bottom to top onto [canvas], honouring visibility, opacity, blend modes
/// and clipping masks.
///
/// [drawContent] draws one layer's pixels without any compositing.
/// [skip] excludes layers entirely (treated like hidden layers).
/// [canDrawDirect] lets callers skip the per-layer saveLayer for plain
/// layers (opacity 1, srcOver) whose content needs no isolation; when null
/// every layer is isolated, which is always correct.
void compositeLayers(
  Canvas canvas,
  Rect bounds,
  List<LayerData> layers, {
  required void Function(Canvas canvas, LayerData layer) drawContent,
  bool Function(LayerData layer)? skip,
  bool Function(LayerData layer)? canDrawDirect,
  int? top,
  int? bottom,
}) {
  if (layers.isEmpty) return;
  final int hi = (bottom ?? layers.length - 1).clamp(0, layers.length - 1);
  final int lo = (top ?? 0) < 0 ? 0 : (top ?? 0);
  if (lo > hi) return; // empty range

  bool shown(LayerData l) => l.isVisible && !(skip?.call(l) ?? false);

  for (int i = hi; i >= lo; i--) {
    final LayerData layer = layers[i];

    // Clipped layers are drawn together with their base below.
    final int? baseIdx = clipBaseIndex(layers, i);
    if (baseIdx != null && baseIdx <= hi) continue;

    if (!shown(layer)) continue;

    // Collect the clipped layers stacked on this one (bottom to top).
    final List<LayerData> clipped = [];
    if (!layer.clipToBelow) {
      for (int j = i - 1; j >= lo && layers[j].clipToBelow; j--) {
        if (shown(layers[j])) clipped.add(layers[j]);
      }
    }

    if (clipped.isEmpty) {
      final bool direct = layer.opacity >= 1.0 &&
          layer.blendMode == BlendMode.srcOver &&
          (canDrawDirect?.call(layer) ?? false);
      if (direct) {
        drawContent(canvas, layer);
      } else {
        canvas.saveLayer(bounds, _layerPaint(layer));
        drawContent(canvas, layer);
        canvas.restore();
      }
      continue;
    }

    // Clip group: base + clipped layers composited into one layer that
    // carries the base's opacity and blend mode.
    canvas.saveLayer(bounds, _layerPaint(layer));
    drawContent(canvas, layer);

    // Clipped content lands only on the base's pixels (srcATop keeps the
    // base's alpha). Non-normal blend modes must blend with the base, so the
    // base is drawn again underneath them inside the clip layer.
    final bool blendsWithBase =
        clipped.any((c) => c.blendMode != BlendMode.srcOver);
    canvas.saveLayer(bounds, Paint()..blendMode = BlendMode.srcATop);
    if (blendsWithBase) drawContent(canvas, layer);
    for (final LayerData c in clipped) {
      canvas.saveLayer(bounds, _layerPaint(c));
      drawContent(canvas, c);
      canvas.restore();
    }
    canvas.restore();

    canvas.restore();
  }
}
