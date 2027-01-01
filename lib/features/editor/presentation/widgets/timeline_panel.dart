import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:fluttertoast/fluttertoast.dart';
import '../../../../core/localization/app_localizations.dart';
import '../controllers/editor_providers.dart';
import 'canvas_selector.dart';
import '../../../audio/presentation/widgets/audio_timeline_studio.dart';
import '../screens/gallery_screen.dart';
import '../screens/animation_preview_screen.dart';
import '../../services/video_import_helper.dart';
import '../../../../core/widgets/app_dialogs.dart';
import 'auto_between_sheet.dart';
import '../../../audio/services/frame_audio_waveform.dart';
import 'frame_image_saver.dart';
import '../../../audio/services/frame_audio_scrubber.dart';

class TimelinePanel extends ConsumerWidget {
  final String? projectId;

  const TimelinePanel({
    super.key,
    required this.projectId,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final controller = ref.watch(editorControllerProvider(projectId));

    if (controller.isAudioStudioOpen) {
      return AudioTimelineStudio(
        audioState: controller.audioState,
        currentFrameIndex: controller.currentIndex,
        totalFrames: controller.canvases.length,
        fps: controller.fps,
        frameThumbnails: controller.thumbnails,
        onToggleAudioMode: () {
          controller.isAudioStudioOpen = false;
        },
        onFrameSelected: (index) {
          controller.selectCanvas(index);
        },
        onAddFrame: () {
          controller.addFrame();
        },
        onAudioStateChanged: (updated) {
          final delta = controller.updateAudioState(
            updated,
            autoAddFrames: true,
            autoRemoveFrames: true,
          );
          if (delta > 0) {
            Fluttertoast.showToast(
              msg: 'Added $delta frames to match audio duration (${controller.canvases.length} total)',
              backgroundColor: const Color(0xFFFF9318),
              textColor: Colors.white,
              toastLength: Toast.LENGTH_SHORT,
            );
          } else if (delta < 0) {
            final removed = -delta;
            Fluttertoast.showToast(
              msg: 'Removed $removed empty frame${removed > 1 ? "s" : ""} (${controller.canvases.length} total)',
              backgroundColor: const Color(0xFFFF9318),
              textColor: Colors.white,
              toastLength: Toast.LENGTH_SHORT,
            );
          }
        },
      );
    }

    void openGallery() {
      final validImages = controller.thumbnails.whereType<ui.Image>().toList();
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (context) => GalleryScreen(images: validImages),
        ),
      );
    }

    void importVideo() async {
      await VideoImportHelper.importVideo(
        context: context,
        controller: controller,
      );
    }

    void openPreview() async {
      // Save state before preview
      controller.saveProject();

      final updatedFps = await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (context) => AnimationPreviewScreen(
            canvases: controller.canvases,
            aspectRatio: controller.aspectRatio,
            globalBackground: controller.globalBackground,
            initialFps: controller.fps,
            audioState: controller.audioState,
            initialAudioMuted: controller.previewAudioMuted,
            onAudioMutedChanged: (bool muted) {
              controller.previewAudioMuted = muted;
            },
          ),
        ),
      );

      if (updatedFps != null && updatedFps is int) {
        controller.fps = updatedFps;
      }
    }

    void onFrameAction(String action, int index) {
      if (action == 'copy') {
        controller.copyFrame(index);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(context.tr('frameCopied')),
            duration: const Duration(milliseconds: 1200),
            behavior: SnackBarBehavior.floating,
          ),
        );
      } else if (action == 'paste') {
        if (controller.hasClipboardFrame) {
          controller.pasteFrame(index);
        } else {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(context.tr('noFrameInClipboard')),
              duration: const Duration(milliseconds: 1200),
              behavior: SnackBarBehavior.floating,
            ),
          );
        }
      } else if (action == 'duplicate') {
        controller.duplicateFrame(index);
      } else if (action == 'left') {
        controller.addFrameAt(index, isRight: false);
      } else if (action == 'right') {
        controller.addFrameAt(index, isRight: true);
      } else if (action == 'saveImage') {
        saveFrameAsImage(context, controller, index);
      } else if (action == 'autoBetween') {
        AutoBetweenSheet.show(
          context,
          controller,
          initialFrameIndex: index,
        );
      } else if (action == 'delete') {
        if (controller.canvases.length > 1) {
          AppDialogs.showDeleteFrameDialog(
            context,
            frameIndex: index,
          ).then((confirmed) {
            if (confirmed) {
              controller.deleteFrame(index);
            }
          });
        } else {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(context.tr('cannotDeleteLastFrame')),
              duration: const Duration(milliseconds: 1200),
              behavior: SnackBarBehavior.floating,
            ),
          );
        }
      }
    }

    return CanvasSelector(
      aspectRatio: controller.aspectRatio,
      thumbnails: controller.thumbnails,
      frameImagePaths: controller.frameImagePaths,
      currentIndex: controller.currentIndex,
      onSelect: (index) => controller.selectCanvas(index),
      // Hear the soundtrack while scrolling frames (uses the preview's
      // sound on/off setting; silent projects create no audio players).
      onScrubAudio: (framePosition) => FrameAudioScrubber.instance.scrubToFrame(
        state: controller.audioState,
        framePosition: framePosition,
        fps: controller.fps,
        muted: controller.previewAudioMuted,
      ),
      onScrubAudioEnd: FrameAudioScrubber.instance.end,
      onScrubAudioStart: () => FrameAudioScrubber.instance.prepare(
        state: controller.audioState,
        muted: controller.previewAudioMuted,
      ),
      onAdd: () => controller.addFrame(),
      onOpenGallery: openGallery,
      onOpenFrames: () {
        controller.showLayerPanel = !controller.showLayerPanel;
      },
      onImportVideo: importVideo,
      onPlay: openPreview,
      onFrameAction: onFrameAction,
      canvasKeys: controller.canvasKeys,
      onReorder: (oldIdx, newIdx) => controller.reorderFrames(oldIdx, newIdx),
      globalBackground: controller.globalBackground,
      layerCount: controller.drawingController.layers.length,
      showLayersButton: false,
      drawingController: controller.drawingController,
      onOpenAudioStudio: () {
        controller.isAudioStudioOpen = true;
      },
      audioClipCount: controller.audioState.allClips.length,
      frameWaveform: FrameAudioWaveform.forProject(
        controller.audioState,
        controller.canvases.length,
        controller.fps,
      ),
      onRequestThumbnail: (index) => controller.requestThumbnail(index),
      frameHasCustomStrokes: (index) => controller.frameHasCustomStrokes(index),
      fps: controller.fps,
      fastScrollNotifier: controller.fastScrollNotifier,
    );
  }
}
