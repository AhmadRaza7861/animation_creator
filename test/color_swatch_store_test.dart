import 'dart:ui';

import 'package:dummy/core/services/color_swatch_store.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final store = ColorSwatchStore.instance;

  setUp(store.resetForTest);

  test('saved colours: newest first, no duplicates, opacity kept', () {
    const red = Color(0xFFFF0000);
    const halfBlue = Color(0x800000FF);
    expect(store.addSaved(red), isTrue);
    expect(store.addSaved(halfBlue), isTrue);
    expect(store.addSaved(red), isFalse);
    expect(store.saved, [halfBlue, red]);
    // Same RGB with different opacity is a different swatch.
    expect(store.isSaved(const Color(0x80FF0000)), isFalse);
  });

  test('remove saved colour', () {
    store.addSaved(const Color(0xFF00FF00));
    store.removeSaved(const Color(0xFF00FF00));
    expect(store.saved, isEmpty);
  });

  test('saved list is capped', () {
    for (int i = 0; i < ColorSwatchStore.maxSaved + 5; i++) {
      store.addSaved(Color(0xFF000000 + i));
    }
    expect(store.saved.length, ColorSwatchStore.maxSaved);
    expect(store.saved.first, Color(0xFF000000 + ColorSwatchStore.maxSaved + 4));
  });

  test('recent colours move to front and are capped', () {
    for (int i = 0; i < 10; i++) {
      store.addRecent(Color(0xFF000000 + i));
    }
    expect(store.recent.length, ColorSwatchStore.maxRecent);
    store.addRecent(const Color(0xFF000005));
    expect(store.recent.first, const Color(0xFF000005));
    expect(store.recent.where((c) => c == const Color(0xFF000005)).length, 1);
  });
}
