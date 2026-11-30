import 'paint_content_decoder.dart';

import 'package:flutter/painting.dart';
import '../paint_extension/ex_offset.dart';
import '../paint_extension/ex_paint.dart';
import 'eraser.dart';
import 'eraser_hole.dart';
import 'paint_content.dart';

class GroupContent extends PaintContent {
  GroupContent({
    required this.children,
    this.boundsOffset = Offset.zero,
    Paint? paint,
  }) : super.paint(paint ?? Paint());

  factory GroupContent.fromJson(Map<String, dynamic> data) {
    final List<dynamic> childrenData = data['children'] as List<dynamic>? ?? [];
    return GroupContent(
      children: childrenData
          .map((childData) => decodePaintContent(
                childData['type'] as String,
                childData as Map<String, dynamic>,
              ))
          .where((element) => element != null)
          .cast<PaintContent>()
          .toList(),
      paint: jsonToPaint(data['paint'] as Map<String, dynamic>),
      boundsOffset: data['boundsOffset'] != null
          ? Offset(
              (data['boundsOffset']['dx'] as num).toDouble(),
              (data['boundsOffset']['dy'] as num).toDouble(),
            )
          : Offset.zero,
    );
  }

  List<PaintContent> children;
  Offset boundsOffset;

  @override
  String get contentType => 'GroupContent';

  @override
  void startDraw(Offset startPoint) {}

  @override
  void drawing(Offset nowPoint) {}

  @override
  void draw(Canvas canvas, Size size, bool deeper) {
    // A selection can carry the erasers that cut its strokes. Draw it in an
    // isolated layer so those erasers only cut the group itself, never the
    // drawings underneath wherever the group is moved to.
    final bool hasEraser =
        children.any((PaintContent c) => c is Eraser || c is EraserHole);
    if (hasEraser) {
      canvas.saveLayer(null, Paint());
    } else {
      canvas.save();
    }
    canvas.translate(boundsOffset.dx, boundsOffset.dy);
    for (PaintContent child in children) {
      child.draw(canvas, size, deeper);
    }
    canvas.restore();
  }

  @override
  Path getPath() {
    final Path path = Path();
    for (PaintContent child in children) {
      path.addPath(child.getPath(), boundsOffset);
    }
    return path;
  }

  @override
  GroupContent copy() => GroupContent(
    children: children.map((c) => c.copy()).toList(),
    boundsOffset: boundsOffset,
    paint: paint,
  );

  @override
  Map<String, dynamic> toContentJson() {
    return <String, dynamic>{
      'children': children.map((e) => e.toJson()).toList(),
      'paint': paint.toJson(),
      if (boundsOffset != Offset.zero) 'boundsOffset': boundsOffset.toJson(),
    };
  }

  @override
  Future<void> prepareExport() async {
    for (final child in children) {
      await child.prepareExport();
    }
  }
}
