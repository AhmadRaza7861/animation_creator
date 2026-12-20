import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../core/localization/app_localizations.dart';
import '../../../../core/services/stabilizer_prefs.dart';
import '../../../../package_code/src/drawing_controller.dart';
import '../../../../package_code/src/helper/stroke_stabilizer.dart';

/// Brush stabilizer section for the brush settings popup.
///
/// Header + hint, a live preview that shows a shaky line being smoothed at
/// the current strength, a 0–100% slider and quick presets.
class StabilizerControl extends StatefulWidget {
  const StabilizerControl({super.key, this.onChanged});

  /// Called after the strength changes (e.g. to refresh a toolbar badge).
  final ValueChanged<double>? onChanged;

  static const List<double> presets = <double>[0.0, 0.3, 0.55, 0.85];

  @override
  State<StabilizerControl> createState() => _StabilizerControlState();
}

class _StabilizerControlState extends State<StabilizerControl> {
  late double _value = DrawingController.stabilizerStrength;

  @override
  void dispose() {
    // Popup closed: save the last change immediately.
    StabilizerPrefs.flush();
    super.dispose();
  }

  void _set(double v, {bool haptic = false}) {
    if (haptic) HapticFeedback.selectionClick();
    setState(() => _value = v);
    StabilizerPrefs.set(v);
    widget.onChanged?.call(v);
  }

  String _presetLabel(BuildContext context, int i) {
    switch (i) {
      case 0:
        return context.tr('off');
      case 1:
        return context.tr('stab_light');
      case 2:
        return context.tr('medium');
      default:
        return context.tr('stab_strong');
    }
  }

  @override
  Widget build(BuildContext context) {
    final bool isOff = _value <= 0.0;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Header
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Expanded(
              child: Row(
                children: [
                  const Icon(
                    Icons.gesture_rounded,
                    size: 15,
                    color: Color(0xFF475569),
                  ),
                  const SizedBox(width: 6),
                  Flexible(
                    child: Text(
                      context.tr('stabilizer'),
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: Color(0xFF1E293B),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            AnimatedContainer(
              duration: const Duration(milliseconds: 150),
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2.5),
              decoration: BoxDecoration(
                color: isOff
                    ? const Color(0xFFF1F5F9)
                    : ColorConstants.accent.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                isOff ? context.tr('off') : '${(_value * 100).round()}%',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: isOff
                      ? const Color(0xFF64748B)
                      : ColorConstants.accent,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 2),
        Text(
          context.tr('stabilizer_hint'),
          style: const TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w500,
            color: Color(0xFF94A3B8),
          ),
        ),
        const SizedBox(height: 8),

        // Live preview: faint shaky input vs. the stabilized result.
        Container(
          height: 40,
          decoration: BoxDecoration(
            color: const Color(0xFFF8FAFC),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: const Color(0xFFE2E8F0)),
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: RepaintBoundary(
              child: CustomPaint(
                painter: StabilizerPreviewPainter(
                  strength: _value,
                  color: ColorConstants.accent,
                ),
                size: Size.infinite,
              ),
            ),
          ),
        ),
        const SizedBox(height: 6),

        // Slider
        SliderTheme(
          data: SliderTheme.of(context).copyWith(
            trackHeight: 5,
            activeTrackColor: ColorConstants.accent,
            inactiveTrackColor: const Color(0xFFF1F5F9),
            thumbColor: Colors.white,
            thumbShape: const RoundSliderThumbShape(
              enabledThumbRadius: 8,
              elevation: 3,
              pressedElevation: 5,
            ),
            overlayColor: ColorConstants.accent.withValues(alpha: 0.15),
            overlayShape: const RoundSliderOverlayShape(overlayRadius: 16),
            trackShape: const RoundedRectSliderTrackShape(),
          ),
          child: Slider(
            value: _value.clamp(0.0, 1.0),
            min: 0.0,
            max: 1.0,
            onChanged: (double v) {
              // Snap the very low end to a clean "Off".
              _set(v < 0.02 ? 0.0 : v);
            },
          ),
        ),
        const SizedBox(height: 4),

        // Quick presets
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: List<Widget>.generate(StabilizerControl.presets.length, (
            int i,
          ) {
            final double p = StabilizerControl.presets[i];
            final bool selected = (_value - p).abs() < 0.04;
            return GestureDetector(
              onTap: () => _set(p, haptic: true),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 150),
                width: 54,
                height: 30,
                alignment: Alignment.center,
                padding: const EdgeInsets.symmetric(horizontal: 2),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(10),
                  color: selected
                      ? ColorConstants.accent
                      : const Color(0xFFF8FAFC),
                  border: Border.all(
                    color: selected
                        ? Colors.transparent
                        : const Color(0xFFE2E8F0),
                  ),
                  boxShadow: selected
                      ? [
                          BoxShadow(
                            color: ColorConstants.accent.withValues(alpha: 0.3),
                            blurRadius: 6,
                            offset: const Offset(0, 2),
                          ),
                        ]
                      : null,
                ),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    _presetLabel(context, i),
                    maxLines: 1,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: selected ? Colors.white : const Color(0xFF475569),
                    ),
                  ),
                ),
              ),
            );
          }),
        ),
      ],
    );
  }
}

/// Draws a fixed shaky "finger" line (faint) and the same line passed through
/// the real [StrokeStabilizer] at [strength] (solid), so the user sees exactly
/// what the slider does.
class StabilizerPreviewPainter extends CustomPainter {
  StabilizerPreviewPainter({required this.strength, required this.color});

  final double strength;
  final Color color;

  static const int _samples = 90;
  static const int _stepMicros = 8000; // ~120 Hz touch

  /// Normalized (0..1) shaky input, generated once and reused.
  static final List<Offset> _shakyUnit = _buildShaky();

  static List<Offset> _buildShaky() {
    final math.Random rnd = math.Random(7);
    return List<Offset>.generate(_samples, (int i) {
      final double t = i / (_samples - 1);
      final double wave = math.sin(t * math.pi * 2.2) * 0.22;
      final double jitter = (rnd.nextDouble() - 0.5) * 0.34;
      return Offset(t, 0.5 + wave + jitter);
    });
  }

  @override
  void paint(Canvas canvas, Size size) {
    const double padX = 10;
    const double padY = 7;
    final double w = size.width - padX * 2;
    final double h = size.height - padY * 2;
    if (w <= 0 || h <= 0) return;

    Offset map(Offset u) => Offset(padX + u.dx * w, padY + u.dy * h);

    final Path raw = Path();
    final Path smooth = Path();
    final StrokeStabilizer st = StrokeStabilizer();
    final bool on = strength > 0.0;

    for (int i = 0; i < _samples; i++) {
      final Offset p = map(_shakyUnit[i]);
      if (i == 0) {
        raw.moveTo(p.dx, p.dy);
        smooth.moveTo(p.dx, p.dy);
        if (on) st.begin(p, strength, 0);
        continue;
      }
      raw.lineTo(p.dx, p.dy);
      final Offset s = on ? st.filter(p, i * _stepMicros) : p;
      smooth.lineTo(s.dx, s.dy);
    }
    if (on) {
      for (final Offset s in st.catchUp(map(_shakyUnit.last))) {
        smooth.lineTo(s.dx, s.dy);
      }
    }

    if (on) {
      canvas.drawPath(
        raw,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.2
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round
          ..color = const Color(0xFFCBD5E1),
      );
    }
    canvas.drawPath(
      smooth,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.6
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..color = color,
    );
  }

  @override
  bool shouldRepaint(StabilizerPreviewPainter old) =>
      old.strength != strength || old.color != color;
}
