import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:gal/gal.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../core/localization/app_localizations.dart';
import '../../../../core/utils/app_path_provider.dart';
import '../../services/movie_export_service.dart';
import '../controllers/editor_controller.dart';

bool _frameSaveInProgress = false;

/// Renders one frame to a PNG and saves it into the "Clipax" gallery album.
/// Shows a short snackbar with the result. Never throws.
Future<void> saveFrameAsImage(
  BuildContext context,
  EditorController controller,
  int index,
) async {
  if (_frameSaveInProgress) return;
  if (index < 0 || index >= controller.canvases.length) return;
  _frameSaveInProgress = true;
  final messenger = ScaffoldMessenger.maybeOf(context);
  final String okText = context.tr('frameSavedToGallery');
  final String failText = context.tr('frameSaveFailed');
  File? tmp;
  try {
    final bytes = await MovieExportService.renderFramePng(
      controller: controller.canvases[index],
      globalBackground: controller.globalBackground,
    );
    final dir = await AppPathProvider.getSafeTempDirectory();
    tmp = File(
      '${dir.path}/clipax_frame_${index + 1}_${DateTime.now().millisecondsSinceEpoch}.png',
    );
    await tmp.writeAsBytes(bytes, flush: true);
    await Gal.putImage(tmp.path, album: 'Clipax');
    HapticFeedback.lightImpact();
    _showResult(messenger, okText, success: true);
  } catch (e) {
    debugPrint('Save frame as image failed: $e');
    _showResult(messenger, failText, success: false);
  } finally {
    _frameSaveInProgress = false;
    try {
      if (tmp != null && await tmp.exists()) await tmp.delete();
    } catch (_) {}
  }
}

void _showResult(
  ScaffoldMessengerState? messenger,
  String text, {
  required bool success,
}) {
  if (messenger == null || !messenger.mounted) return;
  messenger.hideCurrentSnackBar();
  messenger.showSnackBar(
    SnackBar(
      duration: const Duration(milliseconds: 1800),
      behavior: SnackBarBehavior.floating,
      backgroundColor: const Color(0xFF2A2533),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      content: Row(
        children: [
          Icon(
            success ? Icons.check_circle_rounded : Icons.error_outline_rounded,
            color: success ? ColorConstants.primary : Colors.redAccent,
            size: 20,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              text,
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w600,
                fontSize: 13,
              ),
            ),
          ),
        ],
      ),
    ),
  );
}
