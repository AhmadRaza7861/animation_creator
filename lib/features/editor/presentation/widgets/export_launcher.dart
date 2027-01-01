import 'package:flutter/material.dart';

import '../../../../services/addHelper/ad_maniget.dart';
import '../controllers/editor_controller.dart';
import '../screens/export/make_movie_screen.dart';

/// Opens the export screen for the project in the editor.
class ExportLauncher {
  ExportLauncher._();

  static bool _isOpening = false;

  static Future<void> open(
    BuildContext context,
    EditorController controller,
  ) async {
    if (_isOpening) return;
    _isOpening = true;
    try {
      if (controller.activeSticker != null) {
        controller.stampActiveSticker();
      }
      await AdManager.showExportInterstitialIfEnabled();
      if (!context.mounted) return;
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
      _isOpening = false;
    }
  }
}
