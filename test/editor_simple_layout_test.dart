import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:dummy/core/localization/app_localizations.dart';
import 'package:dummy/features/editor/presentation/controllers/editor_controller.dart';
import 'package:dummy/features/editor/presentation/controllers/editor_providers.dart';
import 'package:dummy/features/editor/presentation/screens/editor_screen.dart';
import 'package:dummy/features/editor/presentation/widgets/canvas_area.dart';
import 'package:dummy/features/editor/presentation/widgets/editor_view_layout.dart';
import 'package:dummy/features/editor/presentation/widgets/layer_panel.dart';
import 'package:dummy/features/editor/presentation/widgets/quick_slider.dart';
import 'package:dummy/package_code/paint_contents.dart';
import 'package:dummy/package_code/src/helper/board_view_math.dart';
import 'package:dummy/package_code/src/paint_contents/layer_data.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<EditorController> pumpEditor(
    WidgetTester tester, {
    Size size = const Size(360, 760),
    String locale = 'en',
    double textScale = 1.0,
  }) async {
    tester.view.devicePixelRatio = 1.0;
    tester.view.physicalSize = size;
    addTearDown(tester.view.reset);
    final ProviderContainer container = ProviderContainer();
    addTearDown(container.dispose);
    final EditorController controller = container.read(
      editorControllerProvider(null),
    );
    controller.activeCategory = 'Brush';
    controller.drawingController.activeBrushPresetId = null;
    controller.drawingController.setPaintContent(FreehandLine());
    controller.updateOnion(enabled: true);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          locale: Locale(locale),
          supportedLocales: <Locale>[Locale(locale)],
          localizationsDelegates: const <LocalizationsDelegate<dynamic>>[
            AppLocalizations.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: TextScaler.linear(textScale)),
            child: child!,
          ),
          home: const EditorScreen(projectId: null),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    return controller;
  }

  Finder bar(String id) => find.byKey(ValueKey<String>('bar_$id'));
  Finder tool(String id) => find.byKey(ValueKey<String>('tool_$id'));
  Future<void> settle(WidgetTester tester) async {
    for (int i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> finish(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 5));
  }

  Matrix4 view(WidgetTester tester) => tester
      .widget<CanvasArea>(find.byType(CanvasArea))
      .transformationController
      .value
      .clone();

  const List<String> allTools = <String>[
    'Brush', 'Erase', 'Paint', 'Smudge', 'Blur', 'Shapes', 'Text', //
    'Eyedropper', 'Select', 'Lasso', 'AutoBetween', 'Import',
  ];

  group('layout math', () {
    test('canvas size does not depend on hidden tools and fits both views', () {
      for (final Size box in const <Size>[
        Size(360, 700),
        Size(411, 800),
        Size(800, 1200),
      ]) {
        for (final double ratio in <double>[1, 9 / 16, 16 / 9, 3 / 4]) {
          // Same size the editor has always used (app bar 56, bars 152).
          expect(
            EditorViewLayout.designSize(box),
            Size(box.width, box.height - 56 - 152),
          );
          final Size canvas = EditorViewLayout.canvasSize(
            EditorViewLayout.designSize(box),
            ratio,
          );
          for (final bool hidden in <bool>[false, true]) {
            final Rect placed = MatrixUtils.transformRect(
              EditorViewLayout.homeView(box, ratio, toolsHidden: hidden),
              Alignment.center.inscribe(canvas, Offset.zero & box),
            );
            final Rect free = EditorViewLayout.visibleRect(
              box,
              toolsHidden: hidden,
            ).inflate(0.01);
            expect(free.contains(placed.topLeft), isTrue);
            expect(free.contains(placed.bottomRight), isTrue);
          }
        }
      }
    });
  });

  testWidgets('all 12 tools are in the sheet, named and without scrolling', (
    tester,
  ) async {
    await pumpEditor(tester);
    await tester.tap(bar('tools'));
    await settle(tester);
    for (final String id in allTools) {
      expect(tool(id), findsOneWidget, reason: id);
      final Rect r = tester.getRect(tool(id));
      expect(r.top >= 0 && r.bottom <= 760, isTrue, reason: id);
    }
    await finish(tester);
  });

  testWidgets('each drawing tool really becomes active', (tester) async {
    final EditorController c = await pumpEditor(tester);
    final Map<String, Type> expected = <String, Type>{
      'Erase': Eraser,
      'Paint': FillContent,
      'Smudge': SmudgeContent,
      'Blur': BlurContent,
      'Eyedropper': Eyedropper,
      'Select': EmptyContent,
      'Lasso': Lasso,
      'Brush': FreehandLine,
    };
    for (final MapEntry<String, Type> e in expected.entries) {
      await tester.tap(bar('tools'));
      await settle(tester);
      await tester.tap(tool(e.key));
      await settle(tester);
      expect(c.activeCategory, e.key);
      expect(c.drawingController.currentContent.runtimeType, e.value);
    }
    // Text, then back to the brush.
    await tester.tap(bar('tools'));
    await settle(tester);
    await tester.tap(tool('Text'));
    await settle(tester);
    expect(c.isTextToolSelected, isTrue);
    await tester.tap(bar('brush'));
    await settle(tester);
    expect(c.isTextToolSelected, isFalse);
    expect(c.activeCategory, 'Brush');
    await finish(tester);
  });

  testWidgets('colour and layers stay reachable in the shapes bar', (
    tester,
  ) async {
    final EditorController c = await pumpEditor(tester);
    await tester.tap(bar('tools'));
    await settle(tester);
    await tester.tap(tool('Shapes'));
    await settle(tester);
    expect(c.currentSubMenu, 'shapes');
    expect(bar('hide'), findsNothing);
    expect(bar('color'), findsOneWidget);
    await tester.tap(bar('layers'));
    await settle(tester);
    expect(c.showLayerPanel, isTrue);
    expect(find.byType(LayerPanel), findsOneWidget);
    await finish(tester);
  });

  testWidgets('tapping outside the tools sheet does not draw', (tester) async {
    final EditorController c = await pumpEditor(tester);
    await tester.tap(bar('tools'));
    await settle(tester);
    await tester.tapAt(const Offset(150, 200));
    await settle(tester);
    expect(tool('Lasso'), findsNothing);
    expect(c.drawingController.canUndo(), isFalse);
    await finish(tester);
  });

  testWidgets('swap goes to the eraser and back to the same brush', (
    tester,
  ) async {
    final EditorController c = await pumpEditor(tester);
    c.drawingController.activeBrushPresetId = 'pencil';
    c.drawingController.setPaintContent(SmoothLine());
    c.globalStrokeWidth = 12;
    await settle(tester);
    await tester.tap(bar('swap'));
    await settle(tester);
    expect(c.activeCategory, 'Erase');
    expect(c.drawingController.currentContent, isA<Eraser>());
    await tester.tap(bar('swap'));
    await settle(tester);
    expect(c.activeCategory, 'Brush');
    expect(c.drawingController.activeBrushPresetId, 'pencil');
    expect(c.drawingController.currentContent, isA<SmoothLine>());
    await finish(tester);
  });

  testWidgets('onion toggles with one tap; its settings open from Edit', (
    tester,
  ) async {
    final EditorController c = await pumpEditor(tester);
    await tester.tap(bar('onion'));
    await settle(tester);
    expect(c.isOnionEnabled, isFalse);
    // The message must not cover the button.
    await tester.tap(bar('onion'));
    await settle(tester);
    expect(c.isOnionEnabled, isTrue);
    await tester.tap(find.text('Edit'));
    await settle(tester);
    expect(find.text('Frames before'), findsOneWidget);
    await finish(tester);
  });

  testWidgets('hide and show 20 times changes nothing in the drawing', (
    tester,
  ) async {
    final EditorController c = await pumpEditor(tester);
    await tester.timedDragFrom(
      const Offset(120, 250),
      const Offset(80, 90),
      const Duration(milliseconds: 200),
    );
    await settle(tester);
    expect(c.drawingController.canUndo(), isTrue);
    final Size? board = c.drawingController.drawConfig.value.size;
    final int strokes = c.drawingController.getHistory.length;
    final Matrix4 before = view(tester);
    for (int i = 0; i < 20; i++) {
      await tester.tap(bar('hide'));
      await settle(tester);
      expect(c.drawingController.drawConfig.value.size, board);
    }
    expect(c.drawingController.getHistory.length, strokes);
    expect(EditorViewLayout.sameView(view(tester), before), isTrue);
    await finish(tester);
  });

  testWidgets(
    'a tall canvas gets bigger when hidden; a zoomed view stays put',
    (tester) async {
      final EditorController c = await pumpEditor(tester);
      c.aspectRatio = 9 / 16;
      await settle(tester);
      final Size? board = c.drawingController.drawConfig.value.size;
      final double normal = BoardViewMath.scaleOf(view(tester));
      await tester.tap(bar('hide'));
      await settle(tester);
      expect(BoardViewMath.scaleOf(view(tester)), greaterThan(normal * 1.2));
      expect(c.drawingController.drawConfig.value.size, board);
      await tester.tap(bar('hide'));
      await settle(tester);
      expect(BoardViewMath.scaleOf(view(tester)), closeTo(normal, 1e-6));

      final Matrix4 zoomed = Matrix4.identity()
        ..translateByDouble(-40, -60, 0, 1)
        ..scaleByDouble(2, 2, 1, 1);
      tester
          .widget<CanvasArea>(find.byType(CanvasArea))
          .transformationController
          .value = zoomed
          .clone();
      await tester.tap(bar('hide'));
      await settle(tester);
      expect(EditorViewLayout.sameView(view(tester), zoomed), isTrue);
      await finish(tester);
    },
  );

  testWidgets(
    'while hidden: drawing works, layers open, Back shows the tools',
    (tester) async {
      final EditorController c = await pumpEditor(tester);
      await tester.tap(bar('hide'));
      await settle(tester);
      expect(find.byType(QuickSlider), findsNothing);
      await tester.timedDragFrom(
        const Offset(120, 300),
        const Offset(80, 90),
        const Duration(milliseconds: 200),
      );
      await settle(tester);
      expect(c.drawingController.canUndo(), isTrue);
      await tester.tap(bar('layers'));
      await settle(tester);
      expect(find.byType(LayerPanel), findsOneWidget);
      await tester.tap(bar('layers'));
      await settle(tester);
      expect(find.byType(QuickSlider), findsNothing); // still hidden
      await tester.binding.handlePopRoute();
      await settle(tester);
      expect(find.byType(QuickSlider), findsNWidgets(2));
      expect(find.byType(EditorScreen), findsOneWidget);
      await finish(tester);
    },
  );

  testWidgets('sliders change size and opacity', (tester) async {
    final EditorController c = await pumpEditor(tester);
    await tester.drag(
      find.descendant(
        of: find.byKey(const ValueKey<String>('quick_size')),
        matching: find.byType(Slider),
      ),
      const Offset(40, 0),
    );
    await tester.pump();
    expect(c.globalStrokeWidth, greaterThan(20));
    expect(
      c.drawingController.drawConfig.value.strokeWidth,
      closeTo(c.globalStrokeWidth, 0.01),
    );
    await tester.drag(
      find.descendant(
        of: find.byKey(const ValueKey<String>('quick_opacity')),
        matching: find.byType(Slider),
      ),
      const Offset(-20, 0),
    );
    await tester.pump();
    expect(c.colorOpacity, lessThan(0.9));
    expect(
      c.drawingController.drawConfig.value.color.a,
      closeTo(c.colorOpacity, 0.01),
    );
    // Tapping a value opens its presets.
    await tester.tap(find.textContaining('px'));
    await settle(tester);
    await tester.tap(find.text('18'));
    await settle(tester);
    expect(c.globalStrokeWidth, 18);
    expect(c.drawingController.drawConfig.value.strokeWidth, 18);
    expect(find.text('18px'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await settle(tester);
    expect(find.text('30'), findsNothing);
    await tester.tap(find.text('${(c.colorOpacity * 100).round()}%'));
    await settle(tester);
    await tester.tap(find.text('50%'));
    await settle(tester);
    expect(c.colorOpacity, 0.5);
    expect(c.drawingController.drawConfig.value.color.a, closeTo(0.5, 0.01));
    await tester.binding.handlePopRoute();
    await settle(tester);
    // The stabilizer has its own named button, and nothing else in its popup.
    expect(find.text('Stabilizer'), findsOneWidget);
    final int sliders = find.byType(Slider).evaluate().length;
    await tester.tap(find.byKey(const ValueKey<String>('brush_options')));
    await settle(tester);
    expect(find.text('Smooths shaky lines'), findsOneWidget);
    expect(find.byType(Slider).evaluate().length, sliders + 1);
    expect(find.text('18'), findsNothing);
    expect(tester.getRect(find.text('Strong')).bottom, lessThan(760));
    // Back closes the popup first; it must not leave the editor.
    await tester.binding.handlePopRoute();
    await settle(tester);
    expect(find.text('Smooths shaky lines'), findsNothing);
    expect(bar('tools'), findsOneWidget);
    await finish(tester);
  });

  testWidgets('the layers panel never covers the bottom bar', (tester) async {
    final EditorController c = await pumpEditor(tester);
    for (int i = 0; i < 8; i++) {
      c.drawingController.layers.add(LayerData(id: 'l$i', name: 'Layer $i'));
    }
    c.layersPanelPosition = const Offset(90, 700);
    await tester.tap(bar('layers'));
    await settle(tester);
    expect(
      tester.getRect(find.byType(LayerPanel)).bottom,
      lessThanOrEqualTo(tester.getRect(bar('layers')).top),
    );
    await finish(tester);
  });

  for (final (String, Size, double) v in <(String, Size, double)>[
    ('de', const Size(360, 640), 1.3),
    ('ru', const Size(360, 640), 1.3),
    ('ar', const Size(360, 640), 1.3),
    ('vi', const Size(360, 640), 1.3),
    ('en', const Size(411, 820), 1.0),
    ('de', const Size(600, 960), 1.0),
    ('ru', const Size(1024, 1366), 1.0),
  ]) {
    testWidgets('no overflow: ${v.$1} ${v.$2} x${v.$3}', (tester) async {
      final EditorController c = await pumpEditor(
        tester,
        locale: v.$1,
        size: v.$2,
        textScale: v.$3,
      );
      await tester.tap(bar('tools'));
      await settle(tester);
      expect(tester.takeException(), isNull);
      await tester.tap(tool('Blur'));
      await settle(tester);
      // Zoomed, so the reset button is in the top bar too.
      tester
          .widget<CanvasArea>(find.byType(CanvasArea))
          .transformationController
          .value = Matrix4.diagonal3Values(
        2,
        2,
        1,
      );
      await settle(tester);
      expect(c.activeCategory, 'Blur');
      await tester.tap(bar('hide'));
      await settle(tester);
      expect(tester.takeException(), isNull);
      await finish(tester);
    });
  }
}
