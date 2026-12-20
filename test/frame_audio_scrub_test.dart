import 'dart:ui' as ui;

import 'package:dummy/features/audio/domain/models/audio_clip.dart';
import 'package:dummy/features/audio/domain/models/audio_project_state.dart';
import 'package:dummy/features/audio/services/audio_playback_service.dart';
import 'package:dummy/features/audio/services/frame_audio_scrubber.dart';
import 'package:flutter/services.dart';
import 'package:dummy/features/editor/presentation/widgets/canvas_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

AudioProjectState songState({bool muted = false, double volume = 1.0}) {
  final AudioProjectState s = AudioProjectState();
  s.addClip(
    AudioClip(
      id: 'song',
      title: 'Song',
      filePath: '/tmp/song.mp3',
      trackIndex: 0,
      startOffsetMs: 0,
      durationMs: 10000,
      isMuted: muted,
      volume: volume,
      waveformSamples: List<double>.filled(80, 0.8),
    ),
  );
  return s;
}

class FakeScrubService extends AudioPlaybackService {
  final List<String> calls = <String>[];
  @override
  Future<void> prepareScrub(AudioProjectState state) async => calls.add('prepare');
  @override
  Future<void> scrubAt(int posMs, AudioProjectState state) async =>
      calls.add('scrub:$posMs');
  @override
  Future<void> stopScrub() async => calls.add('stop');
  @override
  Future<void> stopAll() async => calls.add('stopAll');
  @override
  void dispose() => calls.add('dispose');
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('FrameAudioScrubber', () {
    test('detects audible audio', () {
      expect(FrameAudioScrubber.hasAudibleAudio(AudioProjectState()), isFalse);
      expect(FrameAudioScrubber.hasAudibleAudio(songState(muted: true)),
          isFalse);
      expect(FrameAudioScrubber.hasAudibleAudio(songState(volume: 0)), isFalse);
      expect(FrameAudioScrubber.hasAudibleAudio(songState()), isTrue);
    });

    test('frame position maps to timeline ms', () {
      expect(FrameAudioScrubber.positionMsFor(0, 14), 0);
      expect(FrameAudioScrubber.positionMsFor(7, 14), 500);
      expect(FrameAudioScrubber.positionMsFor(3.5, 14), 250);
      expect(FrameAudioScrubber.positionMsFor(12, 0), 1000); // fps fallback 12
    });

    test('silent or muted projects never create audio players', () {
      final s = FrameAudioScrubber.instance;
      s.release();
      s.scrubToFrame(
          state: AudioProjectState(), framePosition: 3, fps: 12, muted: false);
      expect(s.hasService, isFalse);
      s.scrubToFrame(state: songState(), framePosition: 3, fps: 12, muted: true);
      expect(s.hasService, isFalse);
      s.end(); // no-op, must not throw
      s.release();
    });
  });

  group('Frame strip reports scrub positions', () {
    testWidgets('finger scrolling reports positions, then end', (tester) async {
      const int frameCount = 40;
      final positions = <double>[];
      int ends = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SizedBox(
              height: 80,
              width: 400,
              child: CanvasSelector(
                thumbnails: List<ui.Image?>.filled(frameCount, null),
                currentIndex: 0,
                onSelect: (_) {},
                onAdd: () {},
                onOpenGallery: () {},
                onOpenFrames: () {},
                onImportVideo: () {},
                onPlay: () {},
                onFrameAction: (_, _) {},
                canvasKeys:
                    List.generate(frameCount, (i) => ValueKey('canvas_$i')),
                onReorder: (_, _) {},
                onScrubAudio: positions.add,
                onScrubAudioEnd: () => ends++,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(positions, isEmpty, reason: 'no sound until the user scrolls');

      await tester.timedDrag(
        find.byType(ReorderableListView),
        const Offset(-300, 0),
        const Duration(milliseconds: 600),
      );
      await tester.pumpAndSettle();

      expect(positions, isNotEmpty);
      expect(positions.last, greaterThan(positions.first));
      expect(positions.every((p) => p >= 0 && p <= frameCount - 1), isTrue);
      expect(ends, greaterThanOrEqualTo(1));
      await tester.pump(const Duration(seconds: 3));
    });
  });

  group('FrameAudioScrubber timing', () {
    late FakeScrubService fake;
    setUp(() {
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      for (final ch in ['xyz.luan/audioplayers.global', 'xyz.luan/audioplayers']) {
        messenger.setMockMethodCallHandler(MethodChannel(ch), (_) async => null);
      }
      FrameAudioScrubber.instance.release();
      fake = FakeScrubService();
      FrameAudioScrubber.serviceFactory = () => fake;
    });
    tearDown(() {
      FrameAudioScrubber.instance.release();
      FrameAudioScrubber.serviceFactory = AudioPlaybackService.new;
    });

    testWidgets('touch prepares, scroll scrubs, end is soft (160 ms)',
        (tester) async {
      final s = FrameAudioScrubber.instance;
      final st = songState();
      s.prepare(state: st, muted: false);
      s.scrubToFrame(state: st, framePosition: 7, fps: 14, muted: false);
      s.end();
      await tester.pump(const Duration(milliseconds: 100));
      expect(fake.calls, ['prepare', 'scrub:500'], reason: 'not cut yet');
      await tester.pump(const Duration(milliseconds: 100));
      expect(fake.calls.last, 'stop');
    });

    testWidgets('scrolling again right after end keeps playing', (tester) async {
      final s = FrameAudioScrubber.instance;
      final st = songState();
      s.scrubToFrame(state: st, framePosition: 1, fps: 10, muted: false);
      s.end();
      await tester.pump(const Duration(milliseconds: 80));
      s.scrubToFrame(state: st, framePosition: 2, fps: 10, muted: false);
      await tester.pump(const Duration(milliseconds: 300));
      expect(fake.calls, ['scrub:100', 'scrub:200']);
    });

    testWidgets('stopNow silences immediately; release frees players',
        (tester) async {
      final s = FrameAudioScrubber.instance;
      s.scrubToFrame(state: songState(), framePosition: 1, fps: 10, muted: false);
      s.stopNow();
      expect(fake.calls, ['scrub:100', 'stop']);
      s.release();
      await tester.pump();
      expect(fake.calls.sublist(2), ['stopAll', 'dispose']);
      expect(s.hasService, isFalse);
    });

    test('muted: prepare creates nothing', () {
      FrameAudioScrubber.instance.prepare(state: songState(), muted: true);
      expect(FrameAudioScrubber.instance.hasService, isFalse);
    });
  });
}
