import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

import '../../../core/services/remote_config_service.dart';
import '../../../core/utils/app_path_provider.dart';
import '../../onboarding/data/onboarding_service.dart';

/// Decides when to show the "What's new" pages (FlipaClip shows the same
/// kind of carousel after an update).
///
/// Shown once per [releaseId], only to existing users (onboarding already
/// done before this launch). New users mark the release as seen when they
/// finish onboarding, so they never get a "what's new" for features they
/// have never missed.
class WhatsNewService {
  WhatsNewService._();

  /// Change this (and the pages) to announce a new set of features.
  static const String releaseId = '2026-12-canvas-timelapse-stylus';

  static const String _fileName = 'whats_new.json';
  static bool _shownThisLaunch = false;

  @visibleForTesting
  static Directory? debugDirectoryOverride;

  static Future<File> _file() async {
    final Directory dir = debugDirectoryOverride ??
        await AppPathProvider.getSafeDocumentsDirectory();
    return File('${dir.path}/$_fileName');
  }

  static Future<String?> lastSeenRelease() async {
    try {
      final File f = await _file();
      if (!await f.exists()) return null;
      final Object? data = jsonDecode(await f.readAsString());
      if (data is Map && data['seen'] is String) return data['seen'] as String;
    } catch (e) {
      debugPrint('WhatsNewService read failed: $e');
    }
    return null;
  }

  static Future<void> markSeen() async {
    try {
      final File f = await _file();
      await f.writeAsString(jsonEncode({'seen': releaseId}), flush: true);
    } catch (e) {
      debugPrint('WhatsNewService save failed: $e');
    }
  }

  static Future<bool> shouldShow() async {
    if (_shownThisLaunch) return false;
    if (!RemoteConfigService.instance.isWhatsNewEnabled) return false;
    if (!await OnboardingService.isOnboardingCompleted()) return false;
    return await lastSeenRelease() != releaseId;
  }

  /// Call once the screen is about to open. Saves first so a crash on the
  /// pages can never make them reappear on every launch.
  static Future<void> markShown() async {
    _shownThisLaunch = true;
    await markSeen();
  }

  @visibleForTesting
  static void resetForTest() => _shownThisLaunch = false;
}
