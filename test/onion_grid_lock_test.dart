import 'package:dummy/core/services/remote_config_service.dart';
import 'package:dummy/features/editor/presentation/controllers/editor_controller.dart';
import 'package:dummy/features/premium/data/premium_cache_service.dart';
import 'package:dummy/features/premium/data/pro_feature_gate.dart';
import 'package:dummy/features/premium/data/store_region_service.dart';
import 'package:dummy/features/projects/data/project_repository.dart';
import 'package:dummy/features/templates/data/tutorial_access_service.dart';
import 'package:flutter_test/flutter_test.dart';

/// FlipaClip-style onion skin lock: on/off is free, every other onion
/// setting needs Pro (free iOS users only, never Pro or Russian users).
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final access = TutorialAccessService.instance;

  setUp(() {
    TutorialAccessService.debugPlatformLocksOverride = true; // act as iOS
    access.resetForTest();
    StoreRegionService.instance.resetForTest(storeCountry: 'USA');
    PremiumCacheService.setMemoryCacheForTest(false);
    RemoteConfigService.instance.setTestValues(isShowAds: false);
  });

  tearDown(() {
    TutorialAccessService.debugPlatformLocksOverride = null;
    access.resetForTest();
    StoreRegionService.instance.resetForTest();
    RemoteConfigService.instance.resetTestValues();
  });

  group('ProFeatureGate.isOnionSettingsLocked', () {
    test('locked for free iOS users', () {
      expect(ProFeatureGate.isOnionSettingsLocked, isTrue);
    });
    test('never for Pro users', () {
      access.resetForTest(isPro: true);
      expect(ProFeatureGate.isOnionSettingsLocked, isFalse);
    });
    test('never for Russian users', () {
      StoreRegionService.instance.resetForTest(storeCountry: 'RUS');
      expect(ProFeatureGate.isOnionSettingsLocked, isFalse);
    });
    test('never on Android', () {
      TutorialAccessService.debugPlatformLocksOverride = false;
      expect(ProFeatureGate.isOnionSettingsLocked, isFalse);
    });
    test('off when Remote Config onion_lock_enabled = false', () {
      RemoteConfigService.instance.setTestValues(onionLockEnabled: false);
      expect(ProFeatureGate.isOnionSettingsLocked, isFalse);
    });
  });

  test('locked: canvas uses free defaults, saved values come back with Pro',
      () {
    TutorialAccessService.debugPlatformLocksOverride = false; // unlocked
    final c = EditorController(repository: ProjectRepository());
    c.updateOnion(
      enabled: true,
      colorMode: true,
      loop: true,
      before: 4,
      after: 3,
      opacity: 0.8,
      skip: 2,
    );
    expect(c.onionBefore, 4);

    TutorialAccessService.debugPlatformLocksOverride = true; // free iOS
    expect(c.isOnionEnabled, isTrue, reason: 'on/off stays free');
    expect(c.onionColorMode, isFalse);
    expect(c.onionLoop, isFalse);
    expect(c.onionBefore, 1);
    expect(c.onionAfter, 0);
    expect(c.onionOpacity, 0.4);
    expect(c.onionSkip, 0);

    access.resetForTest(isPro: true);
    expect(c.onionColorMode, isTrue);
    expect(c.onionLoop, isTrue);
    expect(c.onionBefore, 4);
    expect(c.onionAfter, 3);
    expect(c.onionOpacity, closeTo(0.8, 1e-9));
    expect(c.onionSkip, 2);

    // Put the shared onion defaults back for other tests.
    c.updateOnion(
      colorMode: false,
      loop: false,
      before: 1,
      after: 0,
      opacity: 0.4,
      skip: 0,
    );
  });

  group('ProFeatureGate.isGridSettingsLocked', () {
    test('locked for free iOS users only', () {
      expect(ProFeatureGate.isGridSettingsLocked, isTrue);
      access.resetForTest(isPro: true);
      expect(ProFeatureGate.isGridSettingsLocked, isFalse);
      access.resetForTest();
      StoreRegionService.instance.resetForTest(storeCountry: 'RUS');
      expect(ProFeatureGate.isGridSettingsLocked, isFalse);
      StoreRegionService.instance.resetForTest(storeCountry: 'USA');
      TutorialAccessService.debugPlatformLocksOverride = false;
      expect(ProFeatureGate.isGridSettingsLocked, isFalse);
      TutorialAccessService.debugPlatformLocksOverride = true;
      RemoteConfigService.instance.setTestValues(gridLockEnabled: false);
      expect(ProFeatureGate.isGridSettingsLocked, isFalse);
    });
  });

  test('grid locked: free defaults, saved values come back with Pro', () {
    TutorialAccessService.debugPlatformLocksOverride = false;
    final c = EditorController(repository: ProjectRepository());
    c.updateGrid(enabled: true, opacity: 0.7, vertical: 40, horizontal: 120);

    TutorialAccessService.debugPlatformLocksOverride = true;
    expect(c.isGridEnabled, isTrue, reason: 'on/off stays free');
    expect(c.gridOpacity, 0.25);
    expect(c.gridVerticalSpacing, 80.0);
    expect(c.gridHorizontalSpacing, 80.0);

    access.resetForTest(isPro: true);
    expect(c.gridOpacity, closeTo(0.7, 1e-9));
    expect(c.gridVerticalSpacing, 40.0);
    expect(c.gridHorizontalSpacing, 120.0);

    c.updateGrid(enabled: false, opacity: 0.25, vertical: 80, horizontal: 80);
  });
}
