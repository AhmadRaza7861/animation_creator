import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:dummy/package_code/paint_contents.dart';
import 'package:dummy/package_code/src/draw_path/draw_path.dart';
import 'package:dummy/package_code/src/drawing_controller.dart';
import 'package:dummy/package_code/src/helper/canvas_shift.dart';
import 'package:dummy/package_code/src/paint_contents/layer_data.dart';
import 'package:dummy/package_code/src/ruler/mirror_content.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Paint _p() => Paint()..color = Colors.black..strokeWidth = 4;

CanvasShift _shift() => CanvasShift(
      delta: const Offset(10, -20),
      oldSize: const Size(100, 100),
      newSize: const Size(120, 60),
    );

Future<ui.Image> _imageWithDot(int w, int h, int x, int y) async {
  final Uint8List px = Uint8List(w * h * 4);
  final int i = (y * w + x) * 4;
  px[i] = 255;
  px[i + 3] = 255;
  final ui.ImmutableBuffer buf = await ui.ImmutableBuffer.fromUint8List(px);
  final ui.ImageDescriptor desc = ui.ImageDescriptor.raw(buf,
      width: w, height: h, pixelFormat: ui.PixelFormat.rgba8888);
  final ui.Codec codec = await desc.instantiateCodec();
  return (await codec.getNextFrame()).image;
}

Future<Offset?> _redDot(ui.Image img) async {
  final ByteData data = (await img.toByteData())!;
  for (int y = 0; y < img.height; y++) {
    for (int x = 0; x < img.width; x++) {
      if (data.getUint8((y * img.width + x) * 4) > 200) {
        return Offset(x.toDouble(), y.toDouble());
      }
    }
  }
  return null;
}

Future<ui.Image> _imageWithBlock(int w, int h, int x, int y, int size) async {
  final Uint8List px = Uint8List(w * h * 4);
  for (int yy = y; yy < y + size; yy++) {
    for (int xx = x; xx < x + size; xx++) {
      final int i = (yy * w + xx) * 4;
      px[i] = 255;
      px[i + 3] = 255;
    }
  }
  final ui.ImmutableBuffer buf = await ui.ImmutableBuffer.fromUint8List(px);
  final ui.ImageDescriptor desc = ui.ImageDescriptor.raw(buf,
      width: w, height: h, pixelFormat: ui.PixelFormat.rgba8888);
  final ui.Codec codec = await desc.instantiateCodec();
  return (await codec.getNextFrame()).image;
}

/// Fit 100x100 into 100x50: half size, centred horizontally.
CanvasShift _fit() => CanvasShift(
      delta: CanvasShift.scaledCentreDelta(
          const Size(100, 100), const Size(100, 50), 0.5),
      oldSize: const Size(100, 100),
      newSize: const Size(100, 50),
      scale: CanvasShift.fitScale(const Size(100, 100), const Size(100, 50)),
    );

void main() {
  test('fit and centre offset', () {
    expect(CanvasShift.fit(const Size(360, 600), 1.0), const Size(360, 360));
    expect(CanvasShift.fit(const Size(360, 600), 9 / 16).height, 600);
    expect(CanvasShift.centreDelta(const Size(360, 202.5), const Size(360, 360)),
        const Offset(0, 78.75));
  });

  test('strokes, shapes and erasers move; ids, order and redo entries stay', () async {
    final PencilLine pencil = PencilLine.data(
        points: const <Offset>[Offset(1, 2), Offset(30, 40)], paint: _p());
    final Rectangle rect = Rectangle.data(
        startPoint: const Offset(5, 5), endPoint: const Offset(50, 60), paint: _p());
    final DrawPath path = DrawPath()
      ..moveTo(0, 0)
      ..lineTo(20, 20)
      ..cubicTo(1, 2, 3, 4, 5, 6);
    final Eraser eraser = Eraser.data(drawPath: path, paint: _p());
    final SimpleLine redo = SimpleLine.data(
        startPoint: const Offset(1, 1), endPoint: const Offset(2, 2), paint: _p());
    final LayerData layer = LayerData(
        id: 'l', history: <PaintContent>[pencil, rect, eraser, redo], currentIndex: 3);
    final List<String> ids = layer.history.map((c) => c.id).toList();

    await _shift().shiftLayer(layer);

    expect(layer.history.map((c) => c.id).toList(), ids);
    expect(layer.currentIndex, 3);
    expect(pencil.points, const <Offset>[Offset(11, -18), Offset(40, 20)]);
    expect(rect.startPoint, const Offset(15, -15));
    expect(rect.endPoint, const Offset(60, 40));
    expect(eraser.drawPath.path.getBounds().topLeft, const Offset(10, -20));
    expect(eraser.drawPath.path.getBounds().bottomRight, const Offset(30, 0));
    expect(redo.startPoint, const Offset(11, -19), reason: 'redo entries move too');
  });

  test('group moves as a whole; mirror is replaced with the same id and relinked', () async {
    final SimpleLine inGroup = SimpleLine.data(
        startPoint: const Offset(0, 0), endPoint: const Offset(5, 5), paint: _p());
    final GroupContent group =
        GroupContent(children: <PaintContent>[inGroup], boundsOffset: const Offset(3, 3));
    final SimpleLine mirrored = SimpleLine.data(
        startPoint: const Offset(0, 0), endPoint: const Offset(8, 8), paint: _p());
    final MirrorContent mirror = MirrorContent(mirrored, const Offset(50, 50));
    final StrokeRecolorContent recolor = StrokeRecolorContent(
        targetItem: mirror, oldColor: Colors.black, newColor: Colors.red, targetIndex: 1);
    final LayerData layer = LayerData(
        id: 'l', history: <PaintContent>[group, mirror, recolor], currentIndex: 3);

    await _shift().shiftLayer(layer);

    expect(group.boundsOffset, const Offset(13, -17));
    expect(inGroup.startPoint, Offset.zero, reason: 'children are relative');
    final MirrorContent moved = layer.history[1] as MirrorContent;
    expect(identical(moved, mirror), isFalse);
    expect(moved.id, mirror.id);
    expect(moved.mirrorCenter, const Offset(60, 30));
    expect(mirrored.endPoint, const Offset(18, -12));
    expect(identical(recolor.targetItem, moved), isTrue,
        reason: 'recolour points at the item that is drawn now');
  });

  test('a shared target is moved only once', () async {
    final SimpleLine line = SimpleLine.data(
        startPoint: const Offset(0, 0), endPoint: const Offset(1, 1), paint: _p());
    final StrokeRecolorContent recolor = StrokeRecolorContent(
        targetItem: line, oldColor: Colors.black, newColor: Colors.red);
    final LayerData layer =
        LayerData(id: 'l', history: <PaintContent>[line, recolor], currentIndex: 2);
    await _shift().shiftLayer(layer);
    expect(line.startPoint, const Offset(10, -20));
  });

  test('fill picture is redrawn onto the new canvas, pixel for pixel', () async {
    final ui.Image src = await _imageWithDot(100, 100, 20, 30);
    final FillContent fill = FillContent.data(image: src, paint: _p())
      ..cachedBase64Image = 'old';
    final LayerData layer =
        LayerData(id: 'l', history: <PaintContent>[fill], currentIndex: 1);

    await _shift().shiftLayer(layer);

    expect(fill.image!.width, 120);
    expect(fill.image!.height, 60);
    expect(await _redDot(fill.image!), const Offset(30, 10));
    expect(fill.cachedBase64Image, isNull, reason: 'saved again from the moved picture');
  });

  test('smudge points and picture move, canvas size updates', () async {
    final ui.Image src = await _imageWithDot(200, 200, 40, 60); // 2x resolution
    final SmudgeContent smudge = SmudgeContent.data(
      points: const <SmudgePoint>[SmudgePoint(Offset(5, 5), Offset(1, 0))],
      strength: 0.5,
      paint: _p(),
      image: src,
      canvasSize: const Size(100, 100),
    );
    final LayerData layer =
        LayerData(id: 'l', history: <PaintContent>[smudge], currentIndex: 1);

    await _shift().shiftLayer(layer);

    expect(smudge.points.single.point, const Offset(15, -15));
    expect(smudge.points.single.delta, const Offset(1, 0));
    expect(smudge.canvasSize, const Size(120, 60));
    final ui.Image img = smudge.liveImage ?? smudge.image!;
    expect(img.width, 240);
    expect(await _redDot(img), const Offset(60, 20));
  });

  test('every frame moves even when the editor syncs sizes between frames', () async {
    DrawingController frame(double y) {
      final DrawingController c = DrawingController();
      c.drawConfig.value = c.drawConfig.value.copyWith(size: const Size(100, 100));
      c.layers.first.history.add(SimpleLine.data(
          startPoint: Offset(0, y), endPoint: Offset(10, y), paint: _p()));
      c.layers.first.currentIndex = 1;
      return c;
    }

    final List<DrawingController> frames = <DrawingController>[frame(50), frame(70)];
    // Like EditorController._onDrawConfigChanged: copy frame 1's size to all.
    frames.first.drawConfig.addListener(() {
      for (final DrawingController c in frames.skip(1)) {
        c.drawConfig.value =
            c.drawConfig.value.copyWith(size: frames.first.drawConfig.value.size);
      }
    });

    await CanvasShift.shiftFrames(frames,
        target: const Size(100, 50), fallback: const Size(100, 100));

    SimpleLine line(DrawingController c) => c.layers.first.history.single as SimpleLine;
    expect(line(frames[0]).startPoint, const Offset(0, 25));
    expect(line(frames[1]).startPoint, const Offset(0, 45));
    for (final DrawingController c in frames) {
      expect(c.drawConfig.value.size, const Size(100, 50));
    }
  });

  test('fit scale and offset', () {
    expect(CanvasShift.fitScale(const Size(100, 100), const Size(100, 50)), 0.5);
    expect(CanvasShift.fitScale(const Size(100, 50), const Size(100, 100)), 1.0);
    expect(CanvasShift.scaledCentreDelta(const Size(100, 100), const Size(100, 50), 0.5),
        const Offset(25, 0));
    expect(CanvasShift.scaledCentreDelta(const Size(100, 50), const Size(100, 100), 1.0),
        const Offset(0, 25));
  });

  test('fit scales points, line widths, radii, text, images and paths', () async {
    final PencilLine pencil = PencilLine.data(
        points: const <Offset>[Offset(10, 20), Offset(90, 80)], paint: _p());
    final SmoothLine smooth = SmoothLine.data(
        points: const <Offset>[Offset(0, 0)], strokeWidthList: <double>[6], paint: _p());
    final Circle circle = Circle.data(
        center: const Offset(50, 50),
        radius: 20,
        startPoint: const Offset(50, 50),
        endPoint: const Offset(70, 50),
        paint: _p());
    final TextContent text = TextContent.data(
        offset: const Offset(40, 40), text: 'Hi', scale: 2, rotation: 0,
        fontSize: 24, isBold: false, paint: _p());
    final ImageContent image = ImageContent.data(
        startPoint: const Offset(10, 10), size: const Offset(40, 20), paint: _p());
    final ImageContent fullImage =
        ImageContent.data(startPoint: Offset.zero, size: Offset.zero, paint: _p());
    final DrawPath path = DrawPath()
      ..moveTo(10, 10)
      ..relativeLineTo(20, 0);
    final Eraser eraser = Eraser.data(drawPath: path, paint: _p());
    final LayerData layer = LayerData(id: 'l', history: <PaintContent>[
      pencil, smooth, circle, text, image, fullImage, eraser,
    ], currentIndex: 7);

    await _fit().shiftLayer(layer);

    expect(pencil.points, const <Offset>[Offset(30, 10), Offset(70, 40)]);
    expect(pencil.paint.strokeWidth, 2);
    expect(smooth.strokeWidthList, <double>[3]);
    expect(circle.center, const Offset(50, 25));
    expect(circle.radius, 10);
    expect(circle.endPoint, const Offset(60, 25));
    expect(text.offset, const Offset(45, 20));
    expect(text.scale, 1);
    expect(image.startPoint, const Offset(30, 5));
    expect(image.size, const Offset(20, 10));
    expect(fullImage.startPoint, const Offset(25, 0),
        reason: 'a full-canvas image is pinned to the old canvas area');
    expect(fullImage.size, const Offset(50, 50));
    final Rect b = eraser.drawPath.path.getBounds();
    expect(b.topLeft, const Offset(30, 5));
    expect(b.right, 40, reason: 'relative steps are scaled');
    expect(eraser.paint.strokeWidth, 2);
  });

  test('fit scales group children and shares a paint only once', () async {
    final Paint shared = _p();
    final SimpleLine a = SimpleLine.data(
        startPoint: const Offset(0, 0), endPoint: const Offset(10, 10), paint: shared);
    final SimpleLine b = SimpleLine.data(
        startPoint: const Offset(0, 0), endPoint: const Offset(20, 0), paint: shared);
    final GroupContent group = GroupContent(
        children: <PaintContent>[a], boundsOffset: const Offset(20, 20));
    final OffsetContent off = OffsetContent(b, const Offset(10, 10));
    final LayerData layer =
        LayerData(id: 'l', history: <PaintContent>[group, off], currentIndex: 2);

    await _fit().shiftLayer(layer);

    expect(group.boundsOffset, const Offset(35, 10));
    expect((group.children.single as SimpleLine).endPoint, const Offset(5, 5),
        reason: 'children are relative: scaled, not moved');
    final OffsetContent movedOff = layer.history[1] as OffsetContent;
    expect(movedOff.id, off.id);
    expect(movedOff.shiftOffset, const Offset(5, 5));
    expect(b.endPoint, const Offset(35, 0));
    expect(shared.strokeWidth, 2, reason: 'a shared paint is scaled once');
  });

  test('fit redraws the fill picture scaled and centred', () async {
    final ui.Image src = await _imageWithBlock(100, 100, 40, 60, 4);
    final FillContent fill = FillContent.data(image: src, paint: _p());
    final LayerData layer =
        LayerData(id: 'l', history: <PaintContent>[fill], currentIndex: 1);

    await _fit().shiftLayer(layer);

    expect(fill.image!.width, 100);
    expect(fill.image!.height, 50);
    final Offset? dot = await _redDot(fill.image!);
    expect(dot, isNotNull);
    expect((dot! - const Offset(45, 30)).distance, lessThan(1.5));
  });

  test('fit on every frame', () async {
    DrawingController frame(double y) {
      final DrawingController c = DrawingController();
      c.drawConfig.value = c.drawConfig.value.copyWith(size: const Size(100, 100));
      c.layers.first.history.add(SimpleLine.data(
          startPoint: Offset(0, y), endPoint: Offset(100, y), paint: _p()));
      c.layers.first.currentIndex = 1;
      return c;
    }

    final List<DrawingController> frames = <DrawingController>[frame(50), frame(100)];
    await CanvasShift.shiftFrames(frames,
        target: const Size(100, 50), fallback: const Size(100, 100), fitContent: true);

    SimpleLine line(DrawingController c) => c.layers.first.history.single as SimpleLine;
    expect(line(frames[0]).startPoint, const Offset(25, 25));
    expect(line(frames[0]).endPoint, const Offset(75, 25));
    expect(line(frames[1]).startPoint, const Offset(25, 50));
    expect(line(frames[1]).paint.strokeWidth, 2);
  });
}
