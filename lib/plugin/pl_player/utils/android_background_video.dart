import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:media_kit/media_kit.dart';

/// Keep the original DASH media for foreground/PiP and retry. All changes
/// share the player's lock with seek, pause and episode replacement.
class AndroidBackgroundVideo {
  AndroidBackgroundVideo({
    required this.player,
    required this.video,
    required this.audioUrl,
    required this.inBackground,
    required this.canSwitch,
    this.manualAudio,
  });

  final Player player;
  Media video;
  String? audioUrl;
  final bool Function() inBackground;
  final bool Function() canSwitch;
  final bool Function()? manualAudio;
  Timer? _delay, _longStay, _retry;
  Timer? _resetWait;
  String? _previousWait;
  String? _disabledTrack;
  bool _disposed = false;
  bool _failed = false;
  bool _switching = false;
  bool _audio = false;
  int _generation = 0;

  bool get standalone => _audio;
  bool get switching => _switching;
  bool get videoDisabled => _disabledTrack != null;
  bool get _current =>
      !_disposed &&
      player.current.length == 1 &&
      player.current.single.uri == (_audio ? audioUrl : video.uri);

  void update() {
    if (_disposed || _switching) return;
    if (manualAudio?.call() ?? false) {
      _cancelPending();
      _disabledTrack = null;
      return;
    }
    if (!inBackground() || (_failed && _audio)) {
      _delay?.cancel();
      _longStay?.cancel();
      _delay = _longStay = null;
      if (_audio) {
        _replace(false);
      } else if (_disabledTrack != null && _retry == null) {
        _apply(false);
      }
      return;
    }
    _retry?.cancel();
    _retry = null;
    if (_audio || !player.state.playing || player.state.completed) return;
    if (_disabledTrack == null) {
      _delay ??= Timer(const Duration(milliseconds: 1500), () {
        _delay = null;
        _apply(true);
      });
    }
    if (!_failed && audioUrl?.isNotEmpty == true) {
      _longStay ??= Timer(const Duration(minutes: 1), () {
        _longStay = null;
        if (_disabledTrack != null && !_switching) _replace(true);
      });
    }
  }

  bool onAudioError() {
    if (!_audio || _disposed) return false;
    _failed = true;
    update();
    return true;
  }

  void _replace(bool audio) {
    _switching = true;
    final generation = _generation;
    unawaited(_swap(audio, generation));
  }

  Future<void> _swap(bool audio, int generation) async {
    try {
      await player.lock.synchronized(() async {
        if (generation != _generation ||
            !_current ||
            player.state.completed ||
            audio != (inBackground() && !_failed)) {
          return;
        }
        final state = player.state;
        if (audio &&
            (!canSwitch() ||
                !state.playing ||
                state.duration - state.position <=
                    const Duration(seconds: 15))) {
          return;
        }
        final target = video.copyWith(
          uri: audio ? audioUrl : video.uri,
          start: state.position,
        );
        _audio = audio;
        _disabledTrack = null;
        try {
          await player.replaceSingle(target, synchronized: false);
        } catch (_) {
          _audio = false;
          _failed = true;
          if (!_disposed && generation == _generation) {
            await player.open(
              video.copyWith(start: target.start),
              play: state.playing,
              synchronized: false,
            );
          }
        }
      });
    } catch (error) {
      debugPrint('Background media: ${error.runtimeType}');
    } finally {
      _switching = false;
      if (_current &&
          !player.state.completed &&
          (audio != inBackground() || _failed)) {
        update();
      }
    }
  }

  void _cancelPending() {
    _generation++;
    _delay?.cancel();
    _longStay?.cancel();
    _retry?.cancel();
    _delay = _longStay = _retry = null;
  }

  Media prepareRetry() {
    _cancelPending();
    _resetWait?.cancel();
    _previousWait = null;
    _disabledTrack = null;
    _audio = false;
    return video;
  }

  // Called under player.lock. Keep standalone playback on an audio failover.
  Media retarget(Media media, String? audio) {
    final standalone = _audio && inBackground() && audio?.isNotEmpty == true;
    prepareRetry();
    video = media;
    audioUrl = audio;
    _audio = standalone;
    return standalone ? video.copyWith(uri: audio) : video;
  }

  void dispose() {
    _disposed = true;
    prepareRetry();
  }

  void _apply(bool disable, {bool retry = false}) {
    final generation = ++_generation;
    unawaited(_sync(generation, disable, retry));
  }

  Future<void> _sync(int generation, bool disable, bool retry) async {
    try {
      await player.lock.synchronized(() {
        if (generation != _generation ||
            !_current ||
            (manualAudio?.call() ?? false) ||
            _audio ||
            disable != inBackground()) {
          return;
        }
        final state = player.state;
        if (state.completed) return; // Don't refresh-seek at EOF.
        if (disable) {
          if (_disabledTrack != null || !state.playing || !canSwitch()) return;
          if (state.duration > Duration.zero &&
              state.duration - state.position <= const Duration(seconds: 3)) {
            return;
          }
          final vid = player.getProperty('vid');
          final aid = player.getProperty('aid');
          if (vid.isEmpty || vid == 'no' || aid.isEmpty || aid == 'no') return;
          _disabledTrack = vid;
          player.setProperty('file-local-options/vid', 'no');
        } else if (_disabledTrack case final track?) {
          if (video.uri.startsWith('edl://') &&
              audioUrl != null &&
              state.playing &&
              !retry) {
            _shortenResumeWait();
          }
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
    if (!disable &&
        !retry &&
        generation == _generation &&
        _current &&
        _disabledTrack != null &&
        !player.state.completed) {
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
        player.setProperty(
          'file-local-options/cache-pause-wait',
          _previousWait!,
        );
      }
      _previousWait = null;
    });
    player.setProperty('file-local-options/cache-pause-wait', '0.15');
  }
}
