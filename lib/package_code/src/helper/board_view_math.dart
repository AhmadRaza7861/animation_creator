import 'dart:math' as math;

import 'package:flutter/widgets.dart';

/// Math for the board's view transform (pan + zoom + rotation).
///
/// The view matrix is always a 2D similarity transform built from
/// translate / rotateZ / uniform scale, so it can be described by an angle,
/// a scale and a translation.
class BoardViewMath {
  BoardViewMath._();

  /// Rotation must pass this angle within one two-finger gesture before the
  /// canvas starts to turn, so a plain pinch-zoom never tilts it.
  static const double rotationDeadZone = 10 * math.pi / 180;

  /// On release, an angle this close to 0/90/180/270 degrees snaps to it.
  static const double snapThreshold = 7 * math.pi / 180;

  /// View rotation in radians, in (-pi, pi].
  static double angleOf(Matrix4 m) => math.atan2(m.storage[1], m.storage[0]);

  /// Uniform view scale.
  static double scaleOf(Matrix4 m) =>
      math.sqrt(m.storage[0] * m.storage[0] + m.storage[1] * m.storage[1]);

  static Offset translationOf(Matrix4 m) =>
      Offset(m.storage[12], m.storage[13]);

  /// Whole degrees for display, normalised to [0, 360).
  static int displayDegrees(Matrix4 m) {
    int d = (angleOf(m) * 180 / math.pi).round() % 360;
    if (d < 0) d += 360;
    return d;
  }

  /// Signed rotation (radians) that brings [angle] onto the nearest multiple
  /// of 90 degrees, or 0 when it is further than [threshold] from one.
  static double snapDelta(double angle, {double threshold = snapThreshold}) {
    const double quarter = math.pi / 2;
    final double target = (angle / quarter).roundToDouble() * quarter;
    final double delta = target - angle;
    return delta.abs() <= threshold ? delta : 0.0;
  }

  /// [m] rotated by [delta] radians around [pivot] (viewport coordinates).
  static Matrix4 rotateAround(Matrix4 m, double delta, Offset pivot) {
    final Matrix4 r = Matrix4.identity()
      ..translateByDouble(pivot.dx, pivot.dy, 0, 1)
      ..rotateZ(delta)
      ..translateByDouble(-pivot.dx, -pivot.dy, 0, 1);
    return r * m;
  }

  /// Interpolates between two view transforms through angle / scale /
  /// translation (a plain matrix lerp would skew the canvas mid-way).
  static Matrix4 lerp(Matrix4 a, Matrix4 b, double t) {
    final double angleA = angleOf(a);
    double angleB = angleOf(b);
    // Take the short way round.
    while (angleB - angleA > math.pi) {
      angleB -= 2 * math.pi;
    }
    while (angleB - angleA < -math.pi) {
      angleB += 2 * math.pi;
    }
    final double angle = angleA + (angleB - angleA) * t;
    final double scale = scaleOf(a) + (scaleOf(b) - scaleOf(a)) * t;
    final Offset tr = Offset.lerp(translationOf(a), translationOf(b), t)!;
    return Matrix4.identity()
      ..translateByDouble(tr.dx, tr.dy, 0, 1)
      ..rotateZ(angle)
      ..scaleByDouble(scale, scale, 1, 1);
  }
}
