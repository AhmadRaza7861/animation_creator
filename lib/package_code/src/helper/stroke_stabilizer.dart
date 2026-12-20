import 'dart:math' as math;
import 'dart:ui';

/// Brush stabilizer ("StreamLine"-style stroke smoothing).
///
/// The drawn point trails the finger and glides toward it with a
/// time-based exponential filter, which removes hand shake while keeping the
/// overall gesture. Time-based (not per-event) so it feels identical on
/// 60 Hz, 120 Hz and 240 Hz touch screens.
///
/// Cost per pointer event is O(1) with no allocations beyond the returned
/// [Offset], so it has no measurable impact on drawing performance.
class StrokeStabilizer {
  /// Smallest / largest smoothing time constant in milliseconds.
  /// Strength is mapped through a curve so the low end of the slider gives
  /// fine control (subtle smoothing) and the top end gives strong inking.
  static const double minTimeConstantMs = 6.0;
  static const double maxTimeConstantMs = 120.0;

  /// Simulated frame step used to glide the line to the finger on lift.
  static const double catchUpStepMs = 8.0;
  static const int maxCatchUpSteps = 40;

  Offset? _pos;
  double _pressure = 1.0;
  int? _lastMicros;
  double _tauMs = 0.0;
  double _lastAlpha = 1.0;

  bool get isTracking => _pos != null;

  /// Current smoothed position (null when not tracking a stroke).
  Offset? get position => _pos;

  /// Maps a 0..1 slider strength to a filter time constant in ms.
  static double timeConstantFor(double strength) {
    final double s = strength.clamp(0.0, 1.0);
    if (s <= 0.0) return 0.0;
    return minTimeConstantMs +
        (maxTimeConstantMs - minTimeConstantMs) * math.pow(s, 1.6);
  }

  /// Starts a new stroke at [point].
  void begin(Offset point, double strength, int micros, [double? pressure]) {
    _pos = point;
    _pressure = pressure ?? 1.0;
    _lastMicros = micros;
    _tauMs = timeConstantFor(strength);
    _lastAlpha = 1.0;
  }

  /// Feeds a raw finger sample and returns the stabilized point.
  Offset filter(Offset raw, int micros) {
    final Offset? pos = _pos;
    if (pos == null || _tauMs <= 0.0) {
      _pos = raw;
      _lastMicros = micros;
      return raw;
    }
    final int last = _lastMicros ?? micros;
    // Clamp dt: duplicate timestamps still move a little, and a long pause
    // (e.g. finger resting) does not snap the line across the canvas.
    final double dtMs = ((micros - last) / 1000.0).clamp(0.5, 40.0);
    _lastMicros = micros;
    final double alpha = 1.0 - math.exp(-dtMs / _tauMs);
    _lastAlpha = alpha;
    final Offset next = pos + (raw - pos) * alpha;
    _pos = next;
    return next;
  }

  /// Smooths pressure with the same filter as position so width/strength
  /// stays in step with the lagging point (used by smudge and blur).
  double filterPressure(double raw) {
    if (_tauMs <= 0.0) {
      _pressure = raw;
      return raw;
    }
    // Same alpha as the last position step, so both stay in sync.
    _pressure = _pressure + (raw - _pressure) * _lastAlpha;
    return _pressure;
  }

  double get pressure => _pressure;

  /// Points that glide the line from its current smoothed position to the
  /// finger's lift position [target], easing out like the finger was held
  /// still, so strokes always end exactly where the finger lifted.
  List<Offset> catchUp(Offset target) {
    final Offset? start = _pos;
    if (start == null) return const <Offset>[];
    if ((target - start).distance < 0.5) {
      _pos = target;
      return const <Offset>[];
    }
    final List<Offset> out = <Offset>[];
    if (_tauMs > 0.0) {
      final double alpha = 1.0 - math.exp(-catchUpStepMs / _tauMs);
      Offset p = start;
      for (int i = 0; i < maxCatchUpSteps; i++) {
        p = p + (target - p) * alpha;
        if ((target - p).distance < 0.75) break;
        out.add(p);
      }
    }
    out.add(target);
    _pos = target;
    return out;
  }

  void reset() {
    _pos = null;
    _lastMicros = null;
    _pressure = 1.0;
    _tauMs = 0.0;
  }
}
