import 'package:dummy/features/editor/presentation/controllers/editor_controller.dart';
import 'package:dummy/features/editor/presentation/screens/animation_preview_screen.dart';
import 'package:dummy/package_code/src/drawing_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Regression test for the background ANR: the preview playback timer must
/// stop while the app is backgrounded and resume afterwards.
void main() {
  testWidgets('preview playback pauses in background and resumes on return', (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 3.0;
    addTearDown(tester.view.reset);

    final List<DrawingController> canvases =
        List<DrawingController>.generate(5, (_) => DrawingController());

    await tester.pumpWidget(MaterialApp(
      home: AnimationPreviewScreen(
        canvases: canvases,
        aspectRatio: 9 / 16,
        globalBackground: CanvasBackground(),
        initialFps: 10, // 100 ms per frame
      ),
    ));
    await tester.pump();

    String frameLabel() {
      final Text t = tester
          .widgetList<Text>(find.byType(Text))
          .firstWhere((Text t) => (t.data ?? '').contains('/5'));
      return t.data!;
    }

    // Playing: the frame advances.
    final String before = frameLabel();
    await tester.pump(const Duration(milliseconds: 350));
    final String playing = frameLabel();
    expect(playing, isNot(before), reason: 'playback runs in foreground');

    // Backgrounded for 1.3 s (= 13 ticks at 10 fps; 13 % 5 != 0, so any
    // background ticking would show up as a different frame after resume).
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await tester.pump(const Duration(milliseconds: 1300));

    // Back to foreground: same frame as when we left (no background ticks)…
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    expect(frameLabel(), playing, reason: 'no playback ticks while backgrounded');

    // …and playback resumes.
    await tester.pump(const Duration(milliseconds: 350));
    expect(frameLabel(), isNot(playing), reason: 'playback resumes');

    // Leaving the screen cancels everything (no pending timers at test end).
    await tester.pumpWidget(const SizedBox());
    for (final c in canvases) {
      c.dispose();
    }
  });
}
