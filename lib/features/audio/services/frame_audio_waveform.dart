import 'dart:typed_data';

import '../domain/models/audio_project_state.dart';

/// Builds a compact per-frame loudness strip for the editor's frame timeline,
/// so users can see where the song is loud/quiet under each frame.
///
/// Pure math over the waveform samples already stored on each clip — no file
/// I/O, no decoding — and memoized, so it costs nothing while drawing.
class FrameAudioWaveform {
  FrameAudioWaveform._();

  /// Bars drawn under each frame thumbnail.
  static const int barsPerFrame = 8;

  static int? _lastKey;
  static Float32List? _lastResult;

  /// Returns `frameCount * barsPerFrame` amplitudes (0..1), or null when the
  /// project has no audible audio.
  static Float32List? forProject(
    AudioProjectState state,
    int frameCount,
    int fps,
  ) {
    final int key = _fingerprint(state, frameCount, fps);
    if (key == _lastKey) return _lastResult;
    _lastKey = key;
    _lastResult = compute(state, frameCount, fps);
    return _lastResult;
  }

  static int _fingerprint(AudioProjectState state, int frameCount, int fps) {
    final List<Object> parts = <Object>[frameCount, fps];
    for (final track in state.tracks) {
      parts
        ..add(track.index)
        ..add(state.isTrackActive(track))
        ..add(track.volume);
      for (final clip in track.clips) {
        parts
          ..add(clip.id)
          ..add(clip.startOffsetMs)
          ..add(clip.trimStartMs)
          ..add(clip.trimEndMs)
          ..add(clip.durationMs)
          ..add(clip.volume)
          ..add(clip.isMuted)
          ..add(clip.waveformSamples.length);
      }
    }
    return Object.hashAll(parts);
  }

  static Float32List? compute(
    AudioProjectState state,
    int frameCount,
    int fps,
  ) {
    if (state.isEmpty || frameCount <= 0 || fps <= 0) return null;
    final int barCount = frameCount * barsPerFrame;
    final double msPerBar = 1000.0 / fps / barsPerFrame;
    final Float32List out = Float32List(barCount);
    bool any = false;

    for (final track in state.tracks) {
      if (!state.isTrackActive(track)) continue;
      for (final clip in track.clips) {
        if (clip.isMuted || clip.filePath.isEmpty) continue;
        final List<double> samples = clip.waveformSamples;
        if (samples.isEmpty || clip.durationMs <= 0) continue;
        final double gain = (clip.volume * track.volume).clamp(0.0, 1.0);
        if (gain <= 0) continue;

        final int b0 = (clip.startOffsetMs / msPerBar).floor().clamp(
          0,
          barCount,
        );
        final int b1 = (clip.endOffsetMs / msPerBar).ceil().clamp(0, barCount);
        for (int b = b0; b < b1; b++) {
          final int t = ((b + 0.5) * msPerBar).round();
          if (!clip.isPlayingAt(t)) continue;
          final int localMs = clip.trimStartMs + (t - clip.startOffsetMs);
          final int si = (localMs / clip.durationMs * samples.length)
              .floor()
              .clamp(0, samples.length - 1);
          final double amp = (samples[si] * gain).clamp(0.0, 1.0);
          if (amp > out[b]) {
            out[b] = amp;
            any = true;
          }
        }
      }
    }
    return any ? out : null;
  }
}
