import 'dart:async';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../premium/data/pro_feature_gate.dart';
import '../../../premium/presentation/providers/premium_provider.dart';
import 'package:fluttertoast/fluttertoast.dart';
import 'package:image_picker/image_picker.dart';
import 'package:flutter_svg/flutter_svg.dart';
import '../../../../../package_code/paint_contents.dart';
import '../../../../../package_code/src/drawing_bar/brush_preset_panel.dart';
import '../../../../../package_code/src/drawing_bar/brush_presets.dart';
import '../../../../../core/constants/app_colors.dart';
import '../../../../../core/constants/app_assets.dart';
import '../../../../../core/localization/app_localizations.dart';
import '../../../../core/widgets/app_dialogs.dart';
import '../../../../services/addHelper/ad_maniget.dart';
import '../../../../services/addHelper/raster_idle.dart';
import '../controllers/editor_controller.dart';
import '../controllers/editor_providers.dart';
import '../screens/export/make_movie_screen.dart';
import '../../services/video_import_helper.dart';
import '../screens/font_selection_screen.dart';
import 'sticker_widgets/text_sticker_widget.dart';
import 'sticker_widgets/shape_sticker_widget.dart';
import 'auto_between_sheet.dart';
import 'select_tool_lock.dart';

class ToolbarPanel extends ConsumerStatefulWidget {
  final String? projectId;

  const ToolbarPanel({super.key, required this.projectId});

  @override
  ConsumerState<ToolbarPanel> createState() => _ToolbarPanelState();
}

class _ToolbarPanelState extends ConsumerState<ToolbarPanel> {
  final ImagePicker _picker = ImagePicker();
  final ScrollController _toolbarScrollController = ScrollController();
  bool _isOpeningExport = false;

  @override
  void dispose() {
    _toolbarScrollController.dispose();
    super.dispose();
  }

  Future<ui.Image> _getFileImage(String path) async {
    final File file = File(path);
    if (!await file.exists()) {
      throw Exception('Image file does not exist at $path');
    }
    final Uint8List bytes = await file.readAsBytes();
    // decodeImageFromList never calls back for a damaged/unsupported image,
    // which froze the import forever. instantiateImageCodec throws instead,
    // and the caller's try/catch handles it.
    final ui.Codec codec = await ui.instantiateImageCodec(bytes);
    try {
      return (await codec.getNextFrame()).image;
    } finally {
      codec.dispose();
    }
  }

  Future<void> _showExportBottomSheet(WidgetRef ref) async {
    if (_isOpeningExport) return;
    _isOpeningExport = true;
    try {
      final controller = ref.read(editorControllerProvider(widget.projectId));
      if (controller.activeSticker != null) {
        controller.stampActiveSticker();
      }
      await AdManager.showExportInterstitialIfEnabled();
      if (!mounted) return;
      await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => MakeMovieScreen(
            canvases: controller.canvases,
            globalBackground: controller.globalBackground,
            initialMovieName: controller.projectName,
            initialFormat: controller.exportType,
            fps: controller.fps,
            projectAspectRatio: controller.aspectRatio,
            audioState: controller.audioState,
          ),
        ),
      );
    } finally {
      _isOpeningExport = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final controller = ref.watch(editorControllerProvider(widget.projectId));
    final activeSticker = controller.activeSticker;

    if (activeSticker is ActiveTextSticker) {
      return _buildTextStickerToolbar(activeSticker, controller);
    } else if (activeSticker is ActiveShapeSticker && activeSticker.isLasso) {
      return _buildLassoStickerToolbar(activeSticker, controller);
    } else if (controller.currentSubMenu == 'brush') {
      return _buildBrushSubMenu(controller);
    } else if (controller.currentSubMenu == 'shapes') {
      return _buildShapesSubMenu(controller);
    } else {
      return _buildBottomToolbar(controller);
    }
  }

  Widget _buildLassoStickerToolbar(
    ActiveShapeSticker sticker,
    EditorController controller,
  ) {
    final bool isPersp = sticker.transformMode == StickerTransformMode.perspective;
    final bool canPaste = controller.canPasteLassoSelection;

    return Container(
      height: 72,
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border(top: BorderSide(color: Colors.grey.shade200, width: 1)),
      ),
      child: Row(
        children: [
          GestureDetector(
            onTap: () {
              controller.stampActiveSticker();
            },
            child: Container(
              width: 38,
              height: 38,
              margin: const EdgeInsets.only(left: 16, right: 8),
              decoration: BoxDecoration(
                color: const Color(0xFFF4F5F8),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: Colors.grey.shade300, width: 1),
              ),
              child: const Icon(
                Icons.check_rounded,
                size: 20,
                color: ColorConstants.accent,
              ),
            ),
          ),
          Expanded(
            child: LayoutBuilder(
              builder: (context, constraints) {
                final bool isTablet = MediaQuery.of(context).size.shortestSide >= 600;
                return SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  padding: EdgeInsets.symmetric(horizontal: isTablet ? 0 : 8),
                  child: ConstrainedBox(
                    constraints: BoxConstraints(minWidth: constraints.maxWidth),
                    child: Row(
                      mainAxisAlignment: isTablet ? MainAxisAlignment.spaceEvenly : MainAxisAlignment.start,
                      children: [
                        _bottomSubToolItem(
                          label: context.tr('transform'),
                          icon: Icons.crop_free_rounded,
                          isActive: !isPersp,
                          onTap: () {
                            controller.setShapeStickerTransformMode(StickerTransformMode.transform);
                          },
                        ),
                        if (!isTablet) const SizedBox(width: 4),
                        _bottomSubToolItem(
                          label: context.tr('perspective'),
                          icon: Icons.filter_tilt_shift_rounded,
                          isActive: isPersp,
                          onTap: () {
                            controller.setShapeStickerTransformMode(StickerTransformMode.perspective);
                          },
                        ),
                        if (!isTablet) const SizedBox(width: 4),
                        _bottomSubToolItem(
                          label: context.tr('flipH'),
                          icon: Icons.flip_rounded,
                          isActive: sticker.flipX,
                          onTap: () => controller.flipActiveShapeStickerH(),
                        ),
                        if (!isTablet) const SizedBox(width: 4),
                        _bottomSubToolItem(
                          label: context.tr('flipV'),
                          icon: Icons.swap_vert_rounded,
                          isActive: sticker.flipY,
                          onTap: () => controller.flipActiveShapeStickerV(),
                        ),
                        if (!isTablet) const SizedBox(width: 4),
                        _bottomSubToolItem(
                          label: context.tr('rotateRight'),
                          icon: Icons.rotate_right_rounded,
                          isActive: false,
                          onTap: () => controller.rotateActiveShapeSticker90(),
                        ),
                        if (!isTablet) const SizedBox(width: 4),
                        _bottomSubToolItem(
                          label: context.tr('copy'),
                          icon: Icons.copy_rounded,
                          isActive: false,
                          onTap: () {
                            controller.copyActiveLassoSelection();
                            Fluttertoast.showToast(
                              msg: context.tr('selectionCopied'),
                              backgroundColor: const Color(0xFFFF9318),
                              textColor: Colors.white,
                              toastLength: Toast.LENGTH_SHORT,
                            );
                          },
                        ),
                        if (!isTablet) const SizedBox(width: 4),
                        _bottomSubToolItem(
                          label: context.tr('paste'),
                          icon: Icons.paste_rounded,
                          isActive: false,
                          onTap: canPaste
                              ? () async {
                                  final ok = await controller.pasteLassoSelection();
                                  if (ok && context.mounted) {
                                    Fluttertoast.showToast(
                                      msg: context.tr('selectionPasted'),
                                      backgroundColor: const Color(0xFFFF9318),
                                      textColor: Colors.white,
                                      toastLength: Toast.LENGTH_SHORT,
                                    );
                                  }
                                }
                              : () {
                                  Fluttertoast.showToast(
                                    msg: context.tr('noSelectionInClipboard'),
                                    backgroundColor: Colors.grey.shade700,
                                    textColor: Colors.white,
                                    toastLength: Toast.LENGTH_SHORT,
                                  );
                                },
                        ),
                        if (!isTablet) const SizedBox(width: 4),
                        _bottomSubToolItem(
                          label: context.tr('duplicate'),
                          icon: Icons.control_point_duplicate_rounded,
                          isActive: false,
                          onTap: () => controller.duplicateActiveShapeSticker(),
                        ),
                        if (!isTablet) const SizedBox(width: 4),
                        _bottomSubToolItem(
                          label: context.tr('reset'),
                          icon: Icons.refresh_rounded,
                          isActive: false,
                          onTap: () => controller.resetActiveShapeSticker(),
                        ),
                        if (!isTablet) const SizedBox(width: 4),
                        _bottomSubToolItem(
                          label: context.tr('delete'),
                          icon: Icons.delete_outline_rounded,
                          isActive: false,
                          onTap: () => controller.deleteActiveSticker(),
                        ),
                        if (!isTablet) const SizedBox(width: 12),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBottomToolbar(EditorController controller) {
    return Container(
      height: 72,
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border(top: BorderSide(color: Colors.grey.shade200, width: 1)),
      ),
      child: Row(
        children: [
          const SizedBox(width: 16),
          _bottomToolbarCategoryItem(
            label: context.tr('export'),
            svgAsset: AssetConstants.export_icon,
            onTap: () => _showExportBottomSheet(ref),
            isSelected: false,
          ),
          Container(
            height: 36,
            width: 1,
            color: Colors.grey.shade300,
            margin: const EdgeInsets.symmetric(horizontal: 8),
          ),
          Expanded(
            child: LayoutBuilder(
              builder: (context, constraints) {
                final bool isTablet = MediaQuery.of(context).size.shortestSide >= 600;
                return SingleChildScrollView(
                  key: const PageStorageKey('bottom_toolbar_categories_scroll'),
                  controller: _toolbarScrollController,
                  scrollDirection: Axis.horizontal,
                  child: ConstrainedBox(
                    constraints: BoxConstraints(minWidth: constraints.maxWidth),
                    child: Row(
                      mainAxisAlignment: isTablet ? MainAxisAlignment.spaceEvenly : MainAxisAlignment.start,
                      children: [
                        _bottomToolbarCategoryItem(
                          label: context.tr('brush'),
                          svgAsset: AssetConstants.brush_icon,
                          isSelected: controller.activeCategory == 'Brush',
                          onTap: () {
                            controller.activeCategory = 'Brush';
                            controller.drawingController.activeBrushPresetId = null;
                            controller.drawingController.setPaintContent(
                              FreehandLine(),
                            );
                      controller.drawingController.setStyle(
                        strokeWidth: controller.globalStrokeWidth,
                      );
                    },
                  ),
                  _bottomToolbarCategoryItem(
                    label: context.tr('eraser'),
                    svgAsset: AssetConstants.erase_icon,
                    isSelected: controller.activeCategory == 'Erase',
                    onTap: () {
                      controller.drawingController.setPaintContent(Eraser());
                      controller.drawingController.setStyle(
                        strokeWidth: controller.globalStrokeWidth,
                      );
                      controller.activeCategory = 'Erase';
                    },
                  ),
                  _bottomToolbarCategoryItem(
                    label: context.tr('fill'),
                    svgAsset: AssetConstants.paint_icon,
                    isSelected: controller.activeCategory == 'Paint',
                    onTap: () {
                      controller.drawingController.setPaintContent(
                        FillContent(),
                      );
                      controller.drawingController.setStyle(
                        strokeWidth: controller.globalStrokeWidth,
                      );
                      controller.activeCategory = 'Paint';
                    },
                  ),
                  _bottomToolbarCategoryItem(
                    label: context.tr('autoBetween'),
                    icon: Icons.auto_awesome_motion_rounded,
                    isSelected: false,
                    // Rebuild when Pro status changes; lock dot for free iOS.
                    showProLock: ref.watch(
                          premiumProvider.select((s) => s.isPro),
                        ) ==
                            false &&
                        ProFeatureGate.isAutoBetweenLocked,
                    onTap: () {
                      AutoBetweenSheet.show(
                        context,
                        controller,
                        initialFrameIndex: controller.currentIndex,
                      );
                    },
                  ),

                  _bottomToolbarCategoryItem(
                    label: context.tr('select'),
                    svgAsset: AssetConstants.select_icon,
                    isSelected: controller.activeCategory == 'Select',
                    // Rebuild when Pro status changes; lock dot for free iOS.
                    showProLock: ref.watch(
                          premiumProvider.select((s) => s.isPro),
                        ) ==
                            false &&
                        ProFeatureGate.isSelectToolLocked,
                    onTap: () async {
                      if (!await SelectToolLock.requestAccess(context)) return;
                      if (!mounted) return;
                      if (controller.activeSticker != null) {
                        controller.stampActiveSticker();
                      }
                      controller.activeCategory = 'Select';
                      controller.drawingController.setPaintContent(EmptyContent());
                      // Redraw so the lock dot goes away after an unlock.
                      setState(() {});
                    },
                  ),

                  _bottomToolbarCategoryItem(
                    label: context.tr('lasso'),
                    svgAsset: AssetConstants.lesso_icon,
                    isSelected: controller.activeCategory == 'Lasso',
                    onTap: () {
                      controller.drawingController.setPaintContent(Lasso());
                      controller.drawingController.setStyle(
                        strokeWidth: controller.globalStrokeWidth,
                      );
                      controller.activeCategory = 'Lasso';
                    },
                  ),

                  _bottomToolbarCategoryItem(
                    label: context.tr('eyedropper'),
                    svgAsset: AssetConstants.eyedropper,
                    isSelected: controller.activeCategory == 'Eyedropper',
                    onTap: () {
                      controller.drawingController.setPaintContent(
                        Eyedropper(),
                      );
                      controller.activeCategory = 'Eyedropper';
                    },
                  ),
                  _bottomToolbarCategoryItem(
                    label: context.tr('importMedia'),
                    svgAsset: AssetConstants.import_icon,
                    isSelected: controller.activeCategory == 'Import' || controller.activeCategory == 'Assets',
                    onTap: () => _showImportBottomSheet(context, controller),
                  ),

                  _bottomToolbarCategoryItem(
                    label: context.tr('text'),
                    svgAsset: AssetConstants.text_icon,
                    isSelected: controller.isTextToolSelected,
                    onTap: () {
                      if (controller.drawingController.isCurrentLayerLocked) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(context.tr('currentLayerLocked')),
                          ),
                        );
                        return;
                      }
                      controller.isTextToolSelected =
                          !controller.isTextToolSelected;
                      if (controller.isTextToolSelected) {
                        controller.activeCategory = 'Text';
                        if (controller.activeSticker != null &&
                            controller.activeSticker is! ActiveTextSticker) {
                          controller.stampActiveSticker();
                        }
                      } else {
                        controller.activeCategory = 'Brush';
                      }
                    },
                  ),
                  _bottomToolbarCategoryItem(
                    label: context.tr('shapes'),
                    svgAsset: AssetConstants.shapes_icon,
                    isSelected: controller.activeCategory == 'Shapes',
                    onTap: () {
                      controller.currentSubMenu = 'shapes';
                      controller.activeCategory = 'Shapes';
                      controller.selectShape(controller.selectedShape);
                    },
                  ),
                  _bottomToolbarCategoryItem(
                    label: context.tr('blur'),
                    svgAsset: AssetConstants.blur_icon,
                    isSelected: controller.activeCategory == 'Blur',
                    onTap: () {
                      if (controller.activeSticker != null) {
                        controller.stampActiveSticker();
                      }
                      controller.drawingController.setPaintContent(
                        BlurContent(strength: controller.blurStrength),
                      );
                      controller.drawingController.setStyle(
                        strokeWidth: controller.globalStrokeWidth,
                        strength: controller.blurStrength,
                      );
                      controller.activeCategory = 'Blur';
                      controller.currentSubMenu = 'none';
                      controller.drawingController.prepareSnapshot();
                    },
                  ),
                  _bottomToolbarCategoryItem(
                    label: context.tr('smudge'),
                    svgAsset: AssetConstants.smudge_icon,
                    isSelected: controller.activeCategory == 'Smudge',
                    onTap: () {
                      if (controller.activeSticker != null) {
                        controller.stampActiveSticker();
                      }
                      controller.drawingController.setPaintContent(
                        SmudgeContent(strength: controller.smudgeStrength),
                      );
                      controller.drawingController.setStyle(
                        strokeWidth: controller.globalStrokeWidth,
                        strength: controller.smudgeStrength,
                      );
                      controller.activeCategory = 'Smudge';
                      controller.currentSubMenu = 'none';
                      controller.drawingController.prepareSnapshot();
                    },
                  ),
                  const SizedBox(width: 16),
                ],
              ),
            ),
          );
        },
      ),
    ),
  ],
),
    );
  }

  Widget _bottomToolbarCategoryItem({
    required String label,
    IconData? icon,
    String? svgAsset,
    required VoidCallback onTap,
    bool isSelected = false,
    bool showProLock = false,
  }) {
    final Color displayColor = isSelected
        ? ColorConstants.accent
        : (label == context.tr('export') ? const Color(0xFF334155) : const Color(0xFF64748B));
    final controller = ref.read(editorControllerProvider(widget.projectId));
    return GestureDetector(
      onTap: () {
        if (label != context.tr('text')) {
          controller.isTextToolSelected = false;
        }
        onTap();
      },
      behavior: HitTestBehavior.opaque,
      child: Container(
        constraints: const BoxConstraints(minWidth: 54),
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 5),
        margin: const EdgeInsets.symmetric(horizontal: 2),
        decoration: BoxDecoration(
          color: isSelected
              ? ColorConstants.accent.withValues(alpha: 0.09)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          mainAxisSize: MainAxisSize.min,
          children: [
            Stack(
              clipBehavior: Clip.none,
              children: [
                if (svgAsset != null)
                  SvgPicture.asset(
                    svgAsset,
                    width: 22,
                    height: 22,
                    colorFilter: ColorFilter.mode(displayColor, BlendMode.srcIn),
                  )
                else if (icon != null)
                  Icon(icon, color: displayColor, size: 22),
                if (showProLock)
                  Positioned(
                    right: -6,
                    top: -4,
                    child: Container(
                      width: 14,
                      height: 14,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: const LinearGradient(
                          colors: [Color(0xFFFFB038), Color(0xFFFF5E28)],
                        ),
                        border: Border.all(color: Colors.white, width: 1.5),
                      ),
                      child: const Icon(
                        Icons.lock_rounded,
                        size: 8,
                        color: Colors.white,
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 3),
            Text(
              label,
              style: TextStyle(
                color: displayColor,
                fontSize: 11.5,
                fontWeight: isSelected || label == context.tr('export')
                    ? FontWeight.w700
                    : FontWeight.w500,
                letterSpacing: -0.1,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBrushSubMenu(EditorController controller) {
    return Container(
      height: 72,
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border(top: BorderSide(color: Colors.grey.shade200, width: 1)),
      ),
      child: Row(
        children: [
          GestureDetector(
            onTap: () {
              controller.currentSubMenu = 'none';
            },
            child: Container(
              width: 38,
              height: 38,
              margin: const EdgeInsets.only(left: 16, right: 8),
              decoration: BoxDecoration(
                color: const Color(0xFFF4F5F8),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: Colors.grey.shade300, width: 1),
              ),
              child: const Icon(
                Icons.arrow_back_ios_new_rounded,
                size: 16,
                color: Colors.black87,
              ),
            ),
          ),
          Expanded(
            child: LayoutBuilder(
              builder: (context, constraints) {
                final bool isTablet = MediaQuery.of(context).size.shortestSide >= 600;
                return SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  padding: EdgeInsets.symmetric(horizontal: isTablet ? 0 : 4),
                  child: ConstrainedBox(
                    constraints: BoxConstraints(minWidth: constraints.maxWidth),
                    child: Row(
                      mainAxisAlignment: isTablet ? MainAxisAlignment.spaceEvenly : MainAxisAlignment.start,
                      children: [
                        _bottomSubToolItem(
                          label: context.tr('brush'),
                          icon: Icons.brush_rounded,
                          isActive: controller.selectedSubTool == 'brush',
                          onTap: () {
                            controller.selectedSubTool = 'brush';
                            controller.drawingController.setPaintContent(SmoothLine());
                            controller.drawingController.setStyle(
                              strokeWidth: controller.globalStrokeWidth,
                            );
                            BrushPresetPanel.show(
                              context,
                              controller.drawingController,
                            );
                          },
                        ),
                        if (!isTablet) const SizedBox(width: 2),
                        _bottomSubToolItem(
                          label: context.tr('pen'),
                          icon: Icons.edit_rounded,
                          isActive: controller.selectedSubTool == 'pen',
                          onTap: () {
                            controller.selectedSubTool = 'pen';
                            controller.drawingController.setPaintContent(
                              FreehandLine(),
                            );
                            controller.drawingController.setStyle(
                              strokeWidth: controller.globalStrokeWidth,
                            );
                          },
                        ),
                        if (!isTablet) const SizedBox(width: 2),
                        _bottomSubToolItem(
                          label: context.tr('pencil'),
                          icon: Icons.create_rounded,
                          isActive: controller.selectedSubTool == 'pencil',
                          onTap: () {
                            controller.selectedSubTool = 'pencil';
                            controller.drawingController.setPaintContent(
                              kDefaultBrushPresets
                                  .firstWhere(
                                    (BrushPreset p) => p.id == 'pencil',
                                  )
                                  .create(),
                            );
                            controller.drawingController.setStyle(
                              strokeWidth: controller.globalStrokeWidth,
                            );
                          },
                        ),
                        if (!isTablet) const SizedBox(width: 2),
                        _bottomSubToolItem(
                          label: context.tr('line'),
                          icon: Icons.horizontal_rule_rounded,
                          isActive: controller.selectedSubTool == 'line',
                          onTap: () {
                            controller.selectedSubTool = 'line';
                            controller.drawingController.setPaintContent(SimpleLine());
                            controller.drawingController.setStyle(
                              strokeWidth: controller.globalStrokeWidth,
                            );
                          },
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildShapesSubMenu(EditorController controller) {
    return Container(
      height: 72,
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border(top: BorderSide(color: Colors.grey.shade200, width: 1)),
      ),
      child: Row(
        children: [
          GestureDetector(
            onTap: () {
              controller.currentSubMenu = 'none';
            },
            child: Container(
              width: 38,
              height: 38,
              margin: const EdgeInsets.only(left: 16, right: 8),
              decoration: BoxDecoration(
                color: const Color(0xFFF4F5F8),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: Colors.grey.shade300, width: 1),
              ),
              child: const Icon(
                Icons.arrow_back_ios_new_rounded,
                size: 16,
                color: Colors.black87,
              ),
            ),
          ),
          Expanded(
            child: LayoutBuilder(
              builder: (context, constraints) {
                final bool isTablet = MediaQuery.of(context).size.shortestSide >= 600;
                return SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  padding: EdgeInsets.symmetric(horizontal: isTablet ? 0 : 4),
                  child: ConstrainedBox(
                    constraints: BoxConstraints(minWidth: constraints.maxWidth),
                    child: Row(
                      mainAxisAlignment: isTablet ? MainAxisAlignment.spaceEvenly : MainAxisAlignment.start,
                      children: [
                        _bottomSubToolItem(
                          label: context.tr('heart'),
                          svgAsset: AssetConstants.heart,
                          isActive: controller.selectedShape == 'heart',
                          onTap: () {
                            controller.selectShape('heart');
                          },
                        ),
                        if (!isTablet) const SizedBox(width: 2),
                        _bottomSubToolItem(
                          label: context.tr('circle'),
                          svgAsset: AssetConstants.circle,
                          isActive: controller.selectedShape == 'circle',
                          onTap: () {
                            controller.selectShape('circle');
                          },
                        ),
                        if (!isTablet) const SizedBox(width: 2),
                        _bottomSubToolItem(
                          label: context.tr('square'),
                          svgAsset: AssetConstants.square,
                          isActive: controller.selectedShape == 'square',
                          onTap: () {
                            controller.selectShape('square');
                          },
                        ),
                        if (!isTablet) const SizedBox(width: 2),
                        _bottomSubToolItem(
                          label: context.tr('triangle'),
                          svgAsset: AssetConstants.triangle,
                          isActive: controller.selectedShape == 'triangle',
                          onTap: () {
                            controller.selectShape('triangle');
                          },
                        ),
                        if (!isTablet) const SizedBox(width: 2),
                        _bottomSubToolItem(
                          label: context.tr('line'),
                          svgAsset: AssetConstants.line_icon,
                          isActive: controller.selectedShape == 'line',
                          onTap: () {
                            controller.selectShape('line');
                          },
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }


  Widget _bottomSubToolItem({
    required String label,
    IconData? icon,
    String? svgAsset,
    required bool isActive,
    required VoidCallback onTap,
  }) {
    final Color activeColor = ColorConstants.accent;
    final Color inactiveColor = Colors.grey.shade600;
    final Color itemColor = isActive ? activeColor : inactiveColor;

    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: isActive
              ? activeColor.withValues(alpha: 0.12)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(10),
          border: isActive
              ? Border.all(color: activeColor.withValues(alpha: 0.4), width: 1.0)
              : Border.all(color: Colors.transparent, width: 1.0),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (svgAsset != null)
              SvgPicture.asset(
                svgAsset,
                width: 22,
                height: 22,
                colorFilter: ColorFilter.mode(itemColor, BlendMode.srcIn),
              )
            else if (icon != null)
              Icon(icon, color: itemColor, size: 22),
            const SizedBox(height: 4),
            Text(
              label,
              style: TextStyle(
                color: itemColor,
                fontSize: 11,
                fontWeight: isActive ? FontWeight.w700 : FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTextStickerToolbar(
    ActiveTextSticker sticker,
    EditorController controller,
  ) {
    return Container(
      height: 72,
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border(top: BorderSide(color: Colors.grey.shade200, width: 1)),
      ),
      child: Row(
        children: [
          GestureDetector(
            onTap: () {
              controller.stampActiveSticker();
              controller.isTextToolSelected = false;
              controller.activeCategory = 'Brush';
            },
            child: Container(
              width: 38,
              height: 38,
              margin: const EdgeInsets.only(left: 16, right: 8),
              decoration: BoxDecoration(
                color: const Color(0xFFF4F5F8),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: Colors.grey.shade300, width: 1),
              ),
              child: const Icon(
                Icons.arrow_back_ios_new_rounded,
                size: 16,
                color: Colors.black87,
              ),
            ),
          ),
          Expanded(
            child: LayoutBuilder(
              builder: (context, constraints) {
                final bool isTablet = MediaQuery.of(context).size.shortestSide >= 600;
                return SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  padding: EdgeInsets.symmetric(horizontal: isTablet ? 0 : 4),
                  child: ConstrainedBox(
                    constraints: BoxConstraints(minWidth: constraints.maxWidth),
                    child: Row(
                      mainAxisAlignment: isTablet ? MainAxisAlignment.spaceEvenly : MainAxisAlignment.start,
                      children: [
                        _bottomSubToolItem(
                          label: context.tr('editText'),
                          icon: Icons.edit_rounded,
                          isActive: false,
                          onTap: () => _editTextStickerContent(sticker, controller),
                        ),
                        if (!isTablet) const SizedBox(width: 2),
                        _bottomSubToolItem(
                          label: context.tr('fonts'),
                          icon: Icons.font_download_rounded,
                          isActive: false,
                          onTap: () => _openFontSelectionScreen(sticker, controller),
                        ),
                        if (!isTablet) const SizedBox(width: 2),
                        _bottomSubToolItem(
                          label: context.tr('format'),
                          icon: Icons.format_size_rounded,
                          isActive: false,
                          onTap: () => _showSizeOpacitySheet(sticker, controller),
                        ),
                        if (!isTablet) const SizedBox(width: 2),
                        _bottomSubToolItem(
                          label: context.tr('flipH'),
                          icon: Icons.flip_rounded,
                          isActive: sticker.flipX,
                          onTap: () => controller.flipActiveTextStickerH(),
                        ),
                        if (!isTablet) const SizedBox(width: 2),
                        _bottomSubToolItem(
                          label: context.tr('rotateRight'),
                          icon: Icons.rotate_right_rounded,
                          isActive: false,
                          onTap: () => controller.rotateActiveTextSticker90(),
                        ),
                        if (!isTablet) const SizedBox(width: 2),
                        _bottomSubToolItem(
                          label: context.tr('delete'),
                          icon: Icons.delete_outline_rounded,
                          isActive: false,
                          onTap: () => controller.deleteActiveSticker(),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  void _editTextStickerContent(
    ActiveTextSticker sticker,
    EditorController controller,
  ) async {
    final text = await AppDialogs.showTextStickerDialog(
      context,
      initialText: sticker.text,
      title: context.tr('editText'),
    );
    if (text != null && text.trim().isNotEmpty) {
      sticker.text = text.trim();
      controller.updateSnapshot();
    }
  }

  void _openFontSelectionScreen(
    ActiveTextSticker sticker,
    EditorController controller,
  ) {
    FontSelectionScreen.open(
      context,
      sticker: sticker,
      controller: controller,
    );
  }

  void _showSizeOpacitySheet(
    ActiveTextSticker sticker,
    EditorController controller,
  ) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setModalState) {
            return SafeArea(
              top: false,
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxHeight: MediaQuery.of(context).size.height * 0.85,
                ),
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Text(
                            context.tr('textStyleAndSize'),
                            style: const TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const Spacer(),
                          IconButton(
                            icon: const Icon(Icons.close_rounded),
                            onPressed: () => Navigator.pop(context),
                          ),
                        ],
                      ),
                      const Divider(height: 1),
                      const SizedBox(height: 16),
                      Row(
                        children: [
                          SizedBox(
                            width: 128,
                            child: Row(
                              children: [
                                const Icon(
                                  Icons.format_size_rounded,
                                  color: Colors.grey,
                                  size: 20,
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: FittedBox(
                                    fit: BoxFit.scaleDown,
                                    alignment: Alignment.centerLeft,
                                    child: Text(
                                      context.tr('size'),
                                      style: const TextStyle(
                                        fontWeight: FontWeight.bold,
                                        fontSize: 14,
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 4),
                          Expanded(
                            child: SliderTheme(
                              data: SliderTheme.of(context).copyWith(
                                trackHeight: 3.5,
                                activeTrackColor: ColorConstants.accent,
                                inactiveTrackColor: const Color(0xFFE2E8F0),
                                thumbColor: ColorConstants.accent,
                                thumbShape: const RoundSliderThumbShape(
                                  enabledThumbRadius: 7,
                                  elevation: 1.5,
                                ),
                                overlayShape: const RoundSliderOverlayShape(
                                  overlayRadius: 14,
                                ),
                              ),
                              child: Slider(
                                value: sticker.fontSize.clamp(10.0, 100.0),
                                min: 10.0,
                                max: 100.0,
                                onChanged: (val) {
                                  sticker.fontSize = val;
                                  setModalState(() {});
                                  controller.updateSnapshot();
                                },
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),
                          SizedBox(
                            width: 48,
                            child: Text(
                              '${sticker.fontSize.round()}px',
                              textAlign: TextAlign.right,
                              style: const TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 13,
                                color: Color(0xFF334155),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      Row(
                        children: [
                          SizedBox(
                            width: 128,
                            child: Row(
                              children: [
                                const Icon(
                                  Icons.opacity_rounded,
                                  color: Colors.grey,
                                  size: 20,
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: FittedBox(
                                    fit: BoxFit.scaleDown,
                                    alignment: Alignment.centerLeft,
                                    child: Text(
                                      context.tr('opacity'),
                                      style: const TextStyle(
                                        fontWeight: FontWeight.bold,
                                        fontSize: 14,
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 4),
                          Expanded(
                            child: SliderTheme(
                              data: SliderTheme.of(context).copyWith(
                                trackHeight: 3.5,
                                activeTrackColor: ColorConstants.accent,
                                inactiveTrackColor: const Color(0xFFE2E8F0),
                                thumbColor: ColorConstants.accent,
                                thumbShape: const RoundSliderThumbShape(
                                  enabledThumbRadius: 7,
                                  elevation: 1.5,
                                ),
                                overlayShape: const RoundSliderOverlayShape(
                                  overlayRadius: 14,
                                ),
                              ),
                              child: Slider(
                                value: sticker.opacity.clamp(0.0, 1.0),
                                min: 0.0,
                                max: 1.0,
                                onChanged: (val) {
                                  sticker.opacity = val;
                                  sticker.color = sticker.color.withValues(
                                    alpha: val,
                                  );
                                  setModalState(() {});
                                  controller.updateSnapshot();
                                },
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),
                          SizedBox(
                            width: 48,
                            child: Text(
                              '${(sticker.opacity * 100).round()}%',
                              textAlign: TextAlign.right,
                              style: const TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 13,
                                color: Color(0xFF334155),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 24),
                      Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  context.tr('format'),
                                  style: const TextStyle(
                                    fontWeight: FontWeight.bold,
                                    fontSize: 13,
                                    color: Colors.grey,
                                  ),
                                ),
                                const SizedBox(height: 8),
                                Container(
                                  decoration: BoxDecoration(
                                    color: Colors.grey[100],
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 4,
                                    vertical: 2,
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      _styleToggleButton(
                                        label: 'B',
                                        isActive: sticker.isBold,
                                        onTap: () {
                                          sticker.isBold = !sticker.isBold;
                                          setModalState(() {});
                                          controller.updateSnapshot();
                                        },
                                        style: const TextStyle(
                                          fontWeight: FontWeight.bold,
                                          fontSize: 16,
                                        ),
                                      ),
                                      _styleToggleButton(
                                        label: 'I',
                                        isActive: sticker.isItalic,
                                        onTap: () {
                                          sticker.isItalic = !sticker.isItalic;
                                          setModalState(() {});
                                          controller.updateSnapshot();
                                        },
                                        style: const TextStyle(
                                          fontStyle: FontStyle.italic,
                                          fontSize: 16,
                                        ),
                                      ),
                                      _styleToggleButton(
                                        label: 'U',
                                        isActive: sticker.isUnderline,
                                        onTap: () {
                                          sticker.isUnderline =
                                              !sticker.isUnderline;
                                          setModalState(() {});
                                          controller.updateSnapshot();
                                        },
                                        style: const TextStyle(
                                          decoration: TextDecoration.underline,
                                          fontSize: 16,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  context.tr('alignment'),
                                  style: const TextStyle(
                                    fontWeight: FontWeight.bold,
                                    fontSize: 13,
                                    color: Colors.grey,
                                  ),
                                ),
                                const SizedBox(height: 8),
                                Container(
                                  decoration: BoxDecoration(
                                    color: Colors.grey[100],
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 4,
                                    vertical: 2,
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      _alignmentButton(
                                        icon: Icons.format_align_left_rounded,
                                        isActive:
                                            sticker.textAlign == TextAlign.left,
                                        onTap: () {
                                          sticker.textAlign = TextAlign.left;
                                          setModalState(() {});
                                          controller.updateSnapshot();
                                        },
                                      ),
                                      _alignmentButton(
                                        icon: Icons.format_align_center_rounded,
                                        isActive:
                                            sticker.textAlign == TextAlign.center,
                                        onTap: () {
                                          sticker.textAlign = TextAlign.center;
                                          setModalState(() {});
                                          controller.updateSnapshot();
                                        },
                                      ),
                                      _alignmentButton(
                                        icon: Icons.format_align_right_rounded,
                                        isActive:
                                            sticker.textAlign == TextAlign.right,
                                        onTap: () {
                                          sticker.textAlign = TextAlign.right;
                                          setModalState(() {});
                                          controller.updateSnapshot();
                                        },
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }

  Widget _styleToggleButton({
    required String label,
    required bool isActive,
    required VoidCallback onTap,
    required TextStyle style,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 32,
        height: 32,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: isActive ? ColorConstants.accent : Colors.transparent,
          borderRadius: BorderRadius.circular(6),
        ),
        child: Text(
          label,
          style: style.copyWith(
            color: isActive ? Colors.white : Colors.black87,
          ),
        ),
      ),
    );
  }

  Widget _alignmentButton({
    required IconData icon,
    required bool isActive,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 32,
        height: 32,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: isActive ? ColorConstants.accent : Colors.transparent,
          borderRadius: BorderRadius.circular(6),
        ),
        child: Icon(
          icon,
          size: 18,
          color: isActive ? Colors.white : Colors.black87,
        ),
      ),
    );
  }

  Future<void> _showImportBottomSheet(BuildContext context, EditorController controller) async {
    final selectedOption = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (BuildContext context) {
        return Container(
          decoration: const BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
          ),
          child: SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(
                    child: Container(
                      width: 40,
                      height: 4.5,
                      margin: const EdgeInsets.only(bottom: 18),
                      decoration: BoxDecoration(
                        color: const Color(0xFFE2E8F0),
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                  ),
                  Row(
                    children: [
                      Container(
                        width: 36,
                        height: 36,
                        decoration: BoxDecoration(
                          color: ColorConstants.accent.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Center(
                          child: SvgPicture.asset(
                            AssetConstants.import_icon,
                            width: 18,
                            height: 18,
                            colorFilter: const ColorFilter.mode(
                              ColorConstants.accent,
                              BlendMode.srcIn,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            context.tr('importMedia'),
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w800,
                              color: Color(0xFF0F172A),
                            ),
                          ),
                          Text(
                            context.tr('importMediaSubtitle'),
                            style: const TextStyle(
                              fontSize: 11.5,
                              color: Color(0xFF64748B),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                  const SizedBox(height: 18),

                  // 1. Video Animation Option
                  _buildImportOptionTile(
                    icon: Icons.movie_creation_rounded,
                    iconColor: const Color(0xFF8B5CF6),
                    iconBgColor: const Color(0xFFF3E8FF),
                    title: context.tr('importVideoAnimation'),
                    subtitle: context.tr('importVideoSubtitle'),
                    badge: context.tr('animation'),
                    onTap: () => Navigator.of(context).pop('video'),
                  ),
                  const SizedBox(height: 10),

                  // 2. Photo Gallery Option
                  _buildImportOptionTile(
                    icon: Icons.photo_library_rounded,
                    iconColor: const Color(0xFF2563EB),
                    iconBgColor: const Color(0xFFEFF6FF),
                    title: context.tr('photoGalleryImage'),
                    subtitle: context.tr('photoGallerySubtitle'),
                    onTap: () => Navigator.of(context).pop('gallery'),
                  ),
                  const SizedBox(height: 10),

                  // 3. Camera Option
                  _buildImportOptionTile(
                    icon: Icons.photo_camera_rounded,
                    iconColor: const Color(0xFFEA580C),
                    iconBgColor: const Color(0xFFFFF7ED),
                    title: context.tr('cameraPhoto'),
                    subtitle: context.tr('cameraPhotoSubtitle'),
                    onTap: () => Navigator.of(context).pop('camera'),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );

    if (selectedOption == null || !mounted || !context.mounted) return;

    await AdManager.showImportInterstitialIfEnabled();
    // `context` is a parameter: check IT, not just this State.
    if (!mounted || !context.mounted) return;

    if (selectedOption == 'video') {
      await VideoImportHelper.importVideo(
        context: context,
        controller: controller,
        picker: _picker,
      );
    } else if (selectedOption == 'gallery' || selectedOption == 'camera') {
      try {
        await waitForRasterIdle(timeout: const Duration(milliseconds: 500));
        final source = selectedOption == 'camera' ? ImageSource.camera : ImageSource.gallery;
        final XFile? file = await _picker.pickImage(
          source: source,
          maxWidth: 2560,
          maxHeight: 2560,
          imageQuality: 95,
        );
        if (file != null && mounted && context.mounted) {
          final ui.Image image = await _getFileImage(file.path);
          controller.addImageSticker(image, imageUrl: file.path);
        }
      } catch (e) {
        debugPrint('Error picking sticker image: $e');
        if (mounted && context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Could not pick image: $e'),
              duration: const Duration(seconds: 3),
            ),
          );
        }
      }
    }
  }

  Widget _buildImportOptionTile({
    required IconData icon,
    required Color iconColor,
    required Color iconBgColor,
    required String title,
    required String subtitle,
    String? badge,
    required VoidCallback onTap,
  }) {
    return Material(
      color: const Color(0xFFF8FAFC),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: const BorderSide(color: Color(0xFFE2E8F0)),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: iconBgColor,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(icon, color: iconColor, size: 22),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        // Long titles (e.g. Russian) wrap instead of
                        // overflowing past the badge.
                        Flexible(
                          child: Text(
                            title,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 14,
                              color: Color(0xFF0F172A),
                            ),
                          ),
                        ),
                        if (badge != null) ...[
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: iconBgColor,
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              badge,
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w700,
                                color: iconColor,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: const TextStyle(
                        fontSize: 11,
                        color: Color(0xFF64748B),
                      ),
                    ),
                  ],
                ),
              ),
              const Icon(
                Icons.arrow_forward_ios_rounded,
                size: 13,
                color: Color(0xFF94A3B8),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
