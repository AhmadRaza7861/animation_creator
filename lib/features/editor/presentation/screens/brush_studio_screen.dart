import 'dart:math';

import 'package:flutter/material.dart';
import '../../../../core/constants/app_colors.dart';
import '../../../../core/localization/app_localizations.dart';
import '../../../../core/widgets/app_back_button.dart';
import '../../../../services/addHelper/ad_maniget.dart';
import '../../../../package_code/paint_contents.dart';
import '../../../../package_code/src/drawing_bar/brush_presets.dart';
import '../../../../package_code/src/drawing_bar/brush_preview_renderer.dart';
import '../../../../package_code/src/paint_contents/brush_cache.dart';
import 'brush_tip_studio_screen.dart';
import '../../../premium/data/brush_access.dart';
import '../../../premium/data/pro_feature_gate.dart';
import '../../../premium/data/timed_unlock_service.dart';
import '../../../premium/presentation/widgets/pro_unlock_sheet.dart';
import '../../../premium/presentation/widgets/pro_paywall.dart';
import '../../../../package_code/src/drawing_controller.dart';
import '../../../../package_code/src/helper/ex_value_builder.dart';
import '../controllers/editor_controller.dart';

/// A comprehensive, dedicated Brush Studio screen allowing users to explore,
/// test in real-time, adjust stroke properties, and select brush presets.
class BrushStudioScreen extends StatefulWidget {
  const BrushStudioScreen({
    super.key,
    required this.drawingController,
    required this.editorController,
    this.presets,
  });

  final DrawingController drawingController;
  final EditorController editorController;
  final List<BrushPreset>? presets;

  static Future<void> open(
    BuildContext context, {
    required DrawingController drawingController,
    required EditorController editorController,
    List<BrushPreset>? presets,
  }) {
    return Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => BrushStudioScreen(
          drawingController: drawingController,
          editorController: editorController,
          presets: presets,
        ),
      ),
    );
  }

  @override
  State<BrushStudioScreen> createState() => _BrushStudioScreenState();
}

class _BrushStudioScreenState extends State<BrushStudioScreen> {
  static double _lastGridScrollOffset = 0.0;
  static double _lastCategoryScrollOffset = 0.0;
  static String _lastCategory = 'Artistic & Inks';
  static bool _lastIsListView = true;

  late final ScrollController _gridScrollController;
  late final ScrollController _categoryScrollController;

  late List<BrushPreset> _allPresets;
  BrushPreset? _selectedPreset;
  String _selectedCategory = 'Artistic & Inks';
  // String _searchQuery = '';
  // final TextEditingController _searchController = TextEditingController();
  late bool _isListView;

  final GlobalKey<_InteractiveScratchpadState> _scratchpadKey =
      GlobalKey<_InteractiveScratchpadState>();

  late double _strokeWidth;

  final List<String> _categories = const [
    // 'All', // Commented out as requested
    'Artistic & Inks',
    'Pencils & Sketch',
    'Brushes & Spray',
    'Magic & Glow',
    'Nature & Elements',
    'Stamps & Shapes',
    'Textures & FX',
    'Patterns & 3D',
  ];

  @override
  void initState() {
    super.initState();
    _isListView = _lastIsListView;
    _allPresets = widget.presets ?? kDefaultBrushPresets;
    _strokeWidth = widget.drawingController.drawConfig.value.strokeWidth;
    final String? presetId = widget.drawingController.activeBrushPresetId;
    if (presetId != null) {
      _selectedPreset = _allPresets.cast<BrushPreset?>().firstWhere(
        (p) => p?.id == presetId,
        orElse: () => null,
      );
    }
    if (_categories.contains(_lastCategory)) {
      _selectedCategory = _lastCategory;
    } else if (_selectedPreset != null) {
      _selectedCategory =
          _findCategoryForPreset(_selectedPreset!) ?? _categories.first;
    } else {
      _selectedCategory = _categories.first;
    }

    _gridScrollController = ScrollController(
      initialScrollOffset: _lastGridScrollOffset,
    );
    _categoryScrollController = ScrollController(
      initialScrollOffset: _lastCategoryScrollOffset,
    );

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _scrollToSelectedPresetOrSavedPosition();
    });
  }

  void _scrollToSelectedPresetOrSavedPosition() {
    if (!_gridScrollController.hasClients) return;

    if (_lastGridScrollOffset > 0) {
      final double maxScroll = _gridScrollController.position.maxScrollExtent;
      _gridScrollController.jumpTo(_lastGridScrollOffset.clamp(0.0, maxScroll));
      return;
    }

    if (_selectedPreset != null) {
      final presets = _filteredPresets;
      final int index = presets.indexWhere((p) => p.id == _selectedPreset!.id);
      if (index >= 0) {
        double targetOffset = 0.0;
        if (_isListView) {
          const double itemHeight = 136.0 + 12.0;
          targetOffset = (index * itemHeight - 40.0).clamp(
            0.0,
            _gridScrollController.position.maxScrollExtent,
          );
        } else {
          final double screenWidth = MediaQuery.of(context).size.width;
          final double availableWidth = screenWidth - 32.0;
          final int crossAxisCount = (availableWidth / 180.0).ceil().clamp(1, 4);
          final int rowIndex = index ~/ crossAxisCount;
          const double rowHeight = 132.0 + 12.0;
          targetOffset = (rowIndex * rowHeight - 40.0).clamp(
            0.0,
            _gridScrollController.position.maxScrollExtent,
          );
        }
        _gridScrollController.jumpTo(targetOffset);
        _lastGridScrollOffset = targetOffset;
      }
    }
  }

  @override
  void dispose() {
    if (_gridScrollController.hasClients) {
      _lastGridScrollOffset = _gridScrollController.offset;
    }
    if (_categoryScrollController.hasClients) {
      _lastCategoryScrollOffset = _categoryScrollController.offset;
    }
    _lastCategory = _selectedCategory;
    _gridScrollController.dispose();
    _categoryScrollController.dispose();
    BrushPreviewRenderer.clearCache();
    // _searchController.dispose();
    super.dispose();
  }

  String? _findCategoryForPreset(BrushPreset preset) {
    return preset.effectiveCategory;
  }

  List<BrushPreset> get _filteredPresets {
    return _allPresets.where((preset) {
      if (_selectedCategory != 'All' &&
          preset.effectiveCategory != _selectedCategory) {
        return false;
      }
      /*
      // Search query filter (commented out)
      if (_searchQuery.isNotEmpty) {
        final query = _searchQuery.toLowerCase();
        final matchesName = preset.name.toLowerCase().contains(query);
        final matchesDesc = preset.description.toLowerCase().contains(query);
        if (!matchesName && !matchesDesc) {
          return false;
        }
      }
      */
      return true;
    }).toList();
  }

  void _selectPreset(BrushPreset preset) {
    setState(() {
      _selectedPreset = preset;
    });
    _scratchpadKey.currentState?.clear();
    if (_gridScrollController.hasClients) {
      _lastGridScrollOffset = _gridScrollController.offset;
    }
  }

  bool _isApplying = false;

  Future<void> _applyAndClose() async {
    if (_isApplying) return;
    _isApplying = true;
    try {
      // iOS free users (not Russian), FlipaClip-style tiers: everyday
      // brushes apply freely; "AD" brushes need Pro or one rewarded ad
      // (unlocks all of them for 24 h); the rest need Pro.
      final String? presetId = _selectedPreset?.id;
      final BrushLock lock = ProFeatureGate.brushLock(presetId);
      if (lock != BrushLock.none) {
        final bool unlocked = lock == BrushLock.pro
            ? await ProPaywall.request(
                context,
                feature: 'brush_studio',
                isLocked: () =>
                    ProFeatureGate.brushLock(presetId) != BrushLock.none,
              )
            : await ProUnlockSheet.show(
                context,
                ProUnlockSheet(
                  feature: 'brush_ad',
                  analyticsParams: {'brush_id': presetId ?? '', 'flow': 'ad_sheet'},
                  title: context.tr('brushAdLockedTitle'),
                  subject: _selectedPreset?.localizedName(context),
                  subtitle: context.tr('brushAdLockedSubtitle'),
                  adLabel: context.tr('brushWatchAdUnlock'),
                  adNotFinishedMessage: context.tr('brushAdNotFinished'),
                  onAdReward: () =>
                      TimedUnlockService.instance.grant(TimedUnlock.adBrushes),
                ),
              );
        if (!unlocked || !mounted) {
          if (mounted) setState(() {}); // refresh the lock icons
          return;
        }
      }
      if (_gridScrollController.hasClients) {
        _lastGridScrollOffset = _gridScrollController.offset;
      }
      if (_categoryScrollController.hasClients) {
        _lastCategoryScrollOffset = _categoryScrollController.offset;
      }
      _lastCategory = _selectedCategory;
      if (_selectedPreset != null) {
        widget.editorController.activeCategory = 'Brush';
        widget.drawingController.activeBrushPresetId = _selectedPreset!.id;
        widget.drawingController.setPaintContent(_selectedPreset!.create());
        widget.editorController.globalStrokeWidth = _strokeWidth;
        widget.drawingController.setStyle(strokeWidth: _strokeWidth);
      }
      await AdManager.showApplyBrushInterstitialIfEnabled();
      if (mounted) {
        Navigator.of(context).pop();
      }
    } finally {
      _isApplying = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final Color accent = ColorConstants.accent;

    return ExValueBuilder<DrawConfig>(
      valueListenable: widget.drawingController.drawConfig,
      shouldRebuild: (p, n) =>
          p.color != n.color || p.strokeWidth != n.strokeWidth,
      builder: (context, config, _) {
        return Scaffold(
          backgroundColor: const Color(0xFFF8F9FB),
          appBar: _buildAppBar(context, accent),
          body: Column(
            children: [
              // Interactive Test Scratchpad & Live Stroke Preview Banner
              _buildScratchpadBanner(config, accent),

              // Search Bar & Category Chips
              _buildFilterSection(accent),

              // Presets Grid
              Expanded(
                child: RepaintBoundary(
                  child: _buildPresetsGrid(config, accent),
                ),
              ),

              // Bottom Action & Apply Bar
              _buildBottomBar(config, accent),
            ],
          ),
        );
      },
    );
  }

  String _getCategoryLabel(BuildContext context, String cat) {
    switch (cat) {
      case 'Artistic & Inks':
        return context.tr('categoryArtisticInks');
      case 'Pencils & Sketch':
        return context.tr('categoryPencilsSketch');
      case 'Brushes & Spray':
        return context.tr('categoryBrushesSpray');
      case 'Magic & Glow':
        return context.tr('categoryMagicGlow');
      case 'Nature & Elements':
        return context.tr('categoryNatureElements');
      case 'Stamps & Shapes':
        return context.tr('categoryStampsShapes');
      case 'Textures & FX':
        return context.tr('categoryTexturesFx');
      case 'Patterns & 3D':
        return context.tr('categoryPatterns3d');
      default:
        return cat;
    }
  }

  PreferredSizeWidget _buildAppBar(BuildContext context, Color accent) {
    return AppBar(
      backgroundColor: Colors.white,
      elevation: 0,
      scrolledUnderElevation: 0.5,
      leading: const AppBackButton(),
      title: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            context.tr('brushStudio'),
            style: const TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w700,
              color: Color(0xFF1E2024),
            ),
          ),
          Text(
            context.tr('brushStudioSubtitle'),
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w400,
              color: Color(0xFF888E9B),
            ),
          ),
        ],
      ),
      actions: [
        IconButton(
          tooltip: _isListView ? context.tr('compactGridView') : context.tr('showcaseListView'),
          icon: Icon(
            _isListView ? Icons.grid_view_rounded : Icons.view_agenda_rounded,
            size: 20,
            color: const Color(0xFF2D3139),
          ),
          onPressed: () {
            setState(() {
              _isListView = !_isListView;
              _lastIsListView = _isListView;
            });
          },
        ),
        Padding(
          padding: const EdgeInsetsDirectional.only(end: 12),
          child: TextButton.icon(
            style: TextButton.styleFrom(
              foregroundColor: accent,
              backgroundColor: accent.withValues(alpha: 0.08),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              visualDensity: VisualDensity.compact,
            ),
            icon: const Icon(Icons.tune_rounded, size: 18),
            label: Text(
              context.tr('customizeTip'),
              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
            ),
            onPressed: () async {
              final applied = await BrushTipStudioScreen.open(
                context,
                drawingController: widget.drawingController,
                editorController: widget.editorController,
              );
              if (applied == true && context.mounted) {
                Navigator.of(context).pop();
              }
            },
          ),
        ),
      ],
    );
  }

  Widget _buildScratchpadBanner(DrawConfig config, Color accent) {
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 12, 16, 8),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.grey.shade200, width: 1.2),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.03),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(6),
                    decoration: BoxDecoration(
                      color: accent.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Icon(
                      _selectedPreset?.icon ?? Icons.brush_rounded,
                      size: 16,
                      color: accent,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    _selectedPreset != null
                        ? context.tr('presetPreview', {'name': _selectedPreset!.localizedName(context)})
                        : context.tr('interactiveTestScratchpad'),
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: Color(0xFF22252A),
                    ),
                  ),
                ],
              ),
              GestureDetector(
                onTap: () {
                  _scratchpadKey.currentState?.clear();
                },
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF3F4F6),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.refresh_rounded,
                        size: 14,
                        color: Color(0xFF6B7280),
                      ),
                      const SizedBox(width: 4),
                      Text(
                        context.tr('clearPad'),
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w500,
                          color: Color(0xFF6B7280),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),

          // High performance isolated Interactive Drawing Pad
          RepaintBoundary(
            child: _InteractiveScratchpad(
              key: _scratchpadKey,
              preset: _selectedPreset ?? _allPresets.first,
              color: config.color,
              strokeWidth: _strokeWidth,
              doodleHint: context.tr('doodleBrushTestHint'),
            ),
          ),

          const SizedBox(height: 10),

          // Stroke Thickness Quick Slider
          Row(
            children: [
              const Icon(
                Icons.line_weight_rounded,
                size: 16,
                color: Color(0xFF888E9B),
              ),
              const SizedBox(width: 8),
              Text(
                context.tr('sizePxLabel', {'size': '${_strokeWidth.toInt()}'}),
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: Color(0xFF4B5563),
                ),
              ),
              Expanded(
                child: SliderTheme(
                  data: SliderTheme.of(context).copyWith(
                    activeTrackColor: accent,
                    inactiveTrackColor: const Color(0xFFE5E7EB),
                    thumbColor: accent,
                    thumbShape: const RoundSliderThumbShape(
                      enabledThumbRadius: 6,
                    ),
                    trackHeight: 3,
                    overlayShape: const RoundSliderOverlayShape(
                      overlayRadius: 14,
                    ),
                  ),
                  child: Slider(
                    value: _strokeWidth.clamp(1.0, 50.0),
                    min: 1.0,
                    max: 50.0,
                    onChanged: (val) {
                      setState(() {
                        _strokeWidth = val;
                      });
                    },
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildFilterSection(Color accent) {
    return Column(
      children: [
        // Category Pills List
        Container(
          height: 44,
          margin: const EdgeInsets.symmetric(vertical: 6),
          child: ListView.separated(
            controller: _categoryScrollController,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            scrollDirection: Axis.horizontal,
            itemCount: _categories.length,
            separatorBuilder: (context, index) => const SizedBox(width: 8),
            itemBuilder: (context, index) {
              final cat = _categories[index];
              final isSelected = _selectedCategory == cat;

              return ChoiceChip(
                label: Text(_getCategoryLabel(context, cat)),
                selected: isSelected,
                onSelected: (_) {
                  BrushPreviewRenderer.clearCache();
                  setState(() {
                    _selectedCategory = cat;
                    _lastCategory = cat;
                  });
                  WidgetsBinding.instance.addPostFrameCallback((_) {
                    if (!mounted || !_gridScrollController.hasClients) return;
                    if (_selectedPreset != null && _filteredPresets.any((p) => p.id == _selectedPreset!.id)) {
                      _scrollToSelectedPresetOrSavedPosition();
                    } else {
                      _gridScrollController.jumpTo(0.0);
                      _lastGridScrollOffset = 0.0;
                    }
                  });
                },
                selectedColor: accent,
                backgroundColor: Colors.white,
                side: BorderSide(
                  color: isSelected ? accent : Colors.grey.shade200,
                  width: 1,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
                labelStyle: TextStyle(
                  fontSize: 12,
                  fontWeight: isSelected ? FontWeight.w600 : FontWeight.w500,
                  color: isSelected ? Colors.white : const Color(0xFF4B5563),
                ),
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 6,
                ),
                showCheckmark: false,
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _buildPresetsGrid(DrawConfig config, Color accent) {
    final presets = _filteredPresets;

    if (presets.isEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.brush_outlined, size: 48, color: Colors.grey.shade300),
            const SizedBox(height: 12),
            Text(
              context.tr('noBrushesFound'),
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w600,
                color: Colors.grey.shade600,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              context.tr('tryChangingFilter'),
              style: TextStyle(fontSize: 13, color: Colors.grey.shade400),
            ),
          ],
        ),
      );
    }

    if (_isListView) {
      return ListView.separated(
        controller: _gridScrollController,
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
        cacheExtent: 180.0,
        physics: const BouncingScrollPhysics(
          parent: AlwaysScrollableScrollPhysics(),
        ),
        addRepaintBoundaries: true,
        addAutomaticKeepAlives: false,
        itemCount: presets.length,
        separatorBuilder: (context, index) => const SizedBox(height: 12),
        itemBuilder: (context, index) {
          final preset = presets[index];
          final isSelected = preset.id == _selectedPreset?.id;

          return _StudioShowcaseCard(
            key: ValueKey(preset.id),
            preset: preset,
            color: config.color,
            isSelected: isSelected,
            accent: accent,
            onTap: () => _selectPreset(preset),
          );
        },
      );
    }

    return GridView.builder(
      controller: _gridScrollController,
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
      cacheExtent: 180.0,
      physics: const BouncingScrollPhysics(
        parent: AlwaysScrollableScrollPhysics(),
      ),
      addRepaintBoundaries: true,
      addAutomaticKeepAlives: false,
      gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
        maxCrossAxisExtent: 180,
        mainAxisExtent: 132,
        crossAxisSpacing: 12,
        mainAxisSpacing: 12,
      ),
      itemCount: presets.length,
      itemBuilder: (context, index) {
        final preset = presets[index];
        final isSelected = preset.id == _selectedPreset?.id;

        return _StudioBrushCard(
          key: ValueKey(preset.id),
          preset: preset,
          color: config.color,
          isSelected: isSelected,
          accent: accent,
          onTap: () => _selectPreset(preset),
        );
      },
    );
  }

  Widget _buildBottomBar(DrawConfig config, Color accent) {
    return Container(
      padding: EdgeInsets.fromLTRB(
        16,
        12,
        16,
        12 + MediaQuery.of(context).padding.bottom,
      ),
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border(top: BorderSide(color: Colors.grey.shade200, width: 1)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            blurRadius: 10,
            offset: const Offset(0, -3),
          ),
        ],
      ),
      child: Row(
        children: [
          // Current Selection Thumbnail
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: accent.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: accent.withValues(alpha: 0.2)),
            ),
            child: Icon(
              _selectedPreset?.icon ?? Icons.brush_rounded,
              size: 22,
              color: accent,
            ),
          ),
          const SizedBox(width: 12),

          // Selected Info
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  _selectedPreset?.localizedName(context) ?? context.tr('noBrushSelected'),
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFF1E2024),
                  ),
                ),
                Text(
                  _selectedPreset != null && _selectedPreset!.localizedDescription(context).isNotEmpty
                      ? _selectedPreset!.localizedDescription(context)
                      : context.tr('pickBrushToApply'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w400,
                    color: Color(0xFF888E9B),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),

          // Apply Button
          ElevatedButton.icon(
            onPressed: _applyAndClose,
            style: ElevatedButton.styleFrom(
              backgroundColor: accent,
              foregroundColor: Colors.white,
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
            ),
            icon: Icon(
              ProFeatureGate.brushLock(_selectedPreset?.id) == BrushLock.none
                  ? Icons.check_rounded
                  : Icons.lock_rounded,
              size: 18,
            ),
            label: Text(
              context.tr('applyBrush'),
              style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }
}

/// Full-width showcase card showcasing detailed, high-definition authentic stroke previews
class _StudioShowcaseCard extends StatelessWidget {
  const _StudioShowcaseCard({
    super.key,
    required this.preset,
    required this.color,
    required this.isSelected,
    required this.accent,
    required this.onTap,
  });

  final BrushPreset preset;
  final Color color;
  final bool isSelected;
  final Color accent;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(18),
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        curve: Curves.easeOut,
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
        decoration: BoxDecoration(
          color: isSelected ? accent.withValues(alpha: 0.04) : Colors.white,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: isSelected ? accent : const Color(0xFFE5E7EB),
            width: isSelected ? 2.0 : 1.0,
          ),
          boxShadow: isSelected
              ? [
                  BoxShadow(
                    color: accent.withValues(alpha: 0.16),
                    blurRadius: 10,
                    offset: const Offset(0, 3),
                  ),
                ]
              : const [
                  BoxShadow(
                    color: Color(0x06000000),
                    blurRadius: 6,
                    offset: Offset(0, 2),
                  ),
                ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Header Row: Icon badge + Name/Description + Selection Pill
            Row(
              children: [
                Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    color: isSelected
                        ? accent.withValues(alpha: 0.12)
                        : const Color(0xFFF3F4F6),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(
                    preset.icon,
                    size: 18,
                    color: isSelected ? accent : const Color(0xFF4B5563),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        preset.localizedName(context),
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight:
                              isSelected ? FontWeight.w700 : FontWeight.w600,
                          color: isSelected
                              ? accent
                              : const Color(0xFF1E2024),
                        ),
                      ),
                      if (preset.localizedDescription(context).isNotEmpty)
                        Text(
                          preset.localizedDescription(context),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w400,
                            color: Color(0xFF888E9B),
                          ),
                        ),
                    ],
                  ),
                ),
                BrushLockBadge(presetId: preset.id),
                const SizedBox(width: 8),
                // Selection Radio Pill
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: isSelected
                        ? accent
                        : const Color(0xFFF3F4F6),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        isSelected
                            ? Icons.check_circle_rounded
                            : Icons.radio_button_unchecked_rounded,
                        size: 14,
                        color: isSelected ? Colors.white : const Color(0xFF9CA3AF),
                      ),
                      const SizedBox(width: 4),
                      Text(
                        isSelected ? context.tr('active') : context.tr('select'),
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight:
                              isSelected ? FontWeight.w700 : FontWeight.w500,
                          color:
                              isSelected ? Colors.white : const Color(0xFF6B7280),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),

            const SizedBox(height: 10),

            // Spacious Stroke Preview Panel (60px high x full width)
            Container(
              height: 60,
              decoration: BoxDecoration(
                color: const Color(0xFFF9FAFC),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: isSelected
                      ? accent.withValues(alpha: 0.25)
                      : const Color(0xFFECEEF2),
                  width: 1,
                ),
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: CustomPaint(
                  painter: _StudioPreviewPainter(
                    preset: preset,
                    color: color,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Custom Card Component for individual brushes
class _StudioBrushCard extends StatelessWidget {
  const _StudioBrushCard({
    super.key,
    required this.preset,
    required this.color,
    required this.isSelected,
    required this.accent,
    required this.onTap,
  });

  final BrushPreset preset;
  final Color color;
  final bool isSelected;
  final Color accent;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: onTap,
      child: Container(
        decoration: BoxDecoration(
          color: isSelected ? accent.withValues(alpha: 0.05) : Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: isSelected ? accent : const Color(0xFFE5E7EB),
            width: isSelected ? 2 : 1,
          ),
          boxShadow: isSelected
              ? [
                  BoxShadow(
                    color: accent.withValues(alpha: 0.15),
                    blurRadius: 8,
                    offset: const Offset(0, 2),
                  ),
                ]
              : const [
                  BoxShadow(
                    color: Color(0x08000000),
                    blurRadius: 3,
                    offset: Offset(0, 1),
                  ),
                ],
        ),
        child: Stack(
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Live sample stroke canvas
                Expanded(
                  child: Container(
                    margin: const EdgeInsets.all(6),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF9FAFB),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(10),
                      child: CustomPaint(
                        painter: _StudioPreviewPainter(
                          preset: preset,
                          color: color,
                        ),
                      ),
                    ),
                  ),
                ),

                // Brush Name & Description
                Padding(
                  padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        preset.localizedName(context),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: isSelected
                              ? FontWeight.w700
                              : FontWeight.w600,
                          color: isSelected ? accent : const Color(0xFF1F2937),
                        ),
                      ),
                      if (preset.localizedDescription(context).isNotEmpty)
                        Text(
                          preset.localizedDescription(context),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w400,
                            color: Color(0xFF9CA3AF),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),

            Positioned(
              top: 8,
              left: 8,
              child: BrushLockBadge(presetId: preset.id, compact: true),
            ),

            // Selection Checkmark Badge
            if (isSelected)
              Positioned(
                top: 8,
                right: 8,
                child: Container(
                  width: 20,
                  height: 20,
                  decoration: BoxDecoration(
                    color: accent,
                    shape: BoxShape.circle,
                    boxShadow: [
                      BoxShadow(
                        color: accent.withValues(alpha: 0.3),
                        blurRadius: 4,
                        offset: const Offset(0, 1),
                      ),
                    ],
                  ),
                  child: const Icon(
                    Icons.check_rounded,
                    size: 14,
                    color: Colors.white,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Custom painter for the live stroke inside each brush card with authentic, crash-safe vector preview
class _StudioPreviewPainter extends CustomPainter {
  _StudioPreviewPainter({required this.preset, required this.color})
      : super(repaint: BrushPreviewRenderer.repaintNotifier);

  final BrushPreset preset;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    BrushPreviewRenderer.paintPreview(canvas, size, preset, color);
  }

  @override
  bool shouldRepaint(covariant _StudioPreviewPainter oldDelegate) =>
      oldDelegate.color != color || oldDelegate.preset.id != preset.id;
}

/// Custom painter for the interactive scratchpad banner
class _ScratchpadPainter extends CustomPainter {
  _ScratchpadPainter({
    super.repaint,
    required this.strokes,
    required this.getCurrentStroke,
    required this.backing,
    required this.preset,
    required this.color,
    required this.strokeWidth,
    this.doodleHint,
  });

  final List<PaintContent> strokes;
  final PaintContent? Function() getCurrentStroke;
  final AsyncScratchpadBacking backing;
  final BrushPreset? preset;
  final Color color;
  final double strokeWidth;
  final String? doodleHint;

  @override
  void paint(Canvas canvas, Size size) {
    final PaintContent? currentStroke = getCurrentStroke();
    // If no user strokes drawn yet, render default sine stroke guide
    if (strokes.isEmpty && currentStroke == null && preset != null) {
      final List<Offset> sample = _sampleStroke(size);
      if (sample.isNotEmpty) {
        final PaintContent demo = preset!.create()
          ..paint = (Paint()
            ..color = color
            ..strokeWidth = strokeWidth.clamp(3.0, 30.0)
            ..style = PaintingStyle.stroke
            ..strokeCap = StrokeCap.round
            ..strokeJoin = StrokeJoin.round
            ..isAntiAlias = true);

        demo.startDraw(sample.first);
        for (int i = 1; i < sample.length; i++) {
          demo.drawing(sample[i]);
        }
        demo.draw(canvas, size, false);
        demo.clearRenderCache();
      }

      // Draw helper text overlay
      final TextPainter tp = TextPainter(
        text: TextSpan(
          text: doodleHint ?? '✨ Doodle here to test brush feel & pressure',
          style: const TextStyle(
            fontSize: 11,
            color: Color(0xFF9CA3AF),
            fontWeight: FontWeight.w500,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, Offset((size.width - tp.width) / 2, size.height - 20));
      return;
    }

    // Draw cached GPU image of completed strokes in O(1)
    if (strokes.isNotEmpty) {
      backing.drawCommitted(canvas, size, strokes.length, (Canvas c, Size s, int i) {
        strokes[i].draw(c, s, false);
      });
    }

    // Draw current active stroke
    if (currentStroke != null) {
      currentStroke.draw(canvas, size, false);
    }
  }

  List<Offset> _sampleStroke(Size size) {
    final List<Offset> points = <Offset>[];
    final double padX = size.width * 0.15;
    final double usableW = size.width - padX * 2;
    final double midY = size.height * 0.42;
    final double amp = size.height * 0.22;
    const int segments = 56;

    for (int i = 0; i <= segments; i++) {
      final double t = i / segments;
      final double x = padX + usableW * t;
      final double y = midY - sin(t * pi * 2) * amp;
      points.add(Offset(x, y));
    }
    return points;
  }

  @override
  bool shouldRepaint(covariant _ScratchpadPainter oldDelegate) =>
      oldDelegate.preset?.id != preset?.id ||
      oldDelegate.color != color ||
      oldDelegate.strokeWidth != strokeWidth ||
      oldDelegate.doodleHint != doodleHint ||
      oldDelegate.strokes.length != strokes.length;
}

/// Standalone, isolated interactive scratchpad widget that avoids rebuilding the parent screen during doodling
class _InteractiveScratchpad extends StatefulWidget {
  const _InteractiveScratchpad({
    super.key,
    required this.preset,
    required this.color,
    required this.strokeWidth,
    required this.doodleHint,
  });

  final BrushPreset preset;
  final Color color;
  final double strokeWidth;
  final String doodleHint;

  @override
  State<_InteractiveScratchpad> createState() => _InteractiveScratchpadState();
}

class _InteractiveScratchpadState extends State<_InteractiveScratchpad> {
  final List<PaintContent> _strokes = <PaintContent>[];
  PaintContent? _activeStroke;
  final ValueNotifier<int> _paintTick = ValueNotifier<int>(0);
  late final AsyncScratchpadBacking _backing = AsyncScratchpadBacking(
    onImageBaked: () {
      if (mounted) _paintTick.value++;
    },
  );

  void clear() {
    _backing.invalidate();
    for (final s in _strokes) {
      s.clearRenderCache();
    }
    _activeStroke?.clearRenderCache();
    _strokes.clear();
    _activeStroke = null;
    _paintTick.value++;
  }

  @override
  void didUpdateWidget(covariant _InteractiveScratchpad oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.preset.id != widget.preset.id) {
      _backing.invalidate();
      for (final s in _strokes) {
        s.clearRenderCache();
      }
      _activeStroke?.clearRenderCache();
      _strokes.clear();
      _activeStroke = null;
      _paintTick.value++;
    }
  }

  @override
  void dispose() {
    _backing.dispose();
    for (final s in _strokes) {
      s.clearRenderCache();
    }
    _activeStroke?.clearRenderCache();
    _paintTick.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 90,
      width: double.infinity,
      decoration: BoxDecoration(
        color: const Color(0xFFF9FAFC),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(14),
        child: GestureDetector(
          onPanStart: (details) {
            final stroke = widget.preset.create()
              ..paint = (Paint()
                ..color = widget.color
                ..strokeWidth = widget.strokeWidth
                ..style = PaintingStyle.stroke
                ..strokeCap = StrokeCap.round
                ..strokeJoin = StrokeJoin.round
                ..isAntiAlias = true);

            stroke.startDraw(details.localPosition);
            _activeStroke = stroke;
            _paintTick.value++;
          },
          onPanUpdate: (details) {
            if (_activeStroke != null) {
              _activeStroke!.drawing(details.localPosition);
              _paintTick.value++;
            }
          },
          onPanEnd: (_) {
            if (_activeStroke != null) {
              _strokes.add(_activeStroke!);
              _activeStroke = null;
              _paintTick.value++;
            }
          },
          child: RepaintBoundary(
            child: CustomPaint(
              painter: _ScratchpadPainter(
                repaint: _paintTick,
                strokes: _strokes,
                getCurrentStroke: () => _activeStroke,
                backing: _backing,
                preset: widget.preset,
                color: widget.color,
                strokeWidth: widget.strokeWidth,
                doodleHint: widget.doodleHint,
              ),
              size: Size.infinite,
            ),
          ),
        ),
      ),
    );
  }
}

/// "AD" / Pro badge on a brush card (nothing for free or unlocked brushes).
class BrushLockBadge extends StatelessWidget {
  const BrushLockBadge({super.key, required this.presetId, this.compact = false});

  final String presetId;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final BrushLock lock = ProFeatureGate.brushLock(presetId);
    if (lock == BrushLock.none) return const SizedBox.shrink();
    final bool ad = lock == BrushLock.ad;
    return Container(
      key: ValueKey('brush_badge_${lock.name}_$presetId'),
      margin: compact ? EdgeInsets.zero : const EdgeInsets.only(left: 6),
      padding: EdgeInsets.symmetric(horizontal: ad ? 6 : 5, vertical: 3),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: ad
              ? const [Color(0xFFFF9318), Color(0xFFFF5E28)]
              : const [Color(0xFFB04DFF), Color(0xFFFF4D8D)],
        ),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            ad ? Icons.play_arrow_rounded : Icons.diamond_rounded,
            size: 11,
            color: Colors.white,
          ),
          const SizedBox(width: 2),
          Text(
            ad ? 'AD' : 'PRO',
            style: const TextStyle(
              fontSize: 9,
              fontWeight: FontWeight.w800,
              color: Colors.white,
              letterSpacing: 0.3,
            ),
          ),
        ],
      ),
    );
  }
}
