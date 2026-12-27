import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Files opened with "Open with Clipax" from other apps (Android).
///
/// MainActivity copies the opened file into the cache and hands over its
/// path: straight away via `onFile` while a handler is attached, otherwise
/// it is kept until [attach] collects it (cold start from a file).
class IncomingFileService {
  IncomingFileService._();

  static const MethodChannel _channel = MethodChannel('clipax/incoming_file');
  static void Function(String path)? _handler;

  static bool get _supported => !kIsWeb && Platform.isAndroid;

  /// Registers [handler] and delivers a file the app was launched with.
  static Future<void> attach(void Function(String path) handler) async {
    if (!_supported) return;
    _handler = handler;
    _channel.setMethodCallHandler((MethodCall call) async {
      if (call.method == 'onFile' && call.arguments is String) {
        _handler?.call(call.arguments as String);
      }
      return null;
    });
    try {
      final String? pending = await _channel.invokeMethod<String>('takePendingFile');
      if (pending != null && _handler == handler) handler(pending);
    } on MissingPluginException {
      // Older native side / other platform: nothing to deliver.
    } on PlatformException catch (e) {
      debugPrint('IncomingFileService: $e');
    }
  }

  static void detach(void Function(String path) handler) {
    if (!_supported || _handler != handler) return;
    _handler = null;
    _channel.setMethodCallHandler(null);
    _channel.invokeMethod<void>('stopListening').catchError((Object _) {});
  }

  /// Deletes the cache copy (its `clipax_incoming_*` folder).
  static Future<void> deleteCopy(String path) async {
    try {
      final Directory dir = File(path).parent;
      final String name = dir.uri.pathSegments.where((String s) => s.isNotEmpty).last;
      if (name.startsWith('clipax_incoming_') && await dir.exists()) {
        await dir.delete(recursive: true);
      }
    } catch (e) {
      debugPrint('IncomingFileService: could not delete $path: $e');
    }
  }
}
