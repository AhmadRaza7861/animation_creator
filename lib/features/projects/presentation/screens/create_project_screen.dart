import 'dart:io';
import 'dart:ui' as ui;
import 'package:dummy/common_widgets/show_toast.dart';
import 'package:dummy/core/constants/app_strings.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:image_picker/image_picker.dart';
import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_assets.dart';
import '../../../../core/widgets/color_picker_screen.dart';
import '../../../../core/widgets/primary_button.dart';
import '../../../../core/widgets/app_back_button.dart';
import '../../../../core/widgets/app_dialogs.dart';
import '../../../../core/localization/app_localizations.dart';
import '../../../../core/services/analytics_service.dart';
import '../../../../services/addHelper/ad_maniget.dart';
import '../../../../services/addHelper/raster_idle.dart';
import '../../data/project_repository.dart';
import '../../../templates/domain/template_model.dart';
import '../widgets/preview_pattern_painter.dart';
import '../../../editor/presentation/screens/canvas_size_screen.dart';
import '../../../editor/presentation/screens/fps_screen.dart';
import '../../../editor/presentation/screens/background_presets_screen.dart';
import '../../../editor/presentation/screens/image_crop_screen.dart';

/// Popped by [CreateProjectScreen] when the aspect ratio was changed while
/// editing: the editor then moves (or, with [fit], scales) the drawings.
class CanvasResizeRequest {
  const CanvasResizeRequest(this.ratio, {this.fit = false});

  /// New width / height.
  final double ratio;

  /// Scale drawings so the whole picture fits; false keeps their size.
  final bool fit;
}

class CreateProjectScreen extends StatefulWidget {
  final ProjectRepository repository;
  final TemplateModel? template;
  final TemplateMode? templateMode;
  final String? projectId;

  /// Editing from inside the editor: the aspect ratio may change. The
  /// screen then pops with a [CanvasResizeRequest] and the editor moves the
  /// drawings; otherwise it pops with true.
  final bool allowCanvasResize;

  const CreateProjectScreen({
    super.key,
    required this.repository,
    this.template,
    this.templateMode,
    this.projectId,
    this.allowCanvasResize = false,
  });

  @override
  State<CreateProjectScreen> createState() => _CreateProjectScreenState();
}

class _CreateProjectScreenState extends State<CreateProjectScreen> {
  final TextEditingController _nameController = TextEditingController();
  final ImagePicker _imagePicker = ImagePicker();

  // Background state
  Color _backgroundColor = Colors.white;
  String? _backgroundImagePath;
  String? _backgroundPattern; // 'grid', 'dots', 'lines', null

  // Format state
  int _canvasWidth = 1000;
  int _canvasHeight = 1000;
  String _canvasSizeLabel = 'Square (1:1)';
  int _fps = 14;
  String _exportType = 'Mp4'; // 'Mp4' or 'GIF'
  bool _enableStickers = false;
  bool _isCreatingProject = false;

  /// Ratio the project had when this screen opened (edit mode).
  double? _loadedRatio;

  /// Resize mode picked when the ratio changes: fit instead of keep size.
  bool _fitOnResize = false;

  bool get _ratioLocked => widget.projectId != null && !widget.allowCanvasResize;

  /// New ratio picked while editing, or null if unchanged.
  double? get _changedRatio {
    final double? old = _loadedRatio;
    if (widget.projectId == null || old == null || _canvasHeight <= 0) return null;
    final double now = _canvasWidth / _canvasHeight;
    return (now - old).abs() > 0.001 ? now : null;
  }

  @override
  void initState() {
    super.initState();
    if (widget.projectId != null) {
      _loadExistingProjectSettings();
    } else if (widget.template != null) {
      _enableStickers = false;
      _nameController.text = '${widget.template!.name} Animation';
      _loadTemplateDimensions();
    } else {
      _enableStickers = false;
    }
  }

  Future<void> _loadExistingProjectSettings() async {
    try {
      final project = await widget.repository.loadProject(widget.projectId!);
      if (project != null) {
        setState(() {
          _nameController.text = project.meta.title;
          _fps = project.state['fps'] as int? ?? 14;
          _exportType = project.state['exportType'] as String? ?? 'Mp4';
          _enableStickers = project.state['enableStickers'] as bool? ?? false;
          final bgMap = project.state['globalBackground'] as Map<String, dynamic>?;
          if (bgMap != null) {
            _backgroundColor = Color(bgMap['color'] as int? ?? Colors.white.value);
            _backgroundImagePath = bgMap['imagePath'] as String?;
            _backgroundPattern = bgMap['pattern'] as String?;
          }
          final double? ratio = (project.state['aspectRatio'] as num?)?.toDouble();
          _loadedRatio = ratio;
          if (ratio != null) {
            if ((ratio - 1.0).abs() < 0.05) {
              _canvasWidth = 1000;
              _canvasHeight = 1000;
              _canvasSizeLabel = 'Square (1:1)';
            } else if ((ratio - 16.0 / 9.0).abs() < 0.05) {
              _canvasWidth = 1280;
              _canvasHeight = 720;
              _canvasSizeLabel = 'Landscape (16:9)';
            } else if ((ratio - 9.0 / 16.0).abs() < 0.05) {
              _canvasWidth = 720;
              _canvasHeight = 1280;
              _canvasSizeLabel = 'Portrait (9:16)';
            } else if ((ratio - 4.0 / 3.0).abs() < 0.05) {
              _canvasWidth = 1024;
              _canvasHeight = 768;
              _canvasSizeLabel = 'Tablet (4:3)';
            } else if ((ratio - 3.0 / 4.0).abs() < 0.05) {
              _canvasWidth = 768;
              _canvasHeight = 1024;
              _canvasSizeLabel = 'Tablet Portrait (3:4)';
            } else {
              _canvasWidth = 1280;
              _canvasHeight = (1280 / ratio).round();
              _canvasSizeLabel = 'Custom Aspect Ratio';
            }
          }
        });
      }
    } catch (e) {
      debugPrint('Failed to load existing project settings: $e');
    }
  }

  Future<void> _loadTemplateDimensions() async {
    try {
      final data = await rootBundle.load(widget.template!.previewAsset);
      final bytes = data.buffer.asUint8List();
      final codec = await ui.instantiateImageCodec(bytes);
      final frame = await codec.getNextFrame();
      final image = frame.image;
      
      setState(() {
        _canvasWidth = image.width;
        _canvasHeight = image.height;
        
        final double ratio = _canvasWidth / _canvasHeight;
        if ((ratio - 1.0).abs() < 0.05) {
          _canvasSizeLabel = 'Square (1:1)';
        } else if ((ratio - 16.0 / 9.0).abs() < 0.05) {
          _canvasSizeLabel = 'Landscape (16:9)';
        } else if ((ratio - 9.0 / 16.0).abs() < 0.05) {
          _canvasSizeLabel = 'Portrait (9:16)';
        } else {
          _canvasSizeLabel = 'Template Ratio (${_canvasWidth}:${_canvasHeight})';
        }
      });
    } catch (e) {
      debugPrint('Failed to load template dimensions: $e');
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  void _openCustomBackgroundColorPicker() {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => ColorPickerScreen(
          initialColor: _backgroundColor,
          initialOpacity: _backgroundColor.opacity,
          onColorChanged: (Color newColor, double newOpacity) {
            setState(() {
              _backgroundColor = newColor.withValues(alpha: newOpacity);
              _backgroundImagePath = null;
            });
          },
        ),
      ),
    );
  }

  Future<void> _showPresetsPicker() async {
    final Map<String, dynamic>? result = await Navigator.push<Map<String, dynamic>?>(
      context,
      MaterialPageRoute(
        builder: (context) => BackgroundPresetsScreen(
          initialPattern: _backgroundPattern,
        ),
      ),
    );

    if (result != null) {
      setState(() {
        _backgroundPattern = result['pattern'] as String?;
        _backgroundImagePath = null; // Clear image when a preset is selected
      });
    }
  }

  Future<void> _pickImage(ImageSource source) async {
    try {
      await waitForRasterIdle(timeout: const Duration(milliseconds: 500));
      final XFile? pickedFile = await _imagePicker.pickImage(
        source: source,
        maxWidth: 2560,
        maxHeight: 2560,
        imageQuality: 95,
      );
      if (pickedFile != null && mounted) {
        final double targetRatio = _canvasHeight > 0
            ? (_canvasWidth / _canvasHeight)
            : 1.0;
        final String? croppedPath = await Navigator.push<String?>(
          context,
          MaterialPageRoute(
            builder: (context) => ImageCropScreen(
              imageFile: File(pickedFile.path),
              targetAspectRatio: targetRatio,
              title: 'Crop Background',
            ),
          ),
        );
        if (croppedPath != null && mounted) {
          setState(() {
            _backgroundImagePath = croppedPath;
            _backgroundPattern = null;
          });
        }
      }
    } catch (e) {
      debugPrint('Failed to pick background image: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Failed to pick background image: $e'),
            duration: const Duration(seconds: 3),
          ),
        );
      }
    }
  }

  Future<void> _createProject() async {
    if (_isCreatingProject) return;
    _isCreatingProject = true;

    try {
      final title = _nameController.text.trim().isNotEmpty
          ? _nameController.text.trim()
          : 'My Animation';

      if (widget.projectId != null) {
        try {
          // One locked read-modify-write: can't overwrite a concurrent editor save.
          final bool updated = await widget.repository.updateProject(
            widget.projectId!,
            title: title,
            transformState: (Map<String, dynamic> newState) {
              newState['globalBackground'] = {
                'color': _backgroundColor.value,
                'imagePath': _backgroundImagePath,
                'imageOpacity': 1.0,
                'pattern': _backgroundPattern,
              };
              newState['fps'] = _fps;
              newState['exportType'] = _exportType;
              newState['enableStickers'] = _enableStickers;
              return newState;
            },
          );
          if (updated) {
            if (mounted) {
              final double? ratio = _changedRatio;
              Navigator.pop(
                context,
                ratio == null ? true : CanvasResizeRequest(ratio, fit: _fitOnResize),
              );
            }
            return;
          }
        } catch (e) {
          debugPrint('Failed to save project settings: $e');
        }
        return;
      }

      await AdManager.showCreateProjectInterstitialIfEnabled();
      if (!mounted) return;

    if (widget.template != null && mounted) {
      AppDialogs.showProgressDialog(
        context,
        message: context.tr('creatingProject'),
      );
    }

    try {
      final double aspectRatio = _canvasWidth / _canvasHeight;
      final List<Map<String, dynamic>> canvasesData = [];

      if (widget.template != null) {
        final bool isDrawAccordingMode = widget.templateMode == TemplateMode.drawAccordingTemplate;

        for (int i = 0; i < widget.template!.frameCount; i++) {
          List<Map<String, dynamic>> historyList = [];
          int currentIndex = 0;

          if (!isDrawAccordingMode) {
            final imageUrl = widget.template!.frameAssets[i];
            final Map<String, dynamic> imageContentJson = {
              'type': 'ImageContent',
              'startPoint': {'dx': 0.0, 'dy': 0.0},
              'size': {'dx': _canvasWidth.toDouble(), 'dy': _canvasHeight.toDouble()},
              'imageUrl': imageUrl,
              'paint': {
                'color': Colors.black.value,
                'strokeWidth': 4.0,
                'isAntiAlias': true,
                'style': PaintingStyle.stroke.index,
                'strokeCap': StrokeCap.round.index,
                'strokeJoin': StrokeJoin.round.index,
                'blendMode': BlendMode.srcOver.index,
                'invertColors': false,
                'filterQuality': ui.FilterQuality.none.index,
                'colorFilter': null,
                'imageFilter': null,
                'maskFilter': null,
              }
            };
            historyList.add(imageContentJson);
            currentIndex = 1;
          }

          canvasesData.add({
            'size': null,
            'backgroundColor': Colors.white.value,
            'layers': [
              {
                'id': 'layer_0',
                'name': 'Layer 1',
                'isVisible': true,
                'isLocked': false,
                'opacity': 1.0,
                'blendMode': BlendMode.srcOver.index,
                'currentIndex': currentIndex,
                'history': historyList,
              }
            ],
            'activeLayerId': 'layer_0',
          });
        }
      } else {
        canvasesData.add({
          'size': null,
          'backgroundColor': _backgroundColor.value,
          'strokeWidth': 10.0,
          'strokeColor': Colors.black.value,
          'layers': [
            {
              'id': 'layer_0',
              'name': 'Layer 1',
              'isVisible': true,
              'isLocked': false,
              'opacity': 1.0,
              'blendMode': BlendMode.srcOver.index,
              'currentIndex': 0,
              'history': [],
            }
          ],
          'activeLayerId': 'layer_0',
        });
      }

      final Map<String, dynamic> state = {
        'globalBackground': {
          'color': _backgroundColor.value,
          'imagePath': _backgroundImagePath,
          'imageOpacity': 1.0,
          'pattern': _backgroundPattern,
        },
        'aspectRatio': aspectRatio,
        'fps': _fps,
        'strokeWidth': 10.0,
        'strokeColor': Colors.black.value,
        'colorOpacity': 1.0,
        'exportType': _exportType,
        'templateFolder': widget.template?.folder,
        'templateExtension': widget.template?.extension,
        'templateMode': widget.templateMode == TemplateMode.drawAccordingTemplate
            ? 'drawAccordingTemplate'
            : (widget.template != null ? 'useTemplate' : null),
        'templateFrameCount': widget.template?.frameCount,
        'enableStickers': _enableStickers,
        'canvases': canvasesData,
      };

      List<int>? initialThumbnailBytes;
      if (widget.template != null) {
        try {
          final data = await rootBundle.load(widget.template!.previewAsset);
          initialThumbnailBytes = data.buffer.asUint8List();
        } catch (e) {
          debugPrint('Failed to load initial template preview bytes: $e');
        }
      } else if ((_backgroundPattern != null && _backgroundPattern != 'none') || _backgroundColor != Colors.white || _backgroundImagePath != null) {
        try {
          final ui.PictureRecorder recorder = ui.PictureRecorder();
          const double thumbW = 512.0;
          final double thumbH = (512.0 / (aspectRatio > 0 ? aspectRatio : 1.0)).clamp(256.0, 1024.0);
          final Size size = Size(thumbW, thumbH);
          final Canvas canvas = Canvas(recorder, Offset.zero & size);

          final Color bgColor = PatternBackgroundHelper.getBaseColor(_backgroundPattern, _backgroundColor);

          canvas.drawRect(Offset.zero & size, Paint()..color = bgColor);

          if (_backgroundImagePath != null) {
            try {
              final bytes = await File(_backgroundImagePath!).readAsBytes();
              final codec = await ui.instantiateImageCodec(
                bytes,
                targetWidth: thumbW.toInt().clamp(1, 512),
              );
              ui.FrameInfo? frame;
              try {
                frame = await codec.getNextFrame();
                paintImage(
                  canvas: canvas,
                  rect: Offset.zero & size,
                  image: frame.image,
                  fit: BoxFit.cover,
                );
              } finally {
                try {
                  frame?.image.dispose();
                } catch (_) {}
                codec.dispose();
              }
            } catch (_) {}
          }

          if (_backgroundPattern != null && _backgroundPattern != 'none') {
            final painter = PreviewPatternPainter(_backgroundPattern!);
            painter.paint(canvas, size);
          }

          final picture = recorder.endRecording();
          ui.Image? img;
          try {
            img = await picture.toImage(thumbW.toInt(), thumbH.toInt());
            final byteData = await img.toByteData(format: ui.ImageByteFormat.png);
            initialThumbnailBytes = byteData?.buffer.asUint8List();
          } finally {
            try {
              picture.dispose();
            } catch (_) {}
            try {
              img?.dispose();
            } catch (_) {}
          }
        } catch (e) {
          debugPrint('Failed to generate initial background preset thumbnail: $e');
        }
      }

      final projectId = await widget.repository.saveProject(
        title: title,
        state: state,
        thumbnailBytes: initialThumbnailBytes,
      );

      AnalyticsService.instance.logProjectCreated(
        projectId: projectId,
        name: title,
        aspectRatio: aspectRatio,
        fps: _fps,
        templateMode: state['templateMode'] as String?,
      );

      if (mounted) {
        if (widget.template != null) {
          // Dismiss creating dialog
          Navigator.of(context, rootNavigator: true).pop();
        }

        Navigator.pop(context, projectId);
      }
    } catch (e) {
      if (widget.template != null && mounted) {
        // Dismiss dialog on error
        Navigator.of(context, rootNavigator: true).pop();
      }
      debugPrint('Failed to create template project: $e');
    }
    } finally {
      _isCreatingProject = false;
    }
  }

  Widget _resizeModeOption({
    required Key key,
    required IconData icon,
    required String label,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return Expanded(
      child: GestureDetector(
        key: key,
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
          decoration: BoxDecoration(
            color: selected ? ColorConstants.primaryLight : const Color(0xFFF7F8FA),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: selected ? ColorConstants.primary : Colors.transparent,
              width: 1.5,
            ),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                icon,
                size: 18,
                color: selected ? ColorConstants.primary : ColorConstants.subTextColor,
              ),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  label,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                    color: selected ? ColorConstants.primary : ColorConstants.text_color,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bool isTablet = MediaQuery.of(context).size.shortestSide >= 600;

    return Scaffold(
      extendBodyBehindAppBar: true,
      //backgroundColor: AppColors.background,
      appBar: AppBar(
        leading: const AppBackButton(),
        // Editing an existing project used to say "New Project" /
        // "Create Project", making users think they'd create a duplicate.
        title: Text(
          widget.projectId != null
              ? context.tr('projectSettings')
              : StringConstants.new_project,
          style: const TextStyle(
            color: ColorConstants.darkText,
            fontWeight: FontWeight.w700,
            fontSize: 18,
          ),
        ),
        centerTitle: true,
        elevation: 0,
      ),
      body: SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: isTablet ? 760 : double.infinity),
            child: SingleChildScrollView(
              padding: EdgeInsets.symmetric(
                horizontal: isTablet ? 36.0 : 20.0,
                vertical: isTablet ? 20.0 : 8.0,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
              // 1. Project Name Field
              Text(
                StringConstants.project_name,
                style: const TextStyle(
                  color: ColorConstants.text_color,
                  fontWeight: FontWeight.w600,
                  fontSize: 14,
                ),
              ),
              const SizedBox(height: 10),
              Container(
                decoration: BoxDecoration(
                  color:Colors.white,
                  borderRadius: BorderRadius.circular(21),
                  border: Border.all(color: ColorConstants.border_color,
                  width: 1,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color:ColorConstants.shodow.withValues(alpha: 0.05),
                      offset: const Offset(2,2),
                      spreadRadius: 0,
                      blurRadius: 13,
                    )
                  ]
                ),
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: TextField(
                  controller: _nameController,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w400,
                    color: Colors.black,
                  ),
                  decoration: InputDecoration(
                    hintText: StringConstants.name_your_animation,
                    hintStyle: const TextStyle(
                      color: ColorConstants.subTextColor,
                      fontWeight: FontWeight.w400,
                      fontSize: 14,
                    ),
                    border: InputBorder.none,
                    contentPadding: const EdgeInsets.symmetric(vertical: 13),
                  ),
                ),
              ),
              const SizedBox(height: 20),
              // 2. Aspect Ratio Dropdown
              Text(
                StringConstants.aspect_ratio,
                style: const TextStyle(
                  color: ColorConstants.text_color,
                  fontWeight: FontWeight.w600,
                  fontSize: 14,
                ),
              ),
              const SizedBox(height: 10),
              GestureDetector(
                onTap: _ratioLocked
                    ? () {
                 showToast(message: StringConstants.aspect_ratio_cannot_be_changed);
                      }
                    : () async {
                        final result = await Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (context) => CanvasSizeScreen(
                              initialWidth: _canvasWidth,
                              initialHeight: _canvasHeight,
                              initialName: _canvasSizeLabel,
                            ),
                          ),
                        );

                        if (result != null && result is Map<String, dynamic>) {
                          setState(() {
                            _canvasWidth = result['width'] as int;
                            _canvasHeight = result['height'] as int;
                            _canvasSizeLabel = result['name'] as String;
                          });
                        }
                      },
                child: Container(
                  decoration: BoxDecoration(
                    color: _ratioLocked
                        ? const Color(0xFFF1F2F4)
                        : const Color(0xFFF7F8FA),
                    borderRadius: BorderRadius.circular(21),
                  ),
                  padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 16),
                  child: Row(
                    children: [
                      Text(
                        _canvasSizeLabel,
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w400,
                          color: _ratioLocked
                              ? Colors.black
                              : ColorConstants.text_color,
                        ),
                      ),
                      const Spacer(),
                      Icon(
                        _ratioLocked
                            ? Icons.lock_outline_rounded
                            : Icons.keyboard_arrow_down,
                        color: ColorConstants.subTextColor,
                      ),
                    ],
                  ),
                ),
              ),
              if (widget.projectId != null && widget.allowCanvasResize) ...[
                if (_changedRatio != null) ...[
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      _resizeModeOption(
                        key: const ValueKey('canvas_resize_keep'),
                        icon: Icons.crop_free_rounded,
                        label: context.tr('canvasResizeKeep'),
                        selected: !_fitOnResize,
                        onTap: () => setState(() => _fitOnResize = false),
                      ),
                      const SizedBox(width: 10),
                      _resizeModeOption(
                        key: const ValueKey('canvas_resize_fit'),
                        icon: Icons.fit_screen_rounded,
                        label: context.tr('canvasResizeFit'),
                        selected: _fitOnResize,
                        onTap: () => setState(() => _fitOnResize = true),
                      ),
                    ],
                  ),
                ],
                const SizedBox(height: 6),
                Text(
                  context.tr(_changedRatio != null && _fitOnResize
                      ? 'canvasResizeFitHint'
                      : 'canvasResizeHint'),
                  key: const ValueKey('canvas_resize_hint'),
                  style: const TextStyle(
                    fontSize: 12,
                    color: ColorConstants.subTextColor,
                  ),
                ),
              ],
              const SizedBox(height: 20),

              // 3. Frame Rate Dropdown
              Text(
                StringConstants.frame_rate,
                style: const TextStyle(
                  color: ColorConstants.text_color,
                  fontWeight: FontWeight.w600,
                  fontSize: 14,
                ),
              ),
              const SizedBox(height: 10),
              GestureDetector(
                onTap: () async {
                  final result = await Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (context) => FpsScreen(initialFps: _fps),
                    ),
                  );

                  if (result != null && result is int) {
                    setState(() {
                      _fps = result;
                    });
                  }
                },
                child: Container(
                  decoration: BoxDecoration(
                    color: const Color(0xFFF7F8FA),
                    borderRadius: BorderRadius.circular(21),
                  ),
                  padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 16),
                  child: Row(
                    children: [
                      Text(
                        '${_fps}fps',
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w400,
                          color: ColorConstants.text_color,
                        ),
                      ),
                      const Spacer(),
                      const Icon(
                        Icons.keyboard_arrow_down,
                        color: ColorConstants.subTextColor,
                      ),
                    ],
                  ),
                ),
              ),
              // const SizedBox(height: 20),
              //
              // // 4. Export Type Selector
              //  Text(
              //   StringConstants.export_type,
              //   style: TextStyle(
              //     color: ColorConstants.text_color,
              //     fontWeight: FontWeight.w500,
              //     fontSize: 18,
              //   ),
              // ),
              // const SizedBox(height: 10),
              // Container(
              //   height: 52,
              //   decoration: BoxDecoration(
              //     color: Colors.white,
              //     borderRadius: BorderRadius.circular(21),
              //     border: Border.all(
              //       color: ColorConstants.border_color
              //     ),
              //     boxShadow: [
              //       BoxShadow(
              //         color: ColorConstants.shodow.withValues(alpha: 0.05),
              //         blurRadius: 13,
              //         spreadRadius: 0,
              //         offset: Offset(2, 2)
              //       )
              //     ]
              //   ),
              //   child: Row(
              //     children: [
              //       // Mp4
              //       Expanded(
              //         child: GestureDetector(
              //           onTap: () {
              //             setState(() {
              //               _exportType = 'Mp4';
              //             });
              //           },
              //           child: Container(
              //             decoration: BoxDecoration(
              //               color: _exportType == 'Mp4' ? ColorConstants.selected_type : Colors.transparent,
              //               borderRadius: BorderRadius.only(topLeft: Radius.circular(21),bottomLeft:Radius.circular(21)),
              //               // boxShadow: _exportType == 'Mp4'
              //               //     ? [
              //               //         BoxShadow(
              //               //           color: Colors.black.withOpacity(0.04),
              //               //           blurRadius: 4,
              //               //           offset: const Offset(0, 2),
              //               //         )
              //               //       ]
              //               //     : null,
              //             ),
              //             alignment: Alignment.center,
              //             child: Text(
              //               StringConstants.mp4,
              //               style: TextStyle(
              //                 fontSize: 16,
              //                 fontWeight: FontWeight.w400,
              //                 color: _exportType == 'Mp4' ? ColorConstants.text_color : ColorConstants.text_color,
              //               ),
              //             ),
              //           ),
              //         ),
              //       ),
              //       // GIF
              //       Expanded(
              //         child: GestureDetector(
              //           onTap: () {
              //             setState(() {
              //               _exportType = 'GIF';
              //             });
              //           },
              //           child: Container(
              //             decoration: BoxDecoration(
              //               color: _exportType == 'GIF' ?ColorConstants.selected_type : Colors.transparent,
              //               borderRadius: BorderRadius.only(topRight: Radius.circular(21),bottomRight:Radius.circular(21)),
              //               // boxShadow: _exportType == 'GIF'
              //               //     ? [
              //               //         BoxShadow(
              //               //           color: Colors.black.withOpacity(0.04),
              //               //           blurRadius: 4,
              //               //           offset: const Offset(0, 2),
              //               //         )
              //               //       ]
              //               //     : null,
              //             ),
              //             alignment: Alignment.center,
              //             child: Text(
              //               StringConstants.gif,
              //               style: TextStyle(
              //                 fontSize: 16,
              //                 fontWeight: FontWeight.w400,
              //                 color: _exportType == 'GIF' ? ColorConstants.text_color : ColorConstants.text_color,
              //               ),
              //             ),
              //           ),
              //         ),
              //       ),
              //     ],
              //   ),
              // ),

              // const SizedBox(height: 20),
              // // 4.5 Drawing Interaction Mode Selector
              // Container(
              //   padding: const EdgeInsets.all(16),
              //   decoration: BoxDecoration(
              //     color: Colors.white,
              //     borderRadius: BorderRadius.circular(20),
              //     border: Border.all(color: const Color(0xFFE2E8F0), width: 1.2),
              //     boxShadow: const [
              //       BoxShadow(
              //         color: Color(0x080F172A),
              //         blurRadius: 10,
              //         offset: Offset(0, 3),
              //       ),
              //     ],
              //   ),
              //   child: Column(
              //     crossAxisAlignment: CrossAxisAlignment.start,
              //     children: [
              //       Row(
              //         children: [
              //           Container(
              //             padding: const EdgeInsets.all(6),
              //             decoration: BoxDecoration(
              //               color: ColorConstants.primary.withValues(alpha: 0.10),
              //               borderRadius: BorderRadius.circular(8),
              //             ),
              //             child: const Icon(Icons.touch_app_rounded, color: ColorConstants.primary, size: 18),
              //           ),
              //           const SizedBox(width: 8),
              //           const Text(
              //             'Drawing Interaction Mode',
              //             style: TextStyle(
              //               fontSize: 15,
              //               fontWeight: FontWeight.w800,
              //               color: ColorConstants.darkText,
              //             ),
              //           ),
              //         ],
              //       ),
              //       const SizedBox(height: 6),
              //       Text(
              //         'Choose how strokes behave on canvas (switch anytime inside editor)',
              //         style: TextStyle(
              //           fontSize: 11.5,
              //           color: Colors.grey.shade600,
              //           fontWeight: FontWeight.w500,
              //         ),
              //       ),
              //       const SizedBox(height: 14),
              //       Row(
              //         children: [
              //           // Mode 1: Freehand Draw
              //           Expanded(
              //             child: GestureDetector(
              //               onTap: () {
              //                 setState(() {
              //                   _enableStickers = false;
              //                 });
              //               },
              //               child: AnimatedContainer(
              //                 duration: const Duration(milliseconds: 180),
              //                 padding: const EdgeInsets.all(12),
              //                 decoration: BoxDecoration(
              //                   color: !_enableStickers
              //                       ? ColorConstants.primary.withValues(alpha: 0.08)
              //                       : const Color(0xFFF8FAFC),
              //                   borderRadius: BorderRadius.circular(14),
              //                   border: Border.all(
              //                     color: !_enableStickers
              //                         ? ColorConstants.primary
              //                         : const Color(0xFFE2E8F0),
              //                     width: !_enableStickers ? 2.0 : 1.0,
              //                   ),
              //                 ),
              //                 child: Column(
              //                   crossAxisAlignment: CrossAxisAlignment.start,
              //                   children: [
              //                     Row(
              //                       children: [
              //                         Icon(
              //                           Icons.draw_rounded,
              //                           size: 18,
              //                           color: !_enableStickers
              //                               ? ColorConstants.primary
              //                               : const Color(0xFF64748B),
              //                         ),
              //                         const SizedBox(width: 6),
              //                         Text(
              //                           'Freehand',
              //                           style: TextStyle(
              //                             fontSize: 13,
              //                             fontWeight: FontWeight.w800,
              //                             color: !_enableStickers
              //                                 ? ColorConstants.primary
              //                                 : const Color(0xFF0F172A),
              //                           ),
              //                         ),
              //                       ],
              //                     ),
              //                     const SizedBox(height: 4),
              //                     Text(
              //                       'Classic direct drawing without handles',
              //                       style: TextStyle(
              //                         fontSize: 10.5,
              //                         color: Colors.grey.shade600,
              //                         height: 1.25,
              //                       ),
              //                     ),
              //                   ],
              //                 ),
              //               ),
              //             ),
              //           ),
              //           const SizedBox(width: 10),
              //
              //           // Mode 2: Sticker / Object Mode
              //           Expanded(
              //             child: GestureDetector(
              //               onTap: () {
              //                 setState(() {
              //                   _enableStickers = true;
              //                 });
              //               },
              //               child: AnimatedContainer(
              //                 duration: const Duration(milliseconds: 180),
              //                 padding: const EdgeInsets.all(12),
              //                 decoration: BoxDecoration(
              //                   color: _enableStickers
              //                       ? ColorConstants.primary.withValues(alpha: 0.08)
              //                       : const Color(0xFFF8FAFC),
              //                   borderRadius: BorderRadius.circular(14),
              //                   border: Border.all(
              //                     color: _enableStickers
              //                         ? ColorConstants.primary
              //                         : const Color(0xFFE2E8F0),
              //                     width: _enableStickers ? 2.0 : 1.0,
              //                   ),
              //                 ),
              //                 child: Column(
              //                   crossAxisAlignment: CrossAxisAlignment.start,
              //                   children: [
              //                     Row(
              //                       children: [
              //                         Icon(
              //                           Icons.interests_rounded,
              //                           size: 18,
              //                           color: _enableStickers
              //                               ? ColorConstants.primary
              //                               : const Color(0xFF64748B),
              //                         ),
              //                         const SizedBox(width: 6),
              //                         Text(
              //                           'Sticker Mode',
              //                           style: TextStyle(
              //                             fontSize: 13,
              //                             fontWeight: FontWeight.w800,
              //                             color: _enableStickers
              //                                 ? ColorConstants.primary
              //                                 : const Color(0xFF0F172A),
              //                           ),
              //                         ),
              //                       ],
              //                     ),
              //                     const SizedBox(height: 4),
              //                     Text(
              //                       'Strokes can be moved, scaled & rotated',
              //                       style: TextStyle(
              //                         fontSize: 10.5,
              //                         color: Colors.grey.shade600,
              //                         height: 1.25,
              //                       ),
              //                     ),
              //                   ],
              //                 ),
              //               ),
              //             ),
              //           ),
              //         ],
              //       ),
              //     ],
              //   ),
              // ),
              const SizedBox(height: 20),

              // 5. Background Section
              Row(
                children: [
                  Text(
                    StringConstants.background,
                    style: const TextStyle(
                      color: ColorConstants.darkText,
                      fontWeight: FontWeight.w600,
                      fontSize: 14,
                    ),
                  ),
                  const Spacer(),

                  // Color Fill Icon
                  IconButton(
                    onPressed: _openCustomBackgroundColorPicker,
                    icon: SvgPicture.asset(
                      AssetConstants.color_bucket,
                    ),
                    style: IconButton.styleFrom(
                      padding: EdgeInsets.zero,
                      minimumSize: Size.zero,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                  ),
                  SizedBox(width: 18,),
                  IconButton(
                    icon:SvgPicture.asset(AssetConstants.image_picker),
                    onPressed: () => _pickImage(ImageSource.gallery),
                    tooltip: 'Gallery',
                    style: IconButton.styleFrom(
                      padding: EdgeInsets.zero,
                      minimumSize: Size.zero,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                  ),
                  SizedBox(width: 18,),
                  // Presets Icon
                  IconButton(
                    icon:SvgPicture.asset(AssetConstants.bg_picker),
                    onPressed: _showPresetsPicker,
                    tooltip: 'Presets',
                    style: IconButton.styleFrom(
                      padding: EdgeInsets.zero,
                      minimumSize: Size.zero,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                  ),
                  // Gallery Icon

                ],
              ),
              const SizedBox(height: 10),

              // Background Preview Box
              GestureDetector(
                onTap: () {
                  // Prompt to select background
                  _openCustomBackgroundColorPicker();
                },
                child: Container(
                  height: isTablet ? 260 : 116,
                  width: double.infinity,
                  decoration: BoxDecoration(
                    color: ColorConstants.background_color,
                    borderRadius: BorderRadius.circular(isTablet ? 24 : 21),
                    border: Border.all(color: ColorConstants.border_color),
                    boxShadow: [
                      BoxShadow(
                        color: ColorConstants.shodow.withValues(alpha: 0.05),
                        offset: const Offset(2, 2),
                        spreadRadius: 0,
                        blurRadius: 13,
                      ),
                    ],
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(isTablet ? 18 : 15),
                    child: Stack(
                      children: [
                        // // Solid color
                        Positioned.fill(
                          child: Container(
                            color: PatternBackgroundHelper.getBaseColor(_backgroundPattern, _backgroundColor),
                          ),
                        ),
                      //  Image file
                        if (_backgroundImagePath != null && File(_backgroundImagePath!).existsSync())
                          Positioned.fill(
                            child: Image.file(
                              File(_backgroundImagePath!),
                              fit: BoxFit.cover,
                              errorBuilder: (_, __, ___) => const SizedBox.shrink(),
                            ),
                          ),
                        // Pattern painter overlay
                        if (_backgroundPattern != null)
                          Positioned.fill(
                            child: CustomPaint(
                              painter: PreviewPatternPainter(_backgroundPattern!),
                            ),
                          ),
                        // Center +Add text
                        Center(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (isTablet) ...[
                                Icon(
                                  Icons.add_photo_alternate_outlined,
                                  size: 34,
                                  color: ColorConstants.subTextColor.withValues(alpha: 0.7),
                                ),
                                const SizedBox(height: 8),
                              ],
                              Text(
                                StringConstants.add,
                                style: TextStyle(
                                  fontSize: isTablet ? 16 : 15,
                                  fontWeight: FontWeight.w700,
                                  color: ColorConstants.subTextColor,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 20),

              // 6. Apply Button
              PrimaryButton(
                text: widget.projectId != null
                    ? context.tr('save')
                    : StringConstants.crate_project,
                onPressed: _createProject,
              ),
              const SizedBox(height: 32),
            ],
          ),
        ),
      ),
    ),
  ),
);
  }
}
