import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/painting.dart';
import '../paint_extension/ex_offset.dart';
import '../paint_extension/ex_paint.dart';
import 'paint_content.dart';

/// Custom drawn image
class ImageContent extends PaintContent {
  ImageContent(this.image, {this.imageUrl = ''});

  ImageContent.data({
    required this.startPoint,
    required this.size,
    this.image,
    this.imageUrl,
    required Paint paint,
  }) : super.paint(paint);

  factory ImageContent.fromJson(Map<String, dynamic> data) {
    return ImageContent.data(
      startPoint: data['startPoint'] != null
          ? jsonToOffset(data['startPoint'] as Map<String, dynamic>)
          : Offset.zero,
      size: data['size'] != null
          ? jsonToOffset(data['size'] as Map<String, dynamic>)
          : Offset.zero,
      imageUrl: data['imageUrl'] as String?,
      image: null, // Asynchronously rehydrated
      paint: data['paint'] != null
          ? jsonToPaint(data['paint'] as Map<String, dynamic>)
          : Paint(),
    );
  }

  Offset startPoint = Offset.zero;
  Offset size = Offset.zero;
  String? imageUrl;
  ui.Image? image;

  @override
  String get contentType => 'ImageContent';

  @override
  void startDraw(Offset startPoint) => this.startPoint = startPoint;

  @override
  void drawing(Offset nowPoint) => size = nowPoint - startPoint;

  @override
  void draw(Canvas canvas, Size size, bool deeper) {
    if (image == null) return;
    final bool isZeroSize = this.size == Offset.zero || (this.size.dx == 0 && this.size.dy == 0);
    final Rect rect = isZeroSize
        ? (Offset.zero & size)
        : Rect.fromPoints(startPoint, startPoint + this.size);
    paintImage(
      canvas: canvas,
      rect: rect,
      image: image!,
      fit: BoxFit.contain,
    );
  }

  @override
  ImageContent copy() => ImageContent.data(
        startPoint: startPoint,
        size: size,
        image: image,
        imageUrl: imageUrl,
        paint: paint.copyWith(),
      );

  @override
  Path getPath() {
    return Path()..addRect(Rect.fromPoints(startPoint, startPoint + size));
  }

  @override
  Map<String, dynamic> toContentJson() {
    return <String, dynamic>{
      'startPoint': startPoint.toJson(),
      'size': size.toJson(),
      'imageUrl': imageUrl,
      'paint': paint.toJson(),
    };
  }

  @override
  Future<void> prepareExport() async {
    if (image == null && imageUrl != null && imageUrl!.isNotEmpty) {
      try {
        if (imageUrl!.startsWith('assets/')) {
          final ByteData data = await rootBundle.load(imageUrl!);
          image = await _decode(data.buffer.asUint8List());
        } else {
          final File file = File(imageUrl!);
          if (await file.exists()) {
            image = await _decode(await file.readAsBytes());
          }
        }
      } catch (e) {
        debugPrint('[ImageContent] Could not load $imageUrl for export: $e');
      }
    }
  }

  /// `decodeImageFromList` never calls its callback for damaged bytes, so
  /// awaiting it hung export forever. instantiateImageCodec throws instead.
  static Future<ui.Image> _decode(Uint8List bytes) async {
    final ui.Codec codec = await ui.instantiateImageCodec(bytes);
    try {
      return (await codec.getNextFrame()).image;
    } finally {
      codec.dispose();
    }
  }
}
