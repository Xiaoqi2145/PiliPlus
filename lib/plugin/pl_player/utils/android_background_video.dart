import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:media_kit/media_kit.dart';

/// One instance per opened Android VOD. DASH is already an EDL with separate
/// video and audio sources. mpv's demux_timeline skips unselected sources, so
/// vid=no leaves only the independent audio stream reading, even on long stays.
/// Never reopen/seek here: it resets the audio clock and can race auto-next.
class AndroidBackgroundVideo {
  AndroidBackgroundVideo({
    required this.player,
    required this.media,
    required this.inBackground,
    required this.manualAudio,
    required this.canSwitch,
    required this.network,
  });

  final Player player;
  final Media media;
  final bool Function() inBackground;
  final bool Function() manualAudio;
  final bool Function() canSwitch;
  final bool network;

  Timer? _delay;
  Timer? _resetWait;
  Timer? _retry;
  String? _disabledTrack;
  String? _previousWait;
  bool _disposed = false;
  int _generation = 0;

  void update() {
    if (_disposed) return;
    if (manualAudio()) {
      _cancelPending();
      _disabledTrack = null;
      return;
    }
    if (!inBackground()) {
      _delay?.cancel();
      _delay = null;
      if (_disabledTrack != null && _retry == null) _apply(false);
      return;
    }
    _retry?.cancel();
    _retry = null;
    if (_disabledTrack != null || !player.state.playing || player.state.completed) {
      _delay?.cancel();
      _delay = null;
      return;
    }
    _delay ??= Timer(const Duration(milliseconds: 1500), () {
      _delay = null;
      _apply(true);
    });
  }

  void _cancelPending() {
    _generation++;
    _delay?.cancel();
    _retry?.cancel();
    _delay = _retry = null;
  }

  // Opening another file clears mpv's file-local options automatically.
  void prepareRetry() {
    _cancelPending();
    _resetWait?.cancel();
    _previousWait = _disabledTrack = null;
  }

  void dispose() {
    _disposed = true;
    prepareRetry();
  }

  bool get _current => !_disposed && player.current.length == 1 &&
      player.current.single.uri == media.uri;

  void _apply(bool disable, {bool retry = false}) {
    final generation = ++_generation;
    unawaited(_sync(generation, disable, retry));
  }

  Future<void> _sync(int generation, bool disable, bool retry) async {
    try {
      await player.lock.synchronized(() {
        if (generation != _generation || !_current || manualAudio() ||
            disable != inBackground()) return;
        final state = player.state;
        if (state.completed) return; // Don't refresh-seek at EOF.
        if (disable) {
          if (_disabledTrack != null || !state.playing || !canSwitch()) return;
          if (state.duration > Duration.zero &&
              state.duration - state.position <= const Duration(seconds: 3)) return;
          final vid = player.getProperty('vid');
          final aid = player.getProperty('aid');
          if (vid.isEmpty || vid == 'no' || aid.isEmpty || aid == 'no') return;
          _disabledTrack = vid;
          player.setProperty('file-local-options/vid', 'no');
        } else if (_disabledTrack case final track?) {
          if (network && state.playing && !retry) _shortenResumeWait();
          player.setProperty('file-local-options/vid', retry ? 'auto' : track);
          // setProperty discards mpv's return code. Verify selection before
          // releasing ownership, including when Android is recreating a surface.
          final selected = player.getProperty('vid');
          if (selected.isNotEmpty && selected != 'no') _disabledTrack = null;
        }
      });
    } catch (error) {
      debugPrint('Background video track: ${error.runtimeType}');
    }
    if (!disable && !retry && generation == _generation && _current &&
        _disabledTrack != null && !player.state.completed) {
      _retry = Timer(const Duration(milliseconds: 450), () {
        _retry = null;
        if (generation == _generation) _apply(false, retry: true);
      });
    }
  }

  void _shortenResumeWait() {
    // Limit rebuffering when the video demuxer catches up to the audio clock.
    // Never disable cache-pause or overwrite a shorter user preference.
    if (_previousWait != null) return;
    final wait = player.getProperty('cache-pause-wait');
    if ((double.tryParse(wait) ?? 0) <= 0.15) return;
    _previousWait = wait;
    _resetWait = Timer(const Duration(seconds: 2), () {
      if (!_current || _previousWait == null) return;
      if (double.tryParse(player.getProperty('cache-pause-wait')) == 0.15) {
        player.setProperty('file-local-options/cache-pause-wait', _previousWait!);
      }
      _previousWait = null;
    });
    player.setProperty('file-local-options/cache-pause-wait', '0.15');
  }
}
