import 'dart:typed_data';

import 'package:dummy/features/audio/domain/models/audio_clip.dart';
import 'package:dummy/features/audio/domain/models/audio_project_state.dart';
import 'package:dummy/features/audio/services/frame_audio_waveform.dart';
import 'package:dummy/features/editor/presentation/controllers/editor_controller.dart';
import 'package:dummy/features/editor/presentation/screens/animation_preview_screen.dart';
import 'package:dummy/features/editor/presentation/widgets/canvas_selector.dart';
import 'package:dummy/package_code/src/drawing_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

AudioProjectState songState({
  int startMs = 0,
  int durationMs = 2000,
  bool muted = false,
}) {
  final AudioProjectState s = AudioProjectState();
  s.addClip(
    AudioClip(
      id: 'song',
      title: 'Song',
      filePath: '/tmp/song.mp3',
      trackIndex: 0,
      startOffsetMs: startMs,
      durationMs: durationMs,
      isMuted: muted,
      waveformSamples: List<double>.filled(80, 0.8),
    ),
  );
  return s;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('FrameAudioWaveform', () {
    test('no audio -> null (timeline shows no strip)', () {
      expect(FrameAudioWaveform.compute(AudioProjectState(), 10, 12), isNull);
    });

    test('muted clip -> null', () {
      expect(FrameAudioWaveform.compute(songState(muted: true), 10, 12),
          isNull);
    });

    test('bars are filled only where the song plays', () {
      // 10 fps -> 100 ms per frame. Song from 300 ms to 800 ms.
      final Float32List w = FrameAudioWaveform.compute(
        songState(startMs: 300, durationMs: 500),
        10,
        10,
      )!;
      const int b = FrameAudioWaveform.barsPerFrame;
      expect(w.length, 10 * b);
      double frameMax(int f) =>
          w.sublist(f * b, f * b + b).reduce((x, y) => x > y ? x : y);
      expect(frameMax(0), 0, reason: 'silence before the song');
      expect(frameMax(2), 0);
      expect(frameMax(3), greaterThan(0));
      expect(frameMax(7), greaterThan(0));
      expect(frameMax(9), 0, reason: 'silence after the song');
    });

    test('memoized: same inputs return the same list', () {
      final AudioProjectState s = songState();
      final Float32List? a = FrameAudioWaveform.forProject(s, 24, 12);
      final Float32List? b = FrameAudioWaveform.forProject(s, 24, 12);
      expect(identical(a, b), isTrue);
      final Float32List? c = FrameAudioWaveform.forProject(s, 24, 6);
      expect(identical(a, c), isFalse, reason: 'fps change recomputes');
    });
  });

  group('FrameWaveformPainter', () {
    test('repaints only when its inputs change', () {
      final Float32List w = Float32List(10);
      final FrameWaveformPainter p = FrameWaveformPainter(
        waveform: w,
        frameIndex: 1,
        isSelected: false,
      );
      expect(
        p.shouldRepaint(
          FrameWaveformPainter(waveform: w, frameIndex: 1, isSelected: false),
        ),
        isFalse,
      );
      expect(
        p.shouldRepaint(
          FrameWaveformPainter(waveform: w, frameIndex: 1, isSelected: true),
        ),
        isTrue,
      );
    });
  });

  group('AnimationPreviewScreen sound', () {
    late List<MethodCall> calls;

    setUp(() {
      calls = <MethodCall>[];
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(
        const MethodChannel('xyz.luan/audioplayers.global'),
        (MethodCall call) async => 1,
      );
      messenger.setMockMethodCallHandler(
        const MethodChannel('xyz.luan/audioplayers'),
        (MethodCall call) async {
          calls.add(call);
          return 1;
        },
      );
    });

    Future<List<DrawingController>> pumpPreview(
      WidgetTester tester, {
      AudioProjectState? audio,
      bool muted = false,
      ValueChanged<bool>? onMuted,
    }) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 3.0;
      addTearDown(tester.view.reset);
      final List<DrawingController> canvases =
          List<DrawingController>.generate(5, (_) => DrawingController());
      await tester.pumpWidget(
        MaterialApp(
          home: AnimationPreviewScreen(
            canvases: canvases,
            aspectRatio: 9 / 16,
            globalBackground: CanvasBackground(),
            initialFps: 10,
            audioState: audio,
            initialAudioMuted: muted,
            onAudioMutedChanged: onMuted,
          ),
        ),
      );
      await tester.pump();
      return canvases;
    }

    Future<void> close(
      WidgetTester tester,
      List<DrawingController> canvases,
    ) async {
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(milliseconds: 100));
      for (final DrawingController c in canvases) {
        c.dispose();
      }
    }

    testWidgets('project without audio: no sound button, frames still play',
        (WidgetTester tester) async {
      final canvases = await pumpPreview(tester);
      expect(find.byKey(const ValueKey('preview_sound_toggle')), findsNothing);
      await tester.pump(const Duration(milliseconds: 350));
      await close(tester, canvases);
    });

    testWidgets('project with audio: plays sound and can be muted',
        (WidgetTester tester) async {
      bool? mutedReported;
      final canvases = await pumpPreview(
        tester,
        audio: songState(durationMs: 400),
        onMuted: (bool m) => mutedReported = m,
      );
      await tester.pump(const Duration(milliseconds: 100));

      expect(find.byKey(const ValueKey('preview_sound_toggle')), findsOneWidget);
      expect(find.byIcon(Icons.volume_up_rounded), findsOneWidget);
      expect(
        calls.any((MethodCall c) =>
            c.method == 'setSourceDeviceFile' ||
            c.method == 'setSourceUrl' ||
            c.method == 'resume'),
        isTrue,
        reason: 'audio player was asked to play the song',
      );

      // Mute: callback fires, icon flips, frames keep playing via the timer.
      await tester.tap(find.byKey(const ValueKey('preview_sound_toggle')));
      await tester.pump();
      expect(mutedReported, isTrue);
      expect(find.byIcon(Icons.volume_off_rounded), findsOneWidget);

      String frameLabel() => tester
          .widgetList<Text>(find.byType(Text))
          .firstWhere((Text t) => (t.data ?? '').contains('/5'))
          .data!;
      final String before = frameLabel();
      await tester.pump(const Duration(milliseconds: 350));
      expect(frameLabel(), isNot(before), reason: 'muted preview still plays');

      // Unmute again.
      await tester.tap(find.byKey(const ValueKey('preview_sound_toggle')));
      await tester.pump();
      expect(mutedReported, isFalse);
      expect(find.byIcon(Icons.volume_up_rounded), findsOneWidget);

      await close(tester, canvases);
    });

    testWidgets('starts muted when the project saved it muted',
        (WidgetTester tester) async {
      final canvases = await pumpPreview(
        tester,
        audio: songState(),
        muted: true,
      );
      expect(find.byIcon(Icons.volume_off_rounded), findsOneWidget);
      await close(tester, canvases);
    });
  });
}
