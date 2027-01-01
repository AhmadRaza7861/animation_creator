import 'package:flutter/material.dart';

import '../../../../core/constants/app_colors.dart';

/// Compact slider with an icon and its value, for the row above the frames.
class QuickSlider extends StatelessWidget {
  const QuickSlider({
    super.key,
    required this.icon,
    required this.semanticLabel,
    required this.value,
    required this.min,
    required this.max,
    required this.valueText,
    required this.onChanged,
  });

  final Widget icon;
  final String semanticLabel;
  final double value;
  final double min;
  final double max;
  final String valueText;
  final ValueChanged<double> onChanged;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        const SizedBox(width: 8),
        icon,
        Expanded(
          child: SliderTheme(
            data: SliderTheme.of(context).copyWith(
              trackHeight: 4,
              activeTrackColor: ColorConstants.accent,
              inactiveTrackColor: const Color(0xFFE2E8F0),
              thumbColor: Colors.white,
              thumbShape: const RoundSliderThumbShape(
                enabledThumbRadius: 8,
                elevation: 3,
              ),
              overlayColor: ColorConstants.accent.withValues(alpha: 0.15),
              overlayShape: const RoundSliderOverlayShape(overlayRadius: 14),
              trackShape: const RoundedRectSliderTrackShape(),
            ),
            child: Slider(
              value: value.clamp(min, max).toDouble(),
              min: min,
              max: max,
              semanticFormatterCallback: (_) => '$semanticLabel $valueText',
              onChanged: onChanged,
            ),
          ),
        ),
        SizedBox(
          width: 34,
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              valueText,
              maxLines: 1,
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: Color(0xFF334155),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
