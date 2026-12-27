import 'dart:convert';
import 'dart:io';

import 'package:dummy/core/services/remote_config_service.dart';
import 'package:dummy/features/premium/data/brush_access.dart';
import 'package:dummy/features/premium/data/premium_cache_service.dart';
import 'package:dummy/features/premium/data/pro_feature_gate.dart';
import 'package:dummy/features/premium/data/store_region_service.dart';
import 'package:dummy/features/premium/data/timed_unlock_service.dart';
import 'package:dummy/features/templates/data/tutorial_access_service.dart';
import 'package:dummy/package_code/src/drawing_bar/brush_presets.dart';
import 'package:dummy/services/addHelper/ad_maniget.dart';
import 'package:flutter_test/flutter_test.dart';

/// FlipaClip-style brush tiers and the free layer limit (iOS free users,
/// never Russian users).
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final access = TutorialAccessService.instance;
  final unlocks = TimedUnlockService.instance;
  DateTime now = DateTime(2026, 12, 28, 12);

  setUp(() {
    now = DateTime(2026, 12, 28, 12);
    TimedUnlockService.clock = () => now;
    TutorialAccessService.debugPlatformLocksOverride = true; // act as iOS
    access.resetForTest();
    unlocks.resetForTest();
    StoreRegionService.instance.resetForTest();
    PremiumCacheService.setMemoryCacheForTest(false);
    AdManager.isProUser = false;
    RemoteConfigService.instance.setTestValues(
      isShowAds: false,
      brushStudioLockEnabled: true,
      brushTiersEnabled: true,
      layerLockEnabled: true,
    );
  });

  tearDown(() {
    TimedUnlockService.clock = DateTime.now;
    TimedUnlockService.debugDirectoryOverride = null;
    TutorialAccessService.debugPlatformLocksOverride = null;
    unlocks.resetForTest();
    StoreRegionService.instance.resetForTest();
    RemoteConfigService.instance.resetTestValues();
  });

  group('brush tiers', () {
    test('every listed brush exists and no brush is in two tiers', () {
      final Set<String> ids = kDefaultBrushPresets.map((p) => p.id).toSet();
      expect(ids.containsAll(BrushAccess.freeBrushes), isTrue);
      expect(ids.containsAll(BrushAccess.adBrushes), isTrue);
      expect(BrushAccess.freeBrushes.intersection(BrushAccess.adBrushes), isEmpty);
      // A real mix, like FlipaClip.
      final int pro = ids.where((id) => BrushAccess.tierOf(id) == BrushTier.pro).length;
      expect(BrushAccess.freeBrushes.length, greaterThanOrEqualTo(7));
      expect(pro, greaterThan(BrushAccess.adBrushes.length));
    });

    test('free brush: no lock; AD brush: ad; special brush: Pro', () {
      expect(ProFeatureGate.brushLock('pencil'), BrushLock.none);
      expect(ProFeatureGate.brushLock('spray'), BrushLock.ad);
      expect(ProFeatureGate.brushLock('galaxy'), BrushLock.pro);
      expect(ProFeatureGate.brushLock(null), BrushLock.none);
    });

    test('one ad unlocks every AD brush for 24 hours, not Pro brushes', () async {
      await unlocks.grant(TimedUnlock.adBrushes);
      expect(ProFeatureGate.brushLock('spray'), BrushLock.none);
      expect(ProFeatureGate.brushLock('pencil6B'), BrushLock.none);
      expect(ProFeatureGate.brushLock('galaxy'), BrushLock.pro);
      now = now.add(const Duration(hours: 23, minutes: 59));
      expect(ProFeatureGate.brushLock('spray'), BrushLock.none);
      now = now.add(const Duration(minutes: 2));
      expect(ProFeatureGate.brushLock('spray'), BrushLock.ad, reason: 'expired');
    });

    test('a clock moved backwards does not keep the unlock', () async {
      await unlocks.grant(TimedUnlock.adBrushes);
      now = now.subtract(const Duration(days: 1));
      expect(unlocks.isActive(TimedUnlock.adBrushes), isFalse);
    });

    test('never locked for Pro, Russian users, Android or with the lock off', () {
      access.resetForTest(isPro: true);
      expect(ProFeatureGate.brushLock('galaxy'), BrushLock.none);
      access.resetForTest();

      StoreRegionService.instance.resetForTest(storeCountry: 'RUS');
      expect(ProFeatureGate.brushLock('galaxy'), BrushLock.none);
      expect(ProFeatureGate.brushLock('spray'), BrushLock.none);
      StoreRegionService.instance.resetForTest();

      RemoteConfigService.instance.setTestValues(
        isRussian: true,
        brushStudioLockEnabled: true,
        brushTiersEnabled: true,
      );
      expect(ProFeatureGate.brushLock('galaxy'), BrushLock.none);

      RemoteConfigService.instance.setTestValues(
        brushStudioLockEnabled: false,
        brushTiersEnabled: true,
      );
      expect(ProFeatureGate.brushLock('galaxy'), BrushLock.none);

      RemoteConfigService.instance.setTestValues(
        brushStudioLockEnabled: true,
        brushTiersEnabled: true,
      );
      TutorialAccessService.debugPlatformLocksOverride = false;
      expect(ProFeatureGate.brushLock('galaxy'), BrushLock.none);
    });

    test('brush_tiers_enabled = false: every brush needs Pro (old rule)', () {
      RemoteConfigService.instance.setTestValues(
        brushStudioLockEnabled: true,
        brushTiersEnabled: false,
      );
      expect(ProFeatureGate.brushLock('pencil'), BrushLock.pro);
      expect(ProFeatureGate.brushLock('spray'), BrushLock.pro);
    });
  });

  group('layer limit', () {
    test('3 layers free, the 4th needs Pro or an ad', () {
      expect(ProFeatureGate.freeLayerLimit, 3);
      expect(ProFeatureGate.isLayerLocked(1), isFalse);
      expect(ProFeatureGate.isLayerLocked(2), isFalse);
      expect(ProFeatureGate.isLayerLocked(3), isTrue);
      expect(ProFeatureGate.isLayerLocked(8), isTrue);
    });

    test('an ad unlocks extra layers for 24 hours', () async {
      await unlocks.grant(TimedUnlock.extraLayers);
      expect(ProFeatureGate.isLayerLocked(5), isFalse);
      expect(unlocks.isActive(TimedUnlock.adBrushes), isFalse,
          reason: 'separate unlocks');
      now = now.add(const Duration(hours: 25));
      expect(ProFeatureGate.isLayerLocked(5), isTrue);
    });

    test('never for Pro, Russian users, Android, or with the lock off', () {
      access.resetForTest(isPro: true);
      expect(ProFeatureGate.isLayerLocked(9), isFalse);
      access.resetForTest();
      StoreRegionService.instance.resetForTest(storeCountry: 'RUS');
      expect(ProFeatureGate.isLayerLocked(9), isFalse);
      StoreRegionService.instance.resetForTest();
      RemoteConfigService.instance.setTestValues(layerLockEnabled: false);
      expect(ProFeatureGate.isLayerLocked(9), isFalse);
      RemoteConfigService.instance.setTestValues(layerLockEnabled: true);
      TutorialAccessService.debugPlatformLocksOverride = false;
      expect(ProFeatureGate.isLayerLocked(9), isFalse);
    });

    test('free_layer_limit from Remote Config', () {
      RemoteConfigService.instance.setTestValues(
        layerLockEnabled: true,
        freeLayerLimit: 5,
      );
      expect(ProFeatureGate.isLayerLocked(4), isFalse);
      expect(ProFeatureGate.isLayerLocked(5), isTrue);
    });
  });

  test('unlocks are saved and survive a restart', () async {
    final Directory dir = await Directory.systemTemp.createTemp('timed_unlock');
    TimedUnlockService.debugDirectoryOverride = dir;
    await unlocks.grant(TimedUnlock.adBrushes);
    final Map<String, dynamic> saved = jsonDecode(
        await File('${dir.path}/timed_unlocks.json').readAsString()) as Map<String, dynamic>;
    expect(saved.keys, contains('adBrushes'));

    unlocks.resetForTest(loaded: false); // like a fresh launch
    expect(unlocks.isActive(TimedUnlock.adBrushes), isFalse);
    await unlocks.load();
    expect(unlocks.isActive(TimedUnlock.adBrushes), isTrue);
    await dir.delete(recursive: true);
  });
}
