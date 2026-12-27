import 'dart:ui';
import 'package:flutter/material.dart';

import 'blur.dart';
import 'eraser.dart';
import 'eraser_hole.dart';
import 'fill.dart';
import 'paint_content.dart';
import 'shape_fill.dart';
import 'smudge.dart';
import 'stroke_recolor.dart';
import 'delete_content.dart';
import '../paint_extension/ex_paint.dart';

/// Alpha lock ("preserve transparency").
///
/// A stroke drawn while its layer has alpha lock on keeps
/// [BlendMode.srcATop] on its paint (no other tool uses that mode). It is
/// drawn normally into an offscreen layer which is then composited with
/// srcATop, so it only shows where the layer already has pixels and never
/// changes the layer's transparency. Tip/stamp brushes build their own
/// paints, so the paint is swapped to srcOver while drawing.
bool isAlphaLockedContent(PaintContent content) =>
    content.paint.blendMode == BlendMode.srcATop;

/// Draws [item], honouring alpha lock. Must be called inside the layer's
/// own isolated buffer (saveLayer or offscreen canvas).
void drawContentHonoringAlphaLock(
  PaintContent item,
  Canvas canvas,
  Size size,
  bool deeper,
) {
  if (!isAlphaLockedContent(item)) {
    item.draw(canvas, size, deeper);
    return;
  }
  final Paint lockedPaint = item.paint;
  item.paint = lockedPaint.copyWith(blendMode: BlendMode.srcOver);
  try {
    canvas.saveLayer(null, Paint()..blendMode = BlendMode.srcATop);
    item.draw(canvas, size, deeper);
    canvas.restore();
  } finally {
    item.paint = lockedPaint;
  }
}

/// Represents a single drawing layer.
class LayerData {
  LayerData({
    required this.id,
    this.name = 'Layer',
    this.isVisible = true,
    this.isLocked = false,
    this.isGuide = false,
    this.alphaLock = false,
    this.clipToBelow = false,
    this.opacity = 1.0,
    this.blendMode = BlendMode.srcOver,
    List<PaintContent>? history,
    int currentIndex = 0,
    int? sessionStartIndex,
  })  : history = history ?? <PaintContent>[],
        currentIndex = (currentIndex < 0)
            ? 0
            : (currentIndex > (history?.length ?? 0)
                ? (history?.length ?? 0)
                : currentIndex),
        sessionStartIndex = (sessionStartIndex ?? 0).clamp(0, (history?.length ?? 0));

  final String id;
  String name;
  bool isVisible;
  bool isLocked;
  bool isGuide;

  /// New strokes only paint over existing pixels (see [isAlphaLockedContent]).
  bool alphaLock;

  /// Clipping mask: this layer only shows where the nearest non-clipped
  /// layer below it (its base) has pixels. See layer_compositor.dart.
  bool clipToBelow;
  double opacity;
  BlendMode blendMode;
  
  List<PaintContent> history;
  int currentIndex;
  int sessionStartIndex;

  /// Resolves the set of deleted item IDs, with self-healing for legacy/deserialized projects.
  Set<String> _resolveDeletedIds(int count) {
    final Set<String> deletedIds = <String>{};
    final Set<String> allExistingIds = <String>{};

    for (int i = 0; i < count; i++) {
      allExistingIds.add(history[i].id);
      final item = history[i];
      if (item is DeleteContent) {
        deletedIds.add(item.targetId);
      }
    }

    // Self-healing fallback: if any DeleteContent references a targetId that was lost
    // during legacy serialization, associate it with the closest un-deleted content preceding it.
    for (int i = 0; i < count; i++) {
      final item = history[i];
      if (item is DeleteContent && !allExistingIds.contains(item.targetId)) {
        for (int j = i - 1; j >= 0; j--) {
          final candidate = history[j];
          if (candidate is! DeleteContent &&
              candidate is! Eraser &&
              candidate is! EraserHole &&
              !deletedIds.contains(candidate.id)) {
            deletedIds.add(candidate.id);
            break;
          }
        }
      }
    }

    return deletedIds;
  }

  /// Returns only visible, non-deleted contents in this layer up to currentIndex.
  List<PaintContent> getEffectiveHistory() {
    final int count = currentIndex.clamp(0, history.length);
    if (count == 0) return <PaintContent>[];

    final Set<String> deletedIds = _resolveDeletedIds(count);

    final List<PaintContent> result = [];
    for (int i = 0; i < count; i++) {
      final item = history[i];
      if (item is! DeleteContent && !deletedIds.contains(item.id)) {
        result.add(item);
      }
    }
    return result;
  }

  /// Returns true when [startIndex..count) can be composited cleanly on top of a
  /// baked raster image covering [0..startIndex), without pass-order conflicts.
  bool canAppendRangeCleanly(int startIndex, int count) {
    if (startIndex <= 0 || startIndex > count || count > history.length) {
      return false;
    }

    // Any special item in the trailing range falls back to full vector pass.
    for (int j = startIndex; j < count; j++) {
      final item = history[j];
      if (item is FillContent ||
          item is DeleteContent ||
          item is StrokeRecolorContent ||
          item is ShapeFillContent ||
          item is SmudgeContent ||
          item is BlurContent) {
        return false;
      }
    }

    // If the active tail segment before `startIndex` already contains an overlay
    // FillContent (`!isUnderneath`), subsequent strokes belong underneath Pass 3
    // of that segment, unless an Eraser already terminated that segment.
    for (int j = startIndex - 1; j >= 0; j--) {
      final item = history[j];
      if (item is Eraser ||
          item is EraserHole ||
          item is SmudgeContent ||
          item is BlurContent) {
        break;
      }
      if (item is FillContent && !item.isUnderneath) {
        return false;
      }
    }

    return true;
  }

  /// Draws only items in [startIndex, endIndex) chronologically (used when
  /// compositing unbaked strokes/erasers on top of a cached layer bitmap).
  void drawRawRange(Canvas canvas, Size size, bool deeper, int startIndex, int endIndex) {
    final int safeStart = startIndex.clamp(0, history.length);
    final int safeEnd = endIndex.clamp(safeStart, history.length);
    if (safeStart >= safeEnd) return;
    for (int j = safeStart; j < safeEnd; j++) {
      drawContentHonoringAlphaLock(history[j], canvas, size, deeper);
    }
  }

  /// Draws the layer history onto the canvas.
  /// If a SmudgeContent or BlurContent is present, it is rendered first as the base raster state.
  /// Then, drawing is rendered chronologically in segments partitioned by destructive/erasing operations
  /// (Eraser / EraserHole). Within each segment:
  /// - Pass 1: Interior fills (FillContent with isUnderneath == true)
  /// - Pass 2: Non-fill strokes and content
  /// - Pass 3: Re-coloring / overlay fills (FillContent with isUnderneath == false)
  /// Erasers are rendered chronologically between segments, ensuring earlier erasers do not erase later fills.
  void drawHistory(Canvas canvas, Size size, bool deeper, [Canvas? tempCanvas]) {
    final int count = currentIndex.clamp(0, history.length);
    if (count == 0) return;

    final Set<String> deletedIds = _resolveDeletedIds(count);

    int rasterIndex = -1;
    for (int j = count - 1; j >= 0; j--) {
      if (history[j] is SmudgeContent || history[j] is BlurContent) {
        if (!deletedIds.contains(history[j].id)) {
          rasterIndex = j;
          break;
        }
      }
    }

    final int startIdx = rasterIndex >= 0 ? rasterIndex + 1 : 0;

    if (rasterIndex >= 0) {
      // Draw the base raster state first (Smudge or Blur)
      history[rasterIndex].draw(canvas, size, deeper);
      if (tempCanvas != null) {
        history[rasterIndex].draw(tempCanvas, size, deeper);
      }
    }

    // Process history items in segments separated by Eraser operations
    int segStart = startIdx;
    while (segStart < count) {
      // Find the next Eraser/EraserHole or the end of count
      int segEnd = segStart;
      while (segEnd < count && history[segEnd] is! Eraser && history[segEnd] is! EraserHole) {
        segEnd++;
      }

      // Draw segment [segStart, segEnd):
      // Pass 1: Draw interior FillContent items (underneath strokes of this segment)
      for (int j = segStart; j < segEnd; j++) {
        final item = history[j];
        if (deletedIds.contains(item.id) || item is DeleteContent) continue;
        if (item is FillContent && item.isUnderneath) {
          drawContentHonoringAlphaLock(item, canvas, size, deeper);
          if (tempCanvas != null) {
            drawContentHonoringAlphaLock(item, tempCanvas, size, deeper);
          }
        }
      }

      // Pass 2: Draw non-fill items (strokes, shapes, lines, etc.) in this segment
      for (int j = segStart; j < segEnd; j++) {
        final item = history[j];
        if (deletedIds.contains(item.id) || item is DeleteContent) continue;
        if (item is! FillContent && item is! StrokeRecolorContent && item is! ShapeFillContent) {
          drawContentHonoringAlphaLock(item, canvas, size, deeper);
          if (tempCanvas != null) {
            drawContentHonoringAlphaLock(item, tempCanvas, size, deeper);
          }
        }
      }

      // Pass 3: Draw re-coloring / overlay FillContent items (on top of strokes) in this segment
      for (int j = segStart; j < segEnd; j++) {
        final item = history[j];
        if (deletedIds.contains(item.id) || item is DeleteContent) continue;
        if (item is FillContent && !item.isUnderneath) {
          drawContentHonoringAlphaLock(item, canvas, size, deeper);
          if (tempCanvas != null) {
            drawContentHonoringAlphaLock(item, tempCanvas, size, deeper);
          }
        }
      }

      // If segEnd is an Eraser or EraserHole, draw it now (it erases everything drawn up to this point)
      if (segEnd < count && (history[segEnd] is Eraser || history[segEnd] is EraserHole)) {
        if (!deletedIds.contains(history[segEnd].id)) {
          history[segEnd].draw(canvas, size, deeper);
          if (tempCanvas != null) {
            history[segEnd].draw(tempCanvas, size, deeper);
          }
        }
        segStart = segEnd + 1;
      } else {
        segStart = segEnd;
      }
    }
  }

  LayerData copyWith({
    String? id,
    String? name,
    bool? isVisible,
    bool? isLocked,
    bool? isGuide,
    bool? alphaLock,
    bool? clipToBelow,
    double? opacity,
    BlendMode? blendMode,
    List<PaintContent>? history,
    int? currentIndex,
    int? sessionStartIndex,
  }) {
    final List<PaintContent> newHistory = history ?? List.from(this.history);
    final int newIndex = currentIndex ?? this.currentIndex;
    final int newSessionStartIndex = sessionStartIndex ?? this.sessionStartIndex;
    return LayerData(
      id: id ?? this.id,
      name: name ?? this.name,
      isVisible: isVisible ?? this.isVisible,
      isLocked: isLocked ?? this.isLocked,
      isGuide: isGuide ?? this.isGuide,
      alphaLock: alphaLock ?? this.alphaLock,
      clipToBelow: clipToBelow ?? this.clipToBelow,
      opacity: opacity ?? this.opacity,
      blendMode: blendMode ?? this.blendMode,
      history: newHistory,
      currentIndex: newIndex.clamp(0, newHistory.length),
      sessionStartIndex: newSessionStartIndex.clamp(0, newHistory.length),
    );
  }
}
