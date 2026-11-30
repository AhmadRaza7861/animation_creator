import 'package:dummy/core/localization/app_localizations.dart';
import 'package:dummy/core/widgets/color_picker_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Regression (found on a Samsung A10): tapping the blue preset #1E88E5
/// produced violet #541EE5, and reopening the picker drifted further.
/// Cause: the HCT hue was used as an HSV hue.
void main() {
  const List<Color> presets = <Color>[
    Color(0xFF1E88E5), // the blue that came out violet
    Color(0xFFFF9800),
    Color(0xFFE53935),
    Color(0xFF43A047),
    Color(0xFF8E24AA),
    Color(0xFF000000),
    Color(0xFFFFFFFF),
    Color(0xFF757575),
  ];

  Future<Color?> applyWithoutChanges(WidgetTester tester, Color initial) async {
    Color? result;
    // Open the picker on top of a base screen, like the app does (Apply pops).
    await tester.pumpWidget(MaterialApp(
      localizationsDelegates: const [AppLocalizations.delegate],
      supportedLocales: AppLocalizations.supportedLocales,
      home: Builder(
        builder: (BuildContext ctx) => TextButton(
          onPressed: () => Navigator.push(
            ctx,
            MaterialPageRoute<void>(
              builder: (_) => ColorPickerScreen(
                initialColor: initial,
                initialOpacity: 1.0,
                onColorChanged: (Color c, double o) => result = c,
              ),
            ),
          ),
          child: const Text('open'),
        ),
      ),
    ));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Apply Color'));
    await tester.pumpAndSettle();
    return result;
  }

  testWidgets('opening + applying never changes the colour (no drift)', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    for (final Color c in presets) {
      Color current = c;
      for (int reopen = 0; reopen < 5; reopen++) {
        current = (await applyWithoutChanges(tester, current))!;
      }
      expect(current.toARGB32(), c.toARGB32(),
          reason: 'colour drifted after 5 open/apply cycles: '
              '${c.toARGB32().toRadixString(16)} → ${current.toARGB32().toRadixString(16)}');
    }
  });

  testWidgets('tapping a preset applies exactly that colour', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    Color? result;
    await tester.pumpWidget(MaterialApp(
      localizationsDelegates: const [AppLocalizations.delegate],
      supportedLocales: AppLocalizations.supportedLocales,
      home: ColorPickerScreen(
        initialColor: Colors.black,
        initialOpacity: 1.0,
        onColorChanged: (Color c, double o) => result = c,
      ),
    ));
    await tester.pumpAndSettle();

    // The preset grid: find the swatch whose decoration colour is the blue.
    final Finder blue = find.byWidgetPredicate((Widget w) =>
        w is Container &&
        w.decoration is BoxDecoration &&
        (w.decoration! as BoxDecoration).color?.toARGB32() == 0xFF1E88E5);
    expect(blue, findsWidgets);
    await tester.ensureVisible(blue.first);
    await tester.tap(blue.first);
    await tester.pumpAndSettle();
    expect(find.text('#FF1E88E5'), findsOneWidget, reason: 'hex field shows the preset');

    await tester.tap(find.text('Apply Color'));
    await tester.pumpAndSettle();
    expect(result!.toARGB32(), 0xFF1E88E5);
  });
}
