import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' show Color;

import 'package:flutter/foundation.dart';

import '../utils/app_path_provider.dart';

/// User colour swatches for the colour picker: colours the user saved and
/// the most recently applied colours. Colours keep their opacity (alpha).
///
/// Stored in its own file because the editor rewrites app_preferences.json
/// wholesale.
class ColorSwatchStore extends ChangeNotifier {
  ColorSwatchStore._();
  static final ColorSwatchStore instance = ColorSwatchStore._();

  static const String fileName = 'color_swatches.json';
  static const int maxSaved = 27; // + the "add" tile = 4 rows of 7
  static const int maxRecent = 7; // one row

  final List<Color> _saved = [];
  final List<Color> _recent = [];
  bool _loaded = false;
  Future<void>? _loading;
  Future<void> _writeChain = Future.value();

  List<Color> get saved => List.unmodifiable(_saved);
  List<Color> get recent => List.unmodifiable(_recent);
  bool get isLoaded => _loaded;

  Future<void> load() {
    if (_loaded) return Future.value();
    return _loading ??= _load();
  }

  Future<void> _load() async {
    try {
      final dir = await AppPathProvider.getSafeDocumentsDirectory();
      final file = File('${dir.path}/$fileName');
      if (await file.exists()) {
        final dynamic data = jsonDecode(await file.readAsString());
        if (data is Map) {
          _saved
            ..clear()
            ..addAll(_decode(data['saved'], maxSaved));
          _recent
            ..clear()
            ..addAll(_decode(data['recent'], maxRecent));
        }
      }
    } catch (e) {
      debugPrint('ColorSwatchStore load failed: $e');
    }
    _loaded = true;
    notifyListeners();
  }

  static List<Color> _decode(dynamic raw, int max) {
    if (raw is! List) return const [];
    return raw.whereType<int>().take(max).map((v) => Color(v)).toList();
  }

  static bool sameColor(Color a, Color b) => a.toARGB32() == b.toARGB32();

  bool isSaved(Color c) => _saved.any((s) => sameColor(s, c));

  /// Saves [color] at the front. Returns false if it was already saved.
  bool addSaved(Color color) {
    if (isSaved(color)) return false;
    _saved.insert(0, color);
    if (_saved.length > maxSaved) _saved.removeRange(maxSaved, _saved.length);
    _changed();
    return true;
  }

  void removeSaved(Color color) {
    _saved.removeWhere((s) => sameColor(s, color));
    _changed();
  }

  /// Records an applied colour; moves it to the front if already present.
  void addRecent(Color color) {
    _recent.removeWhere((s) => sameColor(s, color));
    _recent.insert(0, color);
    if (_recent.length > maxRecent) {
      _recent.removeRange(maxRecent, _recent.length);
    }
    _changed();
  }

  void _changed() {
    notifyListeners();
    final Map<String, dynamic> snapshot = {
      'saved': _saved.map((c) => c.toARGB32()).toList(),
      'recent': _recent.map((c) => c.toARGB32()).toList(),
    };
    // Serialise writes so an older snapshot never lands after a newer one.
    _writeChain = _writeChain.then((_) async {
      try {
        final dir = await AppPathProvider.getSafeDocumentsDirectory();
        await File('${dir.path}/$fileName').writeAsString(jsonEncode(snapshot));
      } catch (e) {
        debugPrint('ColorSwatchStore save failed: $e');
      }
    });
  }

  @visibleForTesting
  void resetForTest() {
    _saved.clear();
    _recent.clear();
    _loaded = true;
    _loading = null;
  }
}
