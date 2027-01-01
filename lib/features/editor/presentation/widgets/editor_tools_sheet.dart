import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../core/localization/app_localizations.dart';

/// One editor tool: what it looks like and what choosing it does.
class EditorTool {
  const EditorTool({
    required this.id,
    required this.label,
    required this.onTap,
    this.svgAsset,
    this.icon,
    this.isSelected = false,
  });

  final String id;
  final String label;
  final String? svgAsset;
  final IconData? icon;
  final bool isSelected;
  final VoidCallback onTap;
}

class EditorToolGroup {
  const EditorToolGroup(this.title, this.tools);

  final String title;
  final List<EditorTool> tools;
}

/// Every tool in one place, with its name. No scrolling to find one.
class EditorToolsSheet extends StatelessWidget {
  const EditorToolsSheet({super.key, required this.groups});

  final List<EditorToolGroup> groups;

  static Future<void> show(
    BuildContext context,
    List<EditorToolGroup> groups,
  ) async {
    final EditorTool? picked = await showModalBottomSheet<EditorTool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      constraints: const BoxConstraints(maxWidth: 560),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => EditorToolsSheet(groups: groups),
    );
    // Run the tool after the sheet has gone, so dialogs and sheets it opens
    // belong to the editor.
    picked?.onTap();
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: const Color(0xFFCBD5E1),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            for (final EditorToolGroup group in groups) ...[
              Padding(
                padding: const EdgeInsets.fromLTRB(4, 14, 4, 8),
                child: Text(
                  group.title,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFF64748B),
                  ),
                ),
              ),
              LayoutBuilder(
                builder: (context, constraints) {
                  const double gap = 8.0;
                  final double width = ((constraints.maxWidth - gap * 3) / 4)
                      .floorToDouble();
                  return Wrap(
                    spacing: gap,
                    runSpacing: gap,
                    children: [
                      for (final EditorTool tool in group.tools)
                        SizedBox(
                          width: width,
                          height: 72,
                          child: _ToolTile(tool: tool),
                        ),
                    ],
                  );
                },
              ),
            ],
          ],
        ),
      ),
    );
  }

  static List<EditorToolGroup> group(
    BuildContext context,
    List<EditorTool> tools,
  ) {
    List<EditorTool> pick(List<String> ids) => <EditorTool>[
      for (final String id in ids) ...tools.where((EditorTool t) => t.id == id),
    ];
    return <EditorToolGroup>[
      EditorToolGroup(
        context.tr('draw'),
        pick(const <String>[
          'Brush', 'Erase', 'Paint', 'Smudge', //
          'Blur', 'Shapes', 'Text', 'Eyedropper',
        ]),
      ),
      EditorToolGroup(
        context.tr('toolsSelectAnimate'),
        pick(const <String>['Select', 'Lasso', 'AutoBetween', 'Import']),
      ),
    ];
  }
}

class _ToolTile extends StatelessWidget {
  const _ToolTile({required this.tool});

  final EditorTool tool;

  @override
  Widget build(BuildContext context) {
    final Color color = tool.isSelected
        ? ColorConstants.accent
        : const Color(0xFF334155);
    return Semantics(
      button: true,
      selected: tool.isSelected,
      child: Material(
        color: tool.isSelected
            ? ColorConstants.accent.withValues(alpha: 0.10)
            : const Color(0xFFF8FAFC),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(
            color: tool.isSelected
                ? ColorConstants.accent
                : const Color(0xFFE2E8F0),
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          key: ValueKey<String>('tool_${tool.id}'),
          onTap: () => Navigator.of(context).pop(tool),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                EditorToolIcon(
                  svgAsset: tool.svgAsset,
                  icon: tool.icon,
                  color: color,
                ),
                const SizedBox(height: 6),
                Flexible(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      tool.label,
                      maxLines: 1,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: color,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class EditorToolIcon extends StatelessWidget {
  const EditorToolIcon({
    super.key,
    this.svgAsset,
    this.icon,
    required this.color,
    this.size = 22,
  });

  final String? svgAsset;
  final IconData? icon;
  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) => svgAsset != null
      ? SvgPicture.asset(
          svgAsset!,
          width: size,
          height: size,
          colorFilter: ColorFilter.mode(color, BlendMode.srcIn),
        )
      : Icon(icon, size: size, color: color);
}
