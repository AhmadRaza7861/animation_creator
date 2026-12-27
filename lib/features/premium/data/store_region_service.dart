import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

import '../../../core/services/remote_config_service.dart';
import '../../../core/utils/app_path_provider.dart';
import 'revenuecat_service.dart';

/// Decides whether the user should be treated as a Russian user for the
/// Pro / rewarded-ad flow (people who usually cannot pay on the App Store).
///
/// A user is Russian when EITHER:
/// 1. their Apple ID's App Store country (storefront) is Russia. Read from
///    the device, so it works offline and a VPN does not change it. The last
///    known value is saved so it is available instantly at the next launch.
/// 2. Firebase Remote Config `is_russian` is true (location-based; Firebase
///    keeps the last fetched value offline). Also lets you change the
///    behaviour remotely without an app update.
///
/// Only used for the locked-content flow. Yandex ads still follow
/// `is_russian` alone.
class StoreRegionService {
  StoreRegionService._();

  static final StoreRegionService instance = StoreRegionService._();

  static const String _fileName = 'store_region.json';

  /// App Store country codes treated as Russia. StoreKit uses ISO 3166-1
  /// alpha-3 ("RUS"); alpha-2 ("RU") is accepted too, to be safe.
  static const Set<String> russianStoreCountries = {'RUS', 'RU'};

  String? _storeCountry;
  Future<void>? _loadFuture;

  @visibleForTesting
  static Directory? debugDirectoryOverride;

  /// Last known App Store country code (e.g. "RUS", "USA"), or null if never
  /// read on this device yet.
  String? get storeCountry => _storeCountry;

  bool get isRussianStore {
    final String? country = _storeCountry;
    return country != null &&
        russianStoreCountries.contains(country.trim().toUpperCase());
  }

  /// Check 1 (App Store country) OR check 2 (Remote Config `is_russian`).
  bool get isRussianUser =>
      forceRussianForTesting ||
      isRussianStore ||
      RemoteConfigService.instance.isRussian;

  /// Test builds only: `--dart-define=CLIPAX_FORCE_RUSSIAN=true` treats this
  /// device as a Russian user for the locked-content flow (ads unchanged).
  /// Off in every normal build.
  static const bool forceRussianForTesting =
      bool.fromEnvironment('CLIPAX_FORCE_RUSSIAN');

  /// Loads the saved App Store country (no network). Safe to call many times.
  Future<void> load() => _loadFuture ??= _loadInternal();

  Future<void> _loadInternal() async {
    try {
      final File file = await _file();
      if (!await file.exists()) return;
      final Map<String, dynamic> data =
          jsonDecode(await file.readAsString()) as Map<String, dynamic>;
      final String? saved = data['store_country'] as String?;
      // A fresh value read during startup wins over the saved one.
      if (saved != null && saved.isNotEmpty && _storeCountry == null) {
        _storeCountry = saved;
      }
    } catch (e) {
      debugPrint('[StoreRegion] load failed: $e');
    }
  }

  /// Reads the current App Store country from the device and saves it.
  /// If the device cannot answer (rare), the saved value is kept.
  Future<void> refresh(
    RevenueCatService service, {
    bool assumeConfigured = false,
  }) async {
    await load();
    String? country;
    try {
      country = await service.getStoreCountry(assumeConfigured: assumeConfigured);
    } catch (e) {
      debugPrint('[StoreRegion] refresh failed: $e');
      return;
    }
    if (country == null || country.trim().isEmpty) return;
    final String normalized = country.trim().toUpperCase();
    if (normalized == _storeCountry) return;
    _storeCountry = normalized;
    debugPrint('[StoreRegion] App Store country: $normalized');
    await _save();
  }

  Future<void> _save() async {
    try {
      final File file = await _file();
      await file.writeAsString(jsonEncode({
        'store_country': _storeCountry,
        'updated_at': DateTime.now().toIso8601String(),
      }));
    } catch (e) {
      debugPrint('[StoreRegion] save failed: $e');
    }
  }

  Future<File> _file() async {
    final Directory dir = debugDirectoryOverride ??
        await AppPathProvider.getSafeDocumentsDirectory();
    return File('${dir.path}/$_fileName');
  }

  @visibleForTesting
  void resetForTest({String? storeCountry, bool loaded = true}) {
    _storeCountry = storeCountry;
    _loadFuture = loaded ? Future<void>.value() : null;
  }
}
