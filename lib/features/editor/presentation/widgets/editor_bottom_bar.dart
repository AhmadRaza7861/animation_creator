import 'package:flutter/material.dart';

import '../../../../core/constants/app_colors.dart';
import 'editor_view_layout.dart';

/// One button of the fixed bottom bar.
class EditorBarItem {
  const EditorBarItem({
    required this.id,
    required this.label,
    required this.iconBuilder,
    required this.onTap,
    this.onLongPress,
    this.isActive = false,
    this.isHighlighted = false,
    this.badge,
  });

  final String id;
  final String label;
  final Widget Function(Color color) iconBuilder;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;

  /// Shown in the accent colour.
  final bool isActive;

  /// Also gets a tinted background (the tool being used).
  final bool isHighlighted;
  final int? badge;
}

/// Fixed bottom bar: every button always in the same place, never scrolls.
///
/// With [ghost] the bar has no background or labels: faint round buttons that
/// still work, and touches between them reach the canvas.
class EditorBottomBar extends StatelessWidget {
  const EditorBottomBar({super.key, required this.items, this.ghost = false});

  final List<EditorBarItem> items;
  final bool ghost;

  @override
  Widget build(BuildContext context) {
    final Widget row = Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 680),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: Row(
            children: [
              for (final EditorBarItem item in items)
                Expanded(
                  child: ghost
                      ? Center(child: _GhostButton(item: item))
                      : _BarButton(item: item),
                ),
            ],
          ),
        ),
      ),
    );
    if (ghost) {
      return SizedBox(height: EditorViewLayout.bottomBar, child: row);
    }
    return Container(
      height: EditorViewLayout.bottomBar,
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border(top: BorderSide(color: Colors.grey.shade200)),
      ),
      child: row,
    );
  }
}

/// Icon-only buttons kept at the end of a bar that replaces the main one.
class EditorBarSideButtons extends StatelessWidget {
  const EditorBarSideButtons({super.key, required this.items});

  final List<EditorBarItem> items;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: EditorViewLayout.bottomBar,
      padding: const EdgeInsetsDirectional.only(end: 6),
      decoration: BoxDecoration(
        color: Colors.white,
        border: BorderDirectional(
          top: BorderSide(color: Colors.grey.shade200),
          start: BorderSide(color: Colors.grey.shade200),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final EditorBarItem item in items)
            Semantics(
              button: true,
              selected: item.isActive,
              label: item.label,
              child: GestureDetector(
                key: ValueKey<String>('bar_${item.id}'),
                behavior: HitTestBehavior.opaque,
                onTap: item.onTap,
                onLongPress: item.onLongPress,
                child: SizedBox(
                  width: 42,
                  height: EditorViewLayout.bottomBar,
                  child: Center(
                    child: _IconWithBadge(
                      item: item,
                      color: item.isActive
                          ? ColorConstants.accent
                          : const Color(0xFF334155),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _BarButton extends StatelessWidget {
  const _BarButton({required this.item});

  final EditorBarItem item;

  @override
  Widget build(BuildContext context) {
    final Color color = item.isActive
        ? ColorConstants.accent
        : const Color(0xFF334155);
    return Semantics(
      button: true,
      selected: item.isActive,
      child: GestureDetector(
        key: ValueKey<String>('bar_${item.id}'),
        behavior: HitTestBehavior.opaque,
        onTap: item.onTap,
        onLongPress: item.onLongPress,
        child: Container(
          margin: const EdgeInsets.symmetric(horizontal: 1, vertical: 4),
          padding: const EdgeInsets.symmetric(horizontal: 2),
          decoration: BoxDecoration(
            color: item.isHighlighted
                ? ColorConstants.accent.withValues(alpha: 0.10)
                : Colors.transparent,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              _IconWithBadge(item: item, color: color),
              const SizedBox(height: 4),
              Flexible(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    item.label,
                    maxLines: 1,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: item.isActive
                          ? FontWeight.w700
                          : FontWeight.w600,
                      color: color,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _GhostButton extends StatelessWidget {
  const _GhostButton({required this.item});

  final EditorBarItem item;

  @override
  Widget build(BuildContext context) {
    // "Show" must be easy to find; everything else stays faint.
    final bool solid = item.id == 'hide';
    return EditorGhostButton(
      key: ValueKey<String>('bar_${item.id}'),
      tooltip: item.label,
      solid: solid,
      onTap: item.onTap,
      onLongPress: item.onLongPress,
      child: item.iconBuilder(
        solid
            ? Colors.white
            : item.isActive
            ? ColorConstants.accent
            : const Color(0xFF334155),
      ),
    );
  }
}

/// Small round see-through button used while the tools are hidden.
class EditorGhostButton extends StatelessWidget {
  const EditorGhostButton({
    super.key,
    required this.tooltip,
    required this.onTap,
    required this.child,
    this.onLongPress,
    this.solid = false,
  });

  final String tooltip;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final Widget child;
  final bool solid;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: tooltip,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        onLongPress: onLongPress,
        child: SizedBox(
          width: 46,
          height: 48,
          child: Center(
            child: Container(
              width: 40,
              height: 40,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: solid
                    ? ColorConstants.accent
                    : Colors.white.withValues(alpha: 0.40),
                border: Border.all(
                  color: solid
                      ? Colors.white
                      : const Color(0xFF64748B).withValues(alpha: 0.25),
                ),
              ),
              child: Opacity(opacity: solid ? 1.0 : 0.55, child: child),
            ),
          ),
        ),
      ),
    );
  }
}

class _IconWithBadge extends StatelessWidget {
  const _IconWithBadge({required this.item, required this.color});

  final EditorBarItem item;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final Widget icon = SizedBox(
      width: 24,
      height: 24,
      child: Center(child: item.iconBuilder(color)),
    );
    final int? badge = item.badge;
    if (badge == null) return icon;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        icon,
        PositionedDirectional(
          top: -4,
          end: -8,
          child: Container(
            constraints: const BoxConstraints(minWidth: 15, minHeight: 15),
            padding: const EdgeInsets.symmetric(horizontal: 3),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: ColorConstants.primary,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: Colors.white, width: 1.2),
            ),
            child: Text(
              '$badge',
              textScaler: TextScaler.noScaling,
              style: const TextStyle(
                fontSize: 8,
                height: 1,
                fontWeight: FontWeight.w800,
                color: Colors.white,
              ),
            ),
          ),
        ),
      ],
    );
  }
}
