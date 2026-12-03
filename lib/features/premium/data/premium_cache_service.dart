import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import '../../../core/utils/app_path_provider.dart';

/// Persists a fast local cache of the user's Pro entitlement state so startup
/// UI and ad gating reflect Clipax Pro immediately before network sync finishes.
class PremiumCacheService {
  PremiumCacheService._();

  static const String _fileName = 'clipax_pro_status.json';
  static bool _cachedIsPro = false;

  static bool get cachedIsPro => _cachedIsPro;

  static Future<bool> loadCachedIsPro() async {
    try {
      final dir = await AppPathProvider.getSafeDocumentsDirectory();
      final file = File('${dir.path}/$_fileName');
      if (await file.exists()) {
        final raw = await file.readAsString();
        final decoded = jsonDecode(raw) as Map<String, dynamic>;
        _cachedIsPro = decoded['is_pro'] as bool? ?? false;
        return _cachedIsPro;
      }
    } catch (e) {
      debugPrint('[PremiumCache] loadCachedIsPro error: $e');
    }
    return _cachedIsPro;
  }

  static Future<void> saveIsPro(bool isPro) async {
    _cachedIsPro = isPro;
    try {
      final dir = await AppPathProvider.getSafeDocumentsDirectory();
      final file = File('${dir.path}/$_fileName');
      await file.writeAsString(
        jsonEncode({
          'is_pro': isPro,
          'updated_at': DateTime.now().toIso8601String(),
        }),
      );
    } catch (e) {
      debugPrint('[PremiumCache] saveIsPro error: $e');
    }
  }

  @visibleForTesting
  static void setMemoryCacheForTest(bool isPro) {
    _cachedIsPro = isPro;
  }
}
