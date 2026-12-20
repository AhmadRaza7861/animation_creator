import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../core/localization/app_localizations.dart';
import '../../../../core/services/stabilizer_prefs.dart';
import '../../../../package_code/src/drawing_controller.dart';

/// Fill (paint bucket) threshold section for the tool settings popup.
///
/// Low = only fills the exact colour, High = also fills across soft
/// (anti-aliased) edges and similar colours. Medium is the app's long-standing
/// default, so nothing changes for users who never touch it.
class FillThresholdControl extends StatefulWidget {
  const FillThresholdControl({super.key});

  /// Tolerance presets: Low, Medium (default), High.
  static const List<double> presets = <double>[
    0.05,
    DrawingController.defaultFillTolerance,
    0.30,
  ];

  @override
  State<FillThresholdControl> createState() => _FillThresholdControlState();
}

class _FillThresholdControlState extends State<FillThresholdControl> {
  late double _tolerance = DrawingController.fillTolerance;

  static const double _max = DrawingController.maxFillTolerance;

  @override
  void dispose() {
    StabilizerPrefs.flush();
    super.dispose();
  }

  void _set(double tolerance, {bool haptic = false}) {
    if (haptic) HapticFeedback.selectionClick();
    setState(() => _tolerance = tolerance);
    StabilizerPrefs.setFillTolerance(tolerance);
  }

  String _presetLabel(BuildContext context, int i) {
    switch (i) {
      case 0:
        return context.tr('fill_low');
      case 1:
        return context.tr('medium');
      default:
        return context.tr('fill_high');
    }
  }

  @override
  Widget build(BuildContext context) {
    final int percent = ((_tolerance / _max) * 100).round();
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            const Icon(
              Icons.format_color_fill_rounded,
              size: 15,
              color: Color(0xFF475569),
            ),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                context.tr('fill_threshold'),
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: Color(0xFF1E293B),
                ),
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2.5),
              decoration: BoxDecoration(
                color: ColorConstants.accent.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                '$percent%',
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: ColorConstants.accent,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 2),
        Text(
          context.tr('fill_threshold_hint'),
          style: const TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w500,
            color: Color(0xFF94A3B8),
          ),
        ),
        const SizedBox(height: 4),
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
            value: (_tolerance / _max).clamp(0.0, 1.0),
            onChanged: (double v) => _set(v * _max),
          ),
        ),
        const SizedBox(height: 4),
        Row(
          children: List<Widget>.generate(FillThresholdControl.presets.length, (
            int i,
          ) {
            final double p = FillThresholdControl.presets[i];
            final bool selected = (_tolerance - p).abs() < 0.012;
            return Expanded(
              child: Padding(
                padding: EdgeInsets.only(left: i == 0 ? 0 : 6),
                child: GestureDetector(
                  onTap: () => _set(p, haptic: true),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 150),
                    height: 30,
                    alignment: Alignment.center,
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
                    ),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        _presetLabel(context, i),
                        maxLines: 1,
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: selected
                              ? Colors.white
                              : const Color(0xFF475569),
                        ),
                      ),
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
