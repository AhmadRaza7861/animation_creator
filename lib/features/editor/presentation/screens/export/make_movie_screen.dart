import 'package:flutter/material.dart';
import '../../../../../package_code/src/drawing_controller.dart';
import '../../../../../core/constants/app_colors.dart';
import '../../../../../core/localization/app_localizations.dart';
import '../../../../../core/services/analytics_service.dart';
import '../../../../../core/widgets/app_back_button.dart';
import '../../controllers/editor_controller.dart';
import '../../../services/movie_export_service.dart';
import 'export_progress_screen.dart';
import '../../../../audio/domain/models/audio_project_state.dart';

class OutputSizePreset {
  final String label;
  final String resolution;
  final Size size;
  final String badge;

  const OutputSizePreset({
    required this.label,
    required this.resolution,
    required this.size,
    required this.badge,
  });
}

class MakeMovieScreen extends StatefulWidget {
  final List<DrawingController> canvases;
  final CanvasBackground globalBackground;
  final String initialMovieName;
  final String initialFormat; // 'Mp4', 'GIF' or 'PNG'
  final int fps;
  final double? projectAspectRatio;
  final AudioProjectState? audioState;

  const MakeMovieScreen({
    super.key,
    required this.canvases,
    required this.globalBackground,
    required this.initialMovieName,
    required this.initialFormat,
    required this.fps,
    this.projectAspectRatio,
    this.audioState,
  });

  @override
  State<MakeMovieScreen> createState() => _MakeMovieScreenState();
}

class _MakeMovieScreenState extends State<MakeMovieScreen> {
  late TextEditingController _nameController;
  late String _format; // 'MP4', 'GIF' or 'PNG'
  late OutputSizePreset _selectedPreset;
  bool _transparentBackground = false;
  bool _includeWatermark = true;
  bool _timeLapse = false;

  static const List<OutputSizePreset> _presets = [
    OutputSizePreset(
      label: 'Full HD 1080p',
      resolution: '1920 x 1080',
      size: Size(1920, 1080),
      badge: '16:9',
    ),
    OutputSizePreset(
      label: 'HD 720p',
      resolution: '1280 x 720',
      size: Size(1280, 720),
      badge: '16:9',
    ),
    OutputSizePreset(
      label: 'Shorts / TikTok',
      resolution: '1080 x 1920',
      size: Size(1080, 1920),
      badge: '9:16',
    ),
    OutputSizePreset(
      label: 'Square Post',
      resolution: '1080 x 1080',
      size: Size(1080, 1080),
      badge: '1:1',
    ),
    OutputSizePreset(
      label: 'Tablet / Presentation',
      resolution: '1440 x 1080',
      size: Size(1440, 1080),
      badge: '4:3',
    ),
    OutputSizePreset(
      label: 'Tablet Portrait',
      resolution: '1080 x 1440',
      size: Size(1080, 1440),
      badge: '3:4',
    ),
    OutputSizePreset(
      label: 'Portrait Post',
      resolution: '1080 x 1350',
      size: Size(1080, 1350),
      badge: '4:5',
    ),
  ];

  @override
  void initState() {
    super.initState();
    AnalyticsService.instance.logScreenView(screenName: 'MakeMovieScreen');
    _nameController = TextEditingController(
      text: widget.initialMovieName.trim().isEmpty ? 'My Animation' : widget.initialMovieName,
    );

    final String initialUpper = widget.initialFormat.toUpperCase();
    _format = (initialUpper == 'GIF' || initialUpper == 'PNG') ? initialUpper : 'MP4';

    _selectedPreset = _matchPresetForAspectRatio(widget.projectAspectRatio);
  }

  @override
  void didUpdateWidget(covariant MakeMovieScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.projectAspectRatio != widget.projectAspectRatio) {
      setState(() {
        _selectedPreset = _matchPresetForAspectRatio(widget.projectAspectRatio);
      });
    }
  }

  OutputSizePreset _matchPresetForAspectRatio(double? ar) {
    if (ar == null || ar <= 0) {
      if (widget.canvases.isNotEmpty) {
        final size = widget.canvases.first.drawConfig.value.size;
        if (size != null && size.width > 0 && size.height > 0) {
          ar = size.width / size.height;
        }
      }
    }
    if (ar == null || ar <= 0) return _presets.first;

    if ((ar - (16.0 / 9.0)).abs() < 0.05) {
      return _presets.first; // Full HD 1080p (16:9)
    }
    if ((ar - (9.0 / 16.0)).abs() < 0.05) {
      return _presets.firstWhere((p) => p.badge == '9:16');
    }
    if ((ar - 1.0).abs() < 0.05) {
      return _presets.firstWhere((p) => p.badge == '1:1');
    }
    if ((ar - (4.0 / 3.0)).abs() < 0.05) {
      return _presets.firstWhere((p) => p.badge == '4:3');
    }
    if ((ar - (3.0 / 4.0)).abs() < 0.05) {
      return _presets.firstWhere((p) => p.badge == '3:4');
    }
    if ((ar - (4.0 / 5.0)).abs() < 0.05) {
      return _presets.firstWhere((p) => p.badge == '4:5');
    }

    OutputSizePreset best = _presets.first;
    double minDiff = double.infinity;
    for (final preset in _presets) {
      final double presetRatio = preset.size.width / preset.size.height;
      final double diff = (presetRatio - ar).abs();
      if (diff < minDiff) {
        minDiff = diff;
        best = preset;
      }
    }
    return best;
  }

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  void _showOutputSizePicker() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        return Material(
          color: Colors.white,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
          clipBehavior: Clip.antiAlias,
          child: SafeArea(
            top: false,
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxHeight: MediaQuery.of(ctx).size.height * 0.85,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Top Drag Handle
                  Center(
                    child: Container(
                      width: 38,
                      height: 4,
                      margin: const EdgeInsets.only(top: 12, bottom: 4),
                      decoration: BoxDecoration(
                        color: const Color(0xFFE2E8F0),
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                  ),

                  // Header Row
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20.0, vertical: 8.0),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          ctx.tr('selectOutputSize'),
                          style: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                            color: ColorConstants.darkText,
                          ),
                        ),
                        IconButton(
                          icon: const Icon(
                            Icons.close_rounded,
                            color: ColorConstants.mediumText,
                            size: 22,
                          ),
                          onPressed: () => Navigator.pop(ctx),
                        ),
                      ],
                    ),
                  ),

                  const Divider(height: 1, color: ColorConstants.border_color),

                  // Scrollable Presets List
                  Flexible(
                    child: SingleChildScrollView(
                      physics: const BouncingScrollPhysics(),
                      padding: const EdgeInsets.symmetric(vertical: 8.0),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: _presets.map((preset) {
                          final isSelected = preset == _selectedPreset;
                          return ListTile(
                            contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 4),
                            leading: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                              decoration: BoxDecoration(
                                color: isSelected ? ColorConstants.primaryLight : ColorConstants.cardBg,
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(
                                preset.badge,
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.bold,
                                  color: isSelected ? ColorConstants.primaryDark : ColorConstants.mediumText,
                                ),
                              ),
                            ),
                            title: Text(
                              preset.label,
                              style: TextStyle(
                                fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
                                color: isSelected ? ColorConstants.primary : ColorConstants.darkText,
                              ),
                            ),
                            subtitle: Text(
                              preset.resolution,
                              style: const TextStyle(fontSize: 12, color: ColorConstants.mediumText),
                            ),
                            trailing: isSelected
                                ? const Icon(Icons.check_circle_rounded, color: ColorConstants.primary)
                                : null,
                            onTap: () {
                              setState(() {
                                _selectedPreset = preset;
                              });
                              Navigator.pop(ctx);
                            },
                          );
                        }).toList(),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  void _onMakeMoviePressed() {
    final String movieName = _nameController.text.trim().isEmpty
        ? 'Clipax_Animation'
        : _nameController.text.trim();

    final options = ExportOptions(
      movieName: movieName,
      format: _format,
      outputSize: _selectedPreset.size,
      fps: widget.fps,
      transparentBackground: _transparentBackground,
      includeWatermark: _includeWatermark,
      timeLapse: _timeLapse && _format == 'MP4',
    );

    AnalyticsService.instance.logExportStarted(
      format: _format,
      fps: widget.fps,
      resolution: '${_selectedPreset.size.width.toInt()}x${_selectedPreset.size.height.toInt()}',
      totalFrames: widget.canvases.length,
    );

    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ExportProgressScreen(
          canvases: widget.canvases,
          globalBackground: widget.globalBackground,
          options: options,
          audioState: widget.audioState,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final int totalFrames = widget.canvases.length;
    final int fps = widget.fps > 0 ? widget.fps : 12;
    final double durationSeconds = totalFrames / fps;
    final String formattedDuration = durationSeconds >= 10
        ? '${durationSeconds.toStringAsFixed(0)}s'
        : '${durationSeconds.toStringAsFixed(1)}s';

    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        elevation: 0,
        backgroundColor: Colors.white,
        leading: const AppBackButton(),
        title: Text(
          context.tr('makeMovie'),
          style: const TextStyle(
            color: ColorConstants.darkText,
            fontSize: 18,
            fontWeight: FontWeight.bold,
          ),
        ),
        centerTitle: false,
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(horizontal: 20.0, vertical: 12.0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Movie Name Label
                    Text(
                      context.tr('animationName'),
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                        letterSpacing: 1.0,
                        color: ColorConstants.mediumText,
                      ),
                    ),
                    const SizedBox(height: 8),

                    // Movie Name Input
                    Container(
                      decoration: BoxDecoration(
                        color: ColorConstants.cardBg,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: ColorConstants.border_color),
                      ),
                      padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 4.0),
                      child: TextField(
                        controller: _nameController,
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                          color: ColorConstants.darkText,
                        ),
                        decoration: InputDecoration(
                          border: InputBorder.none,
                          hintText: context.tr('enterAnimationName'),
                          hintStyle: const TextStyle(color: ColorConstants.subTextColor, fontWeight: FontWeight.normal),
                          suffixIcon: _nameController.text.isNotEmpty
                              ? IconButton(
                                  icon: const Icon(Icons.close_rounded, size: 18, color: ColorConstants.mediumText),
                                  onPressed: () {
                                    setState(() {
                                      _nameController.clear();
                                    });
                                  },
                                )
                              : null,
                        ),
                        onChanged: (text) => setState(() {}),
                      ),
                    ),

                    const SizedBox(height: 20),

                    // FORMAT SEGMENT TOGGLE
                    Text(
                      context.tr('exportFormat'),
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                        letterSpacing: 1.0,
                        color: ColorConstants.mediumText,
                      ),
                    ),
                    const SizedBox(height: 8),

                    Container(
                      padding: const EdgeInsets.all(4),
                      decoration: BoxDecoration(
                        color: ColorConstants.cardBg,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: ColorConstants.border_color),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: _buildFormatTab(
                              label: context.tr('mp4Video'),
                              subLabel: context.tr('highQuality'),
                              formatValue: 'MP4',
                              icon: Icons.movie_outlined,
                            ),
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: _buildFormatTab(
                              label: context.tr('gifAnimation'),
                              subLabel: context.tr('looping'),
                              formatValue: 'GIF',
                              icon: Icons.gif_box_outlined,
                            ),
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: _buildFormatTab(
                              label: context.tr('pngFrames'),
                              subLabel: context.tr('pngFramesSub'),
                              formatValue: 'PNG',
                              icon: Icons.photo_library_outlined,
                            ),
                          ),
                        ],
                      ),
                    ),

                    const SizedBox(height: 20),

                    // DETAILS Section Header
                    Text(
                      context.tr('settingsAndOptions'),
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                        letterSpacing: 1.0,
                        color: ColorConstants.mediumText,
                      ),
                    ),
                    const SizedBox(height: 8),

                    Container(
                      decoration: BoxDecoration(
                        color: ColorConstants.cardBg,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: ColorConstants.border_color),
                      ),
                      child: Column(
                        children: [
                          // Output Size Row
                          _buildSettingTile(
                            icon: Icons.aspect_ratio_rounded,
                            title: context.tr('outputSize'),
                            subtitle: '${_selectedPreset.label} (${_selectedPreset.resolution})',
                            onTap: _showOutputSizePicker,
                            trailing: const Icon(Icons.chevron_right_rounded, color: ColorConstants.mediumText),
                          ),

                          const Divider(height: 1, color: ColorConstants.border_color),

                          // Transparent Background Row
                          _buildSettingTile(
                            icon: Icons.opacity_rounded,
                            title: context.tr('transparentBackground'),
                            subtitle: _transparentBackground ? context.tr('enabledPngLayers') : context.tr('off'),
                            trailing: Switch(
                              value: _transparentBackground,
                              activeColor: ColorConstants.primary,
                              activeTrackColor: ColorConstants.primaryLight,
                              onChanged: (val) {
                                setState(() {
                                  _transparentBackground = val;
                                });
                              },
                            ),
                          ),

                          const Divider(height: 1, color: ColorConstants.border_color),

                          // Clipax Watermark Row
                          _buildSettingTile(
                            icon: Icons.verified_rounded,
                            title: context.tr('clipaxWatermark'),
                            subtitle: _includeWatermark ? context.tr('includedOnBottomLeft') : context.tr('noWatermark'),
                            trailing: Switch(
                              value: _includeWatermark,
                              activeColor: ColorConstants.primary,
                              activeTrackColor: ColorConstants.primaryLight,
                              onChanged: (val) {
                                setState(() {
                                  _includeWatermark = val;
                                });
                              },
                            ),
                          ),

                          if (_format == 'MP4') ...[
                            const Divider(height: 1, color: ColorConstants.border_color),
                            _buildSettingTile(
                              key: const ValueKey('time_lapse_switch'),
                              icon: Icons.timelapse_rounded,
                              title: context.tr('timeLapse'),
                              subtitle: context.tr('timeLapseSub'),
                              trailing: Switch(
                                value: _timeLapse,
                                activeColor: ColorConstants.primary,
                                activeTrackColor: ColorConstants.primaryLight,
                                onChanged: (val) => setState(() => _timeLapse = val),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                  ],
                ),
              ),
            ),

            // Pinned Bottom Action Section (Always in front & visible without scrolling)
            Padding(
              padding: const EdgeInsets.fromLTRB(20.0, 6.0, 20.0, 16.0),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // MAKE MOVIE Primary Button
                  Container(
                    width: double.infinity,
                    height: 52,
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        colors: [
                          ColorConstants.primary,
                          ColorConstants.primaryDark,
                        ],
                      ),
                      borderRadius: BorderRadius.circular(26),
                      boxShadow: [
                        BoxShadow(
                          color: ColorConstants.primary.withValues(alpha: 0.35),
                          blurRadius: 12,
                          offset: const Offset(0, 4),
                        ),
                      ],
                    ),
                    child: Material(
                      color: Colors.transparent,
                      child: InkWell(
                        borderRadius: BorderRadius.circular(26),
                        onTap: _onMakeMoviePressed,
                        child: Center(
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              const Icon(Icons.movie_creation_outlined, color: Colors.white, size: 22),
                              const SizedBox(width: 8),
                              Text(
                                context.tr('makeMovieBtn'),
                                style: const TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.bold,
                                  letterSpacing: 1.0,
                                  color: Colors.white,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),

                  const SizedBox(height: 12),

                  // Bottom Information Pill (FPS / TOTAL DURATION / TOTAL FRAMES)
                  Container(
                    padding: const EdgeInsets.symmetric(vertical: 12.0, horizontal: 16.0),
                    decoration: BoxDecoration(
                      color: const Color(0xFF2A2533),
                      borderRadius: BorderRadius.circular(16),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.12),
                          blurRadius: 10,
                          offset: const Offset(0, 4),
                        ),
                      ],
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceAround,
                      children: [
                        _buildInfoColumn(value: '$fps', label: 'FPS'),
                        Container(height: 26, width: 1, color: Colors.white12),
                        _buildInfoColumn(value: formattedDuration, label: context.tr('duration')),
                        Container(height: 26, width: 1, color: Colors.white12),
                        _buildInfoColumn(value: '$totalFrames', label: context.tr('totalFrames')),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildFormatTab({
    required String label,
    required String subLabel,
    required String formatValue,
    required IconData icon,
  }) {
    final bool isSelected = _format == formatValue;
    return GestureDetector(
      onTap: () {
        setState(() {
          _format = formatValue;
        });
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        decoration: BoxDecoration(
          color: isSelected ? Colors.white : Colors.transparent,
          borderRadius: BorderRadius.circular(10),
          boxShadow: isSelected
              ? [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.06),
                    blurRadius: 6,
                    offset: const Offset(0, 2),
                  ),
                ]
              : [],
        ),
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 4),
        child: Column(
          children: [
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Row(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  icon,
                  size: 18,
                  color: isSelected ? ColorConstants.primary : ColorConstants.mediumText,
                ),
                const SizedBox(width: 6),
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
                    color: isSelected ? ColorConstants.primary : ColorConstants.darkText,
                  ),
                ),
              ],
            ),
            ),
            const SizedBox(height: 2),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                subLabel,
                maxLines: 1,
                style: TextStyle(
                  fontSize: 11,
                  color: isSelected ? ColorConstants.primary.withValues(alpha: 0.8) : ColorConstants.subTextColor,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSettingTile({
    Key? key,
    required IconData icon,
    required String title,
    String? subtitle,
    Widget? trailing,
    VoidCallback? onTap,
  }) {
    return InkWell(
      key: key,
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 14.0),
        child: Row(
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: ColorConstants.primaryLight.withValues(alpha: 0.6),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(icon, size: 20, color: ColorConstants.primaryDark),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.bold,
                      color: ColorConstants.darkText,
                    ),
                  ),
                  if (subtitle != null) ...[
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: const TextStyle(
                        fontSize: 12,
                        color: ColorConstants.mediumText,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            if (trailing != null) trailing,
          ],
        ),
      ),
    );
  }

  Widget _buildInfoColumn({required String value, required String label}) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          value,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 16,
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          label,
          style: const TextStyle(
            color: Colors.white60,
            fontSize: 10,
            fontWeight: FontWeight.w600,
            letterSpacing: 0.5,
          ),
        ),
      ],
    );
  }
}
