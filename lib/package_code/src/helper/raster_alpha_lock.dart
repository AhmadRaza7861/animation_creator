import 'dart:typed_data';

/// Alpha lock for raster tools (smudge, blur).
///
/// Those tools edit a pixel buffer of the active layer instead of drawing
/// strokes, so the `srcATop` trick used for brushes does not apply. Instead
/// the layer's alpha is captured when the stroke starts and every pixel is
/// held to it: the tool may change colours, but cannot add pixels to empty
/// areas or remove existing ones.
///
/// Buffers are straight-alpha RGBA read as little-endian `Uint32`
/// (`0xAABBGGRR`), the layout both tools use.
class RasterAlphaLock {
  /// Alpha (0..255) of the active layer alone, one byte per pixel.
  Uint8List? mask;

  /// The tool's pixels at stroke start, used to restore the colour of a
  /// locked pixel the tool fully erased.
  Uint32List? original;

  bool get isReady => mask != null && original != null;

  /// Records the layer's pixels at stroke start (and their alpha as the mask).
  void capture(Uint32List pixels) {
    original = Uint32List.fromList(pixels);
    final Uint8List m = Uint8List(pixels.length);
    for (int i = 0; i < pixels.length; i++) {
      m[i] = (pixels[i] >> 24) & 0xFF;
    }
    mask = m;
  }

  /// Holds [pixels] to [mask] in place. Does nothing until both the mask and
  /// the original pixels are known and match the buffer size.
  void enforce(Uint32List pixels) {
    final Uint8List? m = mask;
    final Uint32List? o = original;
    if (m == null || o == null) return;
    if (m.length != pixels.length || o.length != pixels.length) return;
    for (int i = 0; i < pixels.length; i++) {
      final int a0 = m[i];
      final int p = pixels[i];
      if (a0 == 0) {
        if (p != 0) pixels[i] = 0;
        continue;
      }
      final int a = (p >> 24) & 0xFF;
      if (a == a0) continue;
      final int rgb = a == 0 ? (o[i] & 0x00FFFFFF) : (p & 0x00FFFFFF);
      pixels[i] = (a0 << 24) | rgb;
    }
  }
}
