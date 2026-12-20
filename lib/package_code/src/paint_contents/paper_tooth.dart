import 'dart:async';
import 'dart:isolate';
import 'dart:math';
import 'dart:typed_data';
import 'dart:ui' as ui;

/// Paper texture ("tooth") used by dry media such as graphite and crayon.
///
/// Real pencil marks are textured by the paper: graphite catches on the
/// paper's raised fibres and skips the valleys, leaving tiny light gaps.
/// This bakes ONE small seamless grayscale tile (once per app run) that
/// brushes use as an [ui.ImageShader]. The stroke body is then filled in a
/// single draw call, which is far cheaper than scattering grain dots.
///
/// The texture is anchored to the canvas (like real paper), so overlapping
/// strokes reveal the same paper grain and build up naturally.
class PaperTooth {
  PaperTooth._();

  /// Power of two: GPUs repeat these seamlessly (non-power-of-two tiles
  /// showed seam lines on iPhone/Impeller).
  static const int _size = 256;

  /// How much graphite lands in the paper valleys, one tile per level
  /// (0.25 = deep grainy texture, 0.85 = almost smooth). Baked into the
  /// tiles because Impeller draws seams with colour-matrix filters on
  /// repeating textures (verified on iPhone); a plain srcIn tint is safe.
  static const List<double> floors = <double>[0.25, 0.45, 0.65, 0.85];

  static List<ui.Image>? _tiles;
  static Future<void>? _loading;
  static final Map<int, ui.ImageShader> _shaders = <int, ui.ImageShader>{};

  /// True once the textures are ready.
  static bool get isReady => _tiles != null;

  /// Builds the tile on a background isolate and uploads it. Safe to call
  /// many times; never throws. The app calls this at startup.
  static Future<void> warmUp() => _loading ??= _load();

  static Future<void> _load() async {
    try {
      final List<Uint8List> all = await Isolate.run(_bakePixels);
      final List<ui.Image> tiles = <ui.Image>[];
      for (final Uint8List rgba in all) {
        final Completer<ui.Image> done = Completer<ui.Image>();
        ui.decodeImageFromPixels(rgba, _size, _size, ui.PixelFormat.rgba8888, done.complete);
        tiles.add(await done.future);
      }
      _tiles = tiles;
    } catch (_) {
      _loading = null; // allow a retry later
    }
  }

  /// Seamless paper noise as RGBA pixels (white, alpha = graphite), one
  /// buffer per entry of [floors]. Pure Dart so it runs off the UI thread.
  static List<Uint8List> _bakePixels() {
    final Float32List noise = Float32List(_size * _size);
    // (cell size in px, weight): fine fibres dominate, a little coarse
    // variation keeps it from looking like uniform static. Every cell size
    // divides 256, so the tile wraps without a visible edge.
    const List<List<double>> octaves = <List<double>>[
      <double>[2, 0.55],
      <double>[4, 0.27],
      <double>[8, 0.11],
      <double>[32, 0.07],
    ];
    final Random rnd = Random(20261213);
    for (final List<double> o in octaves) {
      final int cell = o[0].toInt();
      final double weight = o[1];
      final int n = _size ~/ cell;
      final Float32List lattice = Float32List(n * n);
      for (int i = 0; i < lattice.length; i++) {
        lattice[i] = rnd.nextDouble();
      }
      for (int y = 0; y < _size; y++) {
        final double fy = y / cell;
        final int y0 = fy.floor() % n;
        final int y1 = (y0 + 1) % n;
        double ty = fy - fy.floor();
        ty = ty * ty * (3 - 2 * ty);
        for (int x = 0; x < _size; x++) {
          final double fx = x / cell;
          final int x0 = fx.floor() % n;
          final int x1 = (x0 + 1) % n;
          double tx = fx - fx.floor();
          tx = tx * tx * (3 - 2 * tx);
          final double a = lattice[y0 * n + x0];
          final double b = lattice[y0 * n + x1];
          final double c = lattice[y1 * n + x0];
          final double d = lattice[y1 * n + x1];
          final double top = a + (b - a) * tx;
          final double bottom = c + (d - c) * tx;
          noise[y * _size + x] += (top + (bottom - top) * ty) * weight;
        }
      }
    }
    final Float32List catchAmount = Float32List(noise.length);
    for (int i = 0; i < noise.length; i++) {
      // Soft threshold: ~30% of the paper are light valleys.
      double t = ((noise[i] - 0.40) / 0.16).clamp(0.0, 1.0);
      catchAmount[i] = t * t * (3 - 2 * t);
    }
    return <Uint8List>[
      for (final double f in floors)
        () {
          final Uint8List out = Uint8List(_size * _size * 4);
          for (int i = 0; i < catchAmount.length; i++) {
            out[i * 4] = 255;
            out[i * 4 + 1] = 255;
            out[i * 4 + 2] = 255;
            out[i * 4 + 3] = (255 * (f + (1 - f) * catchAmount[i])).round().clamp(4, 255);
          }
          return out;
        }(),
    ];
  }

  /// Repeating paper shader. [scale] > 1 gives a coarser grain (crayon);
  /// [floor] picks the nearest valley-fill level from [floors]. Null until
  /// [warmUp] has finished, or when [floor] is so high the texture would be
  /// invisible (callers then draw a plain fill).
  static ui.ImageShader? shader(double scale, double floor) {
    final List<ui.Image>? tiles = _tiles;
    if (tiles == null) {
      warmUp();
      return null;
    }
    if (floor > 0.93) return null;
    int level = 0;
    for (int i = 1; i < floors.length; i++) {
      if ((floors[i] - floor).abs() < (floors[level] - floor).abs()) level = i;
    }
    final ui.Image tile = tiles[level];
    final int key = level * 1000 + (scale * 20).round().clamp(4, 200);
    final ui.ImageShader? cached = _shaders[key];
    if (cached != null) return cached;
    // The noise was designed at 192 px; keep the same grain size on 256.
    final double s = (key % 1000) / 20.0 * 0.75;
    final Float64List m = Float64List(16)
      ..[0] = s
      ..[5] = s
      ..[10] = 1
      ..[15] = 1;
    final ui.ImageShader shader = ui.ImageShader(
      tile,
      ui.TileMode.repeated,
      ui.TileMode.repeated,
      m,
      filterQuality: ui.FilterQuality.low,
    );
    _shaders[key] = shader;
    return shader;
  }

  /// Colours the tile: RGB = [color], alpha = [color] alpha × tile alpha.
  static ui.ColorFilter tint(ui.Color color) =>
      ui.ColorFilter.mode(color, ui.BlendMode.srcIn);
}
