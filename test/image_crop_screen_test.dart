import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:dummy/features/editor/presentation/screens/image_crop_screen.dart';

import 'package:dummy/core/localization/app_localizations.dart';
import 'package:dummy/core/utils/app_path_provider.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late File testImageFile;

  setUpAll(() async {
    // Generate a simple valid PNG test image
    final ui.PictureRecorder recorder = ui.PictureRecorder();
    final Canvas canvas = Canvas(recorder, const Rect.fromLTWH(0, 0, 200, 100));
    canvas.drawRect(const Rect.fromLTWH(0, 0, 200, 100), Paint()..color = Colors.blue);
    final ui.Picture picture = recorder.endRecording();
    final ui.Image image = await picture.toImage(200, 100);
    final ByteData? byteData = await image.toByteData(format: ui.ImageByteFormat.png);
    final Uint8List pngBytes = byteData!.buffer.asUint8List();

    final Directory tempDir = Directory.systemTemp;
    testImageFile = File('${tempDir.path}/test_crop_image.png');
    await testImageFile.writeAsBytes(pngBytes);
  });

  tearDownAll(() async {
    if (await testImageFile.exists()) {
      await testImageFile.delete();
    }
  });

  testWidgets('ImageCropScreen renders correctly with 16:9 aspect ratio badge and action buttons', (tester) async {
    await tester.runAsync(() async {
      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: const [
            AppLocalizations.delegate,
          ],
          supportedLocales: AppLocalizations.supportedLocales,
          home: ImageCropScreen(
            imageFile: testImageFile,
            targetAspectRatio: 16.0 / 9.0,
          ),
        ),
      );

      await Future.delayed(const Duration(milliseconds: 200));
      await tester.pump();
    });

    // Verify top bar elements
    expect(find.text('Image Import'), findsOneWidget);
    expect(find.text('16:9'), findsOneWidget);
    expect(find.byIcon(Icons.close_rounded), findsOneWidget);
    expect(find.byIcon(Icons.check_rounded), findsOneWidget);

    // Verify toolbar tool icons
    expect(find.byIcon(Icons.flip_rounded), findsNWidgets(2)); // Horizontal and Vertical
    expect(find.byIcon(Icons.rotate_left_rounded), findsOneWidget);
    expect(find.byIcon(Icons.rotate_right_rounded), findsOneWidget);
    expect(find.byIcon(Icons.restart_alt_rounded), findsOneWidget);
  });

  testWidgets('ImageCropScreen toolbar interactions trigger without errors', (tester) async {
    await tester.runAsync(() async {
      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: const [
            AppLocalizations.delegate,
          ],
          supportedLocales: AppLocalizations.supportedLocales,
          home: ImageCropScreen(
            imageFile: testImageFile,
            targetAspectRatio: 1.0,
          ),
        ),
      );

      await Future.delayed(const Duration(milliseconds: 200));
      await tester.pump();
    });

    // Tap Flip Horizontal
    await tester.tap(find.byTooltip('Flip H'));
    await tester.pump();

    // Tap Flip Vertical
    await tester.tap(find.byTooltip('Flip V'));
    await tester.pump();

    // Tap Rotate Right
    await tester.tap(find.byTooltip('Rotate Right'));
    await tester.pump();

    // Tap Rotate Left
    await tester.tap(find.byTooltip('Rotate Left'));
    await tester.pump();

    // Tap Fit / Cover Toggle
    await tester.tap(find.byTooltip('Fit Entire Image'));
    await tester.pump();

    // Tap Reset
    await tester.tap(find.byTooltip('Reset'));
    await tester.pump();

    // Verify screen is still active and stable
    expect(find.text('1:1'), findsOneWidget);
  });

  test('computeCropExportSize scales tall portrait crops proportionally within 2048px', () {
    expect(ImageCropScreen.computeCropExportSize(1.0), const Size(1920, 1920));
    expect(ImageCropScreen.computeCropExportSize(16.0 / 9.0), const Size(1920, 1080));
    expect(ImageCropScreen.computeCropExportSize(3.0 / 4.0), const Size(1536, 2048));
    expect(ImageCropScreen.computeCropExportSize(9.0 / 16.0), const Size(1152, 2048));
  });

  testWidgets('portrait 9:16 crop preserves bottom region without clipping at 2048px', (tester) async {
    final Directory tempDocs = Directory.systemTemp.createTempSync('crop_portrait_test');
    AppPathProvider.overrideDocumentsDirectory = tempDocs;
    addTearDown(() {
      AppPathProvider.overrideDocumentsDirectory = null;
      if (tempDocs.existsSync()) {
        tempDocs.deleteSync(recursive: true);
      }
    });

    final File portraitFile = File('${tempDocs.path}/portrait_src.png');
    String? croppedPath;
    late int outW;
    late int outH;
    late Uint8List px;

    await tester.runAsync(() async {
      // Create a tall 9:16 portrait image (360 x 640): top=red, middle=green, bottom=blue.
      final ui.PictureRecorder rec = ui.PictureRecorder();
      final Canvas c = Canvas(rec, const Rect.fromLTWH(0, 0, 360, 640));
      c.drawRect(const Rect.fromLTWH(0, 0, 360, 214), Paint()..color = const Color(0xFFFF0000));
      c.drawRect(const Rect.fromLTWH(0, 214, 360, 213), Paint()..color = const Color(0xFF00FF00));
      c.drawRect(const Rect.fromLTWH(0, 427, 360, 213), Paint()..color = const Color(0xFF0000FF));
      final ui.Picture pic = rec.endRecording();
      final ui.Image srcImg = await pic.toImage(360, 640);
      pic.dispose();
      final ByteData? srcBytes = await srcImg.toByteData(format: ui.ImageByteFormat.png);
      srcImg.dispose();
      await portraitFile.writeAsBytes(srcBytes!.buffer.asUint8List());
    });

    // Drive the UI OUTSIDE runAsync: pump()/pumpWidget() inside runAsync
    // deadlocks the test. Real async work (file read, image decode, PNG
    // encode, file write) is given time with short runAsync delays.
    Future<void> settleReal(bool Function() done, {int maxSteps = 150}) async {
      for (int i = 0; i < maxSteps && !done(); i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
        await tester.pump();
      }
    }

    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: const [AppLocalizations.delegate],
        supportedLocales: AppLocalizations.supportedLocales,
        home: Builder(
          builder: (BuildContext context) {
            return Scaffold(
              body: ElevatedButton(
                onPressed: () async {
                  croppedPath = await Navigator.push<String>(
                    context,
                    MaterialPageRoute(
                      builder: (_) => ImageCropScreen(
                        imageFile: portraitFile,
                        targetAspectRatio: 9.0 / 16.0,
                      ),
                    ),
                  );
                },
                child: const Text('Open'),
              ),
            );
          },
        ),
      ),
    );

    await tester.tap(find.text('Open'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400)); // route transition
    // Wait until the source image has loaded and the confirm button is shown.
    await settleReal(() => find.byIcon(Icons.check_rounded).evaluate().isNotEmpty);
    expect(find.byIcon(Icons.check_rounded), findsOneWidget);

    await tester.tap(find.byIcon(Icons.check_rounded));
    await tester.pump();
    await settleReal(() => croppedPath != null);
    expect(croppedPath, isNotNull, reason: 'crop must finish and return a file path');

    await tester.runAsync(() async {
      final Uint8List outBytes = File(croppedPath!).readAsBytesSync();
      final ui.Codec codec = await ui.instantiateImageCodec(outBytes);
      final ui.Image outImg = (await codec.getNextFrame()).image;
      codec.dispose();

      outW = outImg.width;
      outH = outImg.height;
      final ByteData? rgba = await outImg.toByteData(format: ui.ImageByteFormat.rawRgba);
      outImg.dispose();
      px = rgba!.buffer.asUint8List();
    });

    expect(outW, 1152);
    expect(outH, 2048);

    int pixelOffset(int x, int y) => (y * 1152 + x) * 4;
    // Top region (~y=200) must be red
    final int topOff = pixelOffset(576, 200);
    expect(px[topOff], greaterThan(220));
    expect(px[topOff + 2], lessThan(35));

    // Bottom region (~y=1900, near bottom edge of 2048) must be blue — NOT clipped/black/transparent!
    final int botOff = pixelOffset(576, 1900);
    expect(px[botOff + 2], greaterThan(220), reason: 'bottom blue band must be preserved');
    expect(px[botOff + 3], 255, reason: 'bottom alpha must be opaque');
  });
}

