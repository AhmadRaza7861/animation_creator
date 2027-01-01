import 'package:flutter/material.dart';

import '../../../../core/constants/app_colors.dart';

/// White rounded popup used by the buttons of the slider row.
final MenuStyle quickMenuStyle = MenuStyle(
  padding: WidgetStateProperty.all(EdgeInsets.zero),
  shape: WidgetStateProperty.all(
    RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
  ),
  backgroundColor: WidgetStateProperty.all(Colors.white),
  elevation: WidgetStateProperty.all(12),
  shadowColor: WidgetStateProperty.all(Colors.black.withValues(alpha: 0.12)),
  surfaceTintColor: WidgetStateProperty.all(Colors.transparent),
);

/// Compact slider with an icon and its value, for the row above the frames.
/// Tapping the value opens the quick [presets].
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
    required this.presets,
    required this.presetText,
    required this.preview,
    required this.menuController,
  });

  final Widget icon;
  final String semanticLabel;
  final double value;
  final double min;
  final double max;
  final String valueText;
  final ValueChanged<double> onChanged;
  final List<double> presets;
  final String Function(double value) presetText;

  /// Shows what the current value looks like, above the presets.
  final Widget preview;
  final MenuController menuController;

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
        MenuAnchor(
          controller: menuController,
          style: quickMenuStyle,
          menuChildren: [_buildPresets()],
          builder: (context, menu, _) => Semantics(
            button: true,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => menu.isOpen ? menu.close() : menu.open(),
              child: SizedBox(
                height: 40,
                child: Center(
                  child: Container(
                    width: 38,
                    height: 24,
                    padding: const EdgeInsets.symmetric(horizontal: 3),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: const Color(0xFFF1F5F9),
                      borderRadius: BorderRadius.circular(8),
                    ),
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
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildPresets() {
    // Exactly one preset is marked, and only when the value is really on it.
    final String current = presetText(value);
    return Container(
      width: 268,
      padding: const EdgeInsets.all(16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            height: 60,
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: const Color(0xFFE2E8F0)),
            ),
            child: preview,
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              for (final double p in presets)
                Expanded(
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => onChanged(p),
                    child: Container(
                      height: 32,
                      margin: const EdgeInsets.symmetric(horizontal: 2),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(10),
                        color: presetText(p) == current
                            ? ColorConstants.accent
                            : const Color(0xFFF8FAFC),
                        border: Border.all(
                          color: presetText(p) == current
                              ? Colors.transparent
                              : const Color(0xFFE2E8F0),
                        ),
                      ),
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          presetText(p),
                          maxLines: 1,
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: presetText(p) == current
                                ? Colors.white
                                : const Color(0xFF475569),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
