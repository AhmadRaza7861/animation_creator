import 'dart:io';

import 'package:dummy/core/services/remote_config_service.dart';
import 'package:dummy/features/premium/presentation/providers/premium_provider.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:purchases_flutter/purchases_flutter.dart';
import 'package:dummy/features/premium/data/revenuecat_service.dart';
import 'package:dummy/features/premium/data/store_region_service.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// Russian-user check = App Store country is Russia OR Remote Config
/// `is_russian`. The App Store country is saved so it works offline.
class _FakeStoreService extends RevenueCatService {
  String? country;
  bool throws = false;
  int calls = 0;
  _FakeStoreService(this.country);

  @override
  bool get isSupportedPlatform => true;

  @override
  Future<String?> getStoreCountry({bool assumeConfigured = false}) async {
    calls++;
    if (throws) throw PlatformException(code: 'store');
    return country;
  }
}

/// Full RevenueCat fake for the app-start path (PremiumNotifier.initialize).
class _StartupService extends _FakeStoreService {
  _StartupService(super.country);

  @override
  Future<bool> configure() async => true;

  @override
  Future<CustomerInfo> getCustomerInfo() async => const CustomerInfo(
        EntitlementInfos({}, {}),
        {},
        [],
        [],
        [],
        '2026-01-01T00:00:00Z',
        'user',
        {},
        '2026-01-01T00:00:00Z',
      );

  @override
  Future<Offerings> getOfferings() async => const Offerings({});

  @override
  void addCustomerInfoUpdateListener(CustomerInfoUpdateListener listener) {}

  @override
  void removeCustomerInfoUpdateListener(CustomerInfoUpdateListener listener) {}
}

/// Real lookup on a "supported" platform but without the native plugin (as in
/// tests): must return null, never throw.
class _NoPluginService extends RevenueCatService {
  @override
  bool get isSupportedPlatform => true;

  @override
  Future<bool> configure() async => true;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final region = StoreRegionService.instance;
  late Directory dir;

  setUp(() {
    dir = Directory.systemTemp.createTempSync('store_region_test');
    StoreRegionService.debugDirectoryOverride = dir;
    region.resetForTest();
    RemoteConfigService.instance.setTestValues(isRussian: false);
  });

  tearDown(() {
    StoreRegionService.debugDirectoryOverride = null;
    region.resetForTest();
    RemoteConfigService.instance.resetTestValues();
    dir.deleteSync(recursive: true);
  });

  group('isRussianUser = App Store country Russia OR is_russian', () {
    final cases = <(String?, bool, bool, String)>[
      ('RUS', true, true, 'in Russia, Russian Apple ID'),
      ('RUS', false, true, 'Russian Apple ID on a VPN (Firebase sees another country)'),
      ('USA', true, true, 'tourist in Russia (Firebase location says Russia)'),
      ('USA', false, false, 'normal US user'),
      ('PAK', false, false, 'normal Pakistan user'),
      (null, true, true, 'country unknown, Firebase says Russia'),
      (null, false, false, 'country unknown, Firebase says no'),
      ('RU', false, true, 'alpha-2 code accepted'),
      ('rus', false, true, 'lowercase accepted'),
    ];
    for (final (country, rcRussian, expected, label) in cases) {
      test(label, () {
        region.resetForTest(storeCountry: country);
        RemoteConfigService.instance.setTestValues(isRussian: rcRussian);
        expect(region.isRussianUser, expected);
      });
    }
  });

  test('refresh reads the App Store country and saves it for offline use', () async {
    await region.refresh(_FakeStoreService('rus'));
    expect(region.storeCountry, 'RUS');
    expect(region.isRussianStore, isTrue);

    // Next launch, offline: nothing fetched yet, saved value is used.
    region.resetForTest(loaded: false);
    expect(region.isRussianStore, isFalse);
    await region.load();
    expect(region.storeCountry, 'RUS');
    expect(region.isRussianUser, isTrue);
  });

  test('device cannot answer (null) keeps the saved country', () async {
    await region.refresh(_FakeStoreService('RUS'));
    await region.refresh(_FakeStoreService(null));
    expect(region.storeCountry, 'RUS');
  });

  test('a failing lookup keeps the saved country and does not throw', () async {
    await region.refresh(_FakeStoreService('RUS'));
    await region.refresh(_FakeStoreService('USA')..throws = true);
    expect(region.storeCountry, 'RUS');
  });

  test('Apple ID changed to another country updates the saved value', () async {
    await region.refresh(_FakeStoreService('RUS'));
    await region.refresh(_FakeStoreService('DEU'));
    expect(region.isRussianStore, isFalse);
    region.resetForTest(loaded: false);
    await region.load();
    expect(region.storeCountry, 'DEU');
  });

  test('a fresh value read during startup is not overwritten by an older save', () async {
    await region.refresh(_FakeStoreService('RUS'));
    region.resetForTest(storeCountry: 'USA', loaded: false); // fresh read first
    await region.load();
    expect(region.storeCountry, 'USA');
  });

  test('corrupt saved file is ignored safely', () async {
    File('${dir.path}/store_region.json').writeAsStringSync('{not json');
    region.resetForTest(loaded: false);
    await region.load();
    expect(region.storeCountry, isNull);
    expect(region.isRussianUser, isFalse);
  });

  test('app start (premium setup) refreshes and saves the App Store country', () async {
    final service = _StartupService('RUS');
    final container = ProviderContainer(
      overrides: [revenueCatServiceProvider.overrideWithValue(service)],
    );
    addTearDown(container.dispose);

    await container.read(premiumProvider.notifier).initialize();
    for (int i = 0; i < 50 && region.storeCountry == null; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 20));
    }
    expect(service.calls, 1);
    expect(region.storeCountry, 'RUS');
    expect(region.isRussianUser, isTrue);
    expect(File('${dir.path}/store_region.json').existsSync(), isTrue);
  });

  test('real lookup never throws without the native plugin', () async {
    expect(await _NoPluginService().getStoreCountry(), isNull);
    expect(await RevenueCatService().getStoreCountry(), isNull); // not iOS
  });
}
