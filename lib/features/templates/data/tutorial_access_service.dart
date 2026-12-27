import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

import '../../../core/services/remote_config_service.dart';
import '../../../core/utils/app_path_provider.dart';
import '../../premium/data/premium_cache_service.dart';
import '../domain/template_model.dart';
import 'tutorials_data.dart';

/// Decides which tutorials are locked behind Clipax Pro (iOS only).
///
/// Rules ("free to start, Pro to master"):
/// - Free: the first [freeBeginnerCount] Beginner tutorials only.
/// - Locked: every other tutorial, for non-Pro iOS users.
/// - A locked tutorial is opened for good by Pro, by watching a rewarded ad
///   (or when no ad is available), or if the user had already started it
///   before the lock existed (a saved project with the tutorial's name).
/// - Remote Config `tutorial_lock_enabled = false` turns every lock off.
///
/// Android is never locked.
class TutorialAccessService extends ChangeNotifier {
  TutorialAccessService._();

  static final TutorialAccessService instance = TutorialAccessService._();

  static const String _fileName = 'tutorial_unlocks.json';

  /// IDs that are free for everyone (computed once from the catalog order).
  static final Set<String> freeTutorialIds = _computeFreeIds();

  /// How many Beginner tutorials (in catalog order) stay free.
  static const int freeBeginnerCount = 2;

  static Set<String> _computeFreeIds() {
    return TutorialsData.definitions
        .where((def) => def.difficulty == TutorialDifficulty.beginner)
        .take(freeBeginnerCount)
        .map((def) => def.id)
        .toSet();
  }

  final Set<String> _unlockedIds = <String>{};
  bool _isPro = PremiumCacheService.cachedIsPro;
  Future<void>? _loadFuture;

  @visibleForTesting
  static bool? debugPlatformLocksOverride;

  /// Locks apply on iOS only.
  bool get platformLocks =>
      debugPlatformLocksOverride ??
      (forceLocksForTesting || (!kIsWeb && Platform.isIOS));

  /// Test builds only: `--dart-define=CLIPAX_FORCE_PRO_LOCKS=true` turns the
  /// iOS locks on for an Android test device. Off in every normal build.
  static const bool forceLocksForTesting =
      bool.fromEnvironment('CLIPAX_FORCE_PRO_LOCKS');

  bool get isPro => _isPro;

  /// Number of tutorials Pro unlocks (shown in the unlock sheet).
  int get lockedCatalogCount =>
      TutorialsData.definitions.length - freeTutorialIds.length;

  /// Keeps Pro status in sync (called from the app root when it changes).
  void setPro(bool isPro) {
    if (_isPro == isPro) return;
    _isPro = isPro;
    // May be called during a build: notify after it.
    scheduleMicrotask(notifyListeners);
  }

  bool isLocked(TemplateModel tutorial) => isLockedId(tutorial.id);

  bool isLockedId(String id) {
    if (!platformLocks || _isPro) return false;
    if (!RemoteConfigService.instance.isTutorialLockEnabled) return false;
    if (freeTutorialIds.contains(id)) return false;
    return !_unlockedIds.contains(id);
  }

  /// Loads the saved unlocks once. Safe to call many times.
  Future<void> load() => _loadFuture ??= _loadInternal();

  Future<void> _loadInternal() async {
    try {
      final File file = await _file();
      if (await file.exists()) {
        final Map<String, dynamic> data =
            jsonDecode(await file.readAsString()) as Map<String, dynamic>;
        final List<dynamic> ids = data['unlocked'] as List<dynamic>? ?? const [];
        _unlockedIds.addAll(ids.whereType<String>());
        notifyListeners();
      }
    } catch (e) {
      debugPrint('[TutorialAccess] load failed: $e');
    }
  }

  /// Permanently unlocks one tutorial (rewarded ad watched, or no ad).
  Future<void> unlock(String id) async {
    await load();
    if (!_unlockedIds.add(id)) return;
    notifyListeners();
    await _save();
  }

  /// Existing users keep tutorials they already started before the lock:
  /// a tutorial is saved as a project with the tutorial's name.
  Future<void> unlockStartedFromProjectTitles(Iterable<String> titles) async {
    await load();
    final Set<String> titleSet = titles.map((t) => t.trim()).toSet();
    bool changed = false;
    for (final def in TutorialsData.definitions) {
      if (freeTutorialIds.contains(def.id)) continue;
      if (titleSet.contains(def.name) && _unlockedIds.add(def.id)) {
        changed = true;
      }
    }
    if (changed) {
      notifyListeners();
      await _save();
    }
  }

  Future<void> _save() async {
    try {
      final File file = await _file();
      await file.writeAsString(jsonEncode({
        'unlocked': _unlockedIds.toList()..sort(),
        'updated_at': DateTime.now().toIso8601String(),
      }));
    } catch (e) {
      debugPrint('[TutorialAccess] save failed: $e');
    }
  }

  Future<File> _file() async {
    final dir = await AppPathProvider.getSafeDocumentsDirectory();
    return File('${dir.path}/$_fileName');
  }

  @visibleForTesting
  void resetForTest({bool isPro = false, Set<String> unlocked = const {}}) {
    _isPro = isPro;
    _unlockedIds
      ..clear()
      ..addAll(unlocked);
    _loadFuture = Future<void>.value();
  }
}
