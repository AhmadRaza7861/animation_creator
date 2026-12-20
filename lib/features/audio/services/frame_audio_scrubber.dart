import 'dart:async';

import 'package:flutter/foundation.dart';

import '../domain/models/audio_project_state.dart';
import 'audio_playback_service.dart';

/// Plays the project's audio while the user scrolls the frame strip
/// (FlipaClip-style "hear the frames" scrubbing).
///
/// Uses the same scrub engine as the Audio Studio timeline: audio flows while
/// the finger moves and goes silent ~110 ms after it stops. Nothing is
/// created (no audio players) for projects without audible audio, so projects
/// without sound pay zero cost.
class FrameAudioScrubber {
  FrameAudioScrubber._();

  static final FrameAudioScrubber instance = FrameAudioScrubber._();

  @visibleForTesting
  static AudioPlaybackService Function() serviceFactory =
      AudioPlaybackService.new;

  AudioPlaybackService? _service;

  @visibleForTesting
  bool get hasService => _service != null;

  /// True when at least one unmuted clip on an active track can be heard.
  static bool hasAudibleAudio(AudioProjectState state) {
    if (state.isEmpty) return false;
    for (final track in state.tracks) {
      if (!state.isTrackActive(track) || track.volume <= 0) continue;
      for (final clip in track.clips) {
        if (!clip.isMuted && clip.volume > 0 && clip.filePath.isNotEmpty) {
          return true;
        }
      }
    }
    return false;
  }

  /// Timeline position (ms) of a fractional frame position.
  static int positionMsFor(double framePosition, int fps) {
    final int safeFps = fps > 0 ? fps : 12;
    final double ms = framePosition * 1000.0 / safeFps;
    return ms < 0 ? 0 : ms.round();
  }

  Timer? _endTimer;

  /// Finger touched the strip: load the song now so sound starts instantly.
  void prepare({required AudioProjectState state, required bool muted}) {
    if (muted || !hasAudibleAudio(state)) return;
    final service = _service ??= serviceFactory();
    unawaited(service.prepareScrub(state));
  }

  /// Plays the audio at [framePosition] (may be fractional while scrolling).
  void scrubToFrame({
    required AudioProjectState state,
    required double framePosition,
    required int fps,
    required bool muted,
  }) {
    if (muted || !hasAudibleAudio(state)) return;
    _endTimer?.cancel();
    _endTimer = null;
    final service = _service ??= serviceFactory();
    service.scrubAt(positionMsFor(framePosition, fps), state);
  }

  /// Scrolling ended: let the last slice finish (a quick flick would
  /// otherwise be cut before the player even starts), then go silent.
  void end() {
    if (_service == null) return;
    _endTimer?.cancel();
    _endTimer = Timer(const Duration(milliseconds: 160), stopNow);
  }

  /// Silence immediately (app backgrounded, preview opened, ...).
  void stopNow() {
    _endTimer?.cancel();
    _endTimer = null;
    _service?.stopScrub();
  }

  /// Editor closed: free the audio players.
  void release() {
    _endTimer?.cancel();
    _endTimer = null;
    final service = _service;
    _service = null;
    if (service == null) return;
    service.stopAll().whenComplete(service.dispose);
  }
}
