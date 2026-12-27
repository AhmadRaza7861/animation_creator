import 'dart:typed_data';

import 'package:dummy/package_code/src/helper/raster_alpha_lock.dart';
import 'package:flutter_test/flutter_test.dart';

int px(int r, int g, int b, int a) => (a << 24) | (b << 16) | (g << 8) | r;

void main() {
  test('smudged colour may change but alpha stays as before the stroke', () {
    final RasterAlphaLock lock = RasterAlphaLock()
      ..mask = Uint8List.fromList([255, 0, 128])
      ..original = Uint32List.fromList([
        px(255, 0, 0, 255),
        px(0, 0, 0, 0),
        px(0, 255, 0, 128),
      ]);
    // After the tool: pixel 0 recoloured, pixel 1 gained paint (empty area),
    // pixel 2 got more opaque.
    final Uint32List pixels = Uint32List.fromList([
      px(0, 0, 255, 255),
      px(9, 9, 9, 200),
      px(10, 20, 30, 255),
    ]);
    lock.enforce(pixels);
    expect(pixels[0], px(0, 0, 255, 255)); // colour change kept
    expect(pixels[1], 0); // empty area stays empty
    expect(pixels[2], px(10, 20, 30, 128)); // colour kept, alpha restored
  });

  test('a locked pixel the tool fully cleared gets its old colour back', () {
    final RasterAlphaLock lock = RasterAlphaLock()
      ..mask = Uint8List.fromList([200])
      ..original = Uint32List.fromList([px(1, 2, 3, 200)]);
    final Uint32List pixels = Uint32List.fromList([0]);
    lock.enforce(pixels);
    expect(pixels[0], px(1, 2, 3, 200));
  });

  test('does nothing until the mask is known or when sizes differ', () {
    final Uint32List pixels = Uint32List.fromList([px(9, 9, 9, 99)]);
    RasterAlphaLock().enforce(pixels);
    expect(pixels[0], px(9, 9, 9, 99));
    (RasterAlphaLock()
          ..mask = Uint8List.fromList([0, 0])
          ..original = Uint32List(2))
        .enforce(pixels);
    expect(pixels[0], px(9, 9, 9, 99));
  });

  test('capture records the pixels and their alpha as the mask', () {
    final RasterAlphaLock lock = RasterAlphaLock();
    final Uint32List start = Uint32List.fromList([px(1, 2, 3, 0), px(4, 5, 6, 77)]);
    lock.capture(start);
    expect(lock.isReady, isTrue);
    expect(lock.mask, [0, 77]);
    start[1] = 0; // later edits to the tool buffer must not alter the copy
    expect(lock.original![1], px(4, 5, 6, 77));
  });
}
