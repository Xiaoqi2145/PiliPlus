import 'dart:async';
import 'dart:ffi';

import 'package:media_kit/ffi/src/allocation.dart';
import 'package:media_kit/ffi/src/utf8.dart';
import 'package:media_kit/media_kit.dart';

/// Missing audio timestamps are common during seeks. Free the property
/// name even when libmpv returns a null result.
String readWindowsClock(NativePlayer player, String key) {
  if (player.disposed || player.ctx == nullptr) return '';
  final name = key.toNativeUtf8();
  try {
    final value = NativePlayer.mpv.mpv_get_property_string(player.ctx, name);
    if (value == nullptr) return '';
    try {
      return value.toDartString();
    } finally {
      NativePlayer.mpv.mpv_free(value.cast());
    }
  } finally {
    calloc.free(name);
  }
}

enum StallAction { seek, rewind, reopen, renew }

typedef StallAttempt = ({StallAction action, Duration position});

/// One instance per Windows video. No polling while paused or hidden.
/// A seek itself moves the clocks, so require two advancing samples before
/// giving a failed recovery a fresh retry budget.
class WindowsStallWatch {
  WindowsStallWatch({
    required this.eligible,
    required this.position,
    required this.read,
    required this.recover,
  });

  final bool Function() eligible;
  final Duration Function() position;
  final String Function(String) read;
  final Future<void> Function(StallAttempt, bool Function()) recover;

  static const interval = Duration(seconds: 2);
  static const _frameKey = 'video-frame-info/estimated-smpte-timecode';
  Timer? _timer;
  int _generation = 0;
  bool _busy = false;
  bool get busy => _busy;
  double? _audio;
  String? _frame;
  Duration? _last;
  Duration? _anchor;
  double? _cache;
  int _still = 0;
  int _moving = 0;
  int _stage = 0;

  // Reopening an expired URL may clear all tracks and reset the position.
  // Only a confirmed stall that already reached reopen can use this fallback.
  bool get awaitingRenewal => _stage == StallAction.renew.index;

  void start() {
    _timer ??= Timer.periodic(interval, (_) => _poll());
  }

  void stop() {
    _timer?.cancel();
    _timer = null;
    reset();
  }

  void reset() {
    _generation++;
    _stage = 0;
    _anchor = null;
    _clearSamples();
  }

  void _clearSamples() {
    _audio = _cache = null;
    _frame = null;
    _last = null;
    _still = _moving = 0;
  }

  double? _number(String key) {
    final value = double.tryParse(read(key));
    return value != null && value.isFinite ? value : null;
  }

  void _progress() {
    _still = 0;
    _cache = null;
    if (++_moving >= 2) {
      _stage = 0;
      _anchor = null;
    }
  }

  Future<void> _poll() async {
    if (_busy) return;
    if (!eligible()) {
      _clearSamples();
      return;
    }
    final now = position();
    final last = _last;
    _last = now;
    final previous = _audio;
    final audio = _audio = _number('audio-pts');
    if (last == null) return;

    // Normal playback costs one mpv property lookup every two seconds.
    if (audio != null && previous != null && (audio - previous).abs() > .02) {
      _frame = null;
      _progress();
      return;
    }
    final frame = read(_frameKey);
    final oldFrame = _frame;
    _frame = frame;
    if ((frame.isNotEmpty && oldFrame != null && frame != oldFrame) ||
        (frame.isEmpty &&
            (now - last).abs() > const Duration(milliseconds: 20))) {
      _progress();
      return;
    }
    _moving = 0;
    if (_stage >= StallAction.values.length) return;
    // Missing clocks alone cannot prove a stall. A stuck seek may expose
    // neither clock, but mpv still explicitly reports seeking in that case.
    final seeking = read('seeking') == 'yes';
    final unloaded =
        awaitingRenewal &&
        audio == null &&
        frame.isEmpty &&
        now == Duration.zero;
    if (read('pause') != 'no' ||
        (!unloaded &&
            ((audio == null && frame.isEmpty && !seeking) ||
                (int.tryParse(read('vid')) ?? 0) <= 0 ||
                (int.tryParse(read('aid')) ?? 0) <= 0))) {
      _still = 0;
      return;
    }
    final cache = _number('demuxer-cache-duration');
    final filling = cache != null && _cache != null && cache > _cache! + .01;
    _cache = cache;
    if (filling) {
      _still = 0;
      return;
    }
    // Never interrupt ordinary cache refill. Give an unchanging cache pause
    // or an unfinished native seek a longer grace period.
    final required = unloaded || read('paused-for-cache') == 'yes'
        ? 10
        : seeking
        ? 6
        : 3;
    if (++_still < required) return;
    final base = _anchor ??=
        audio != null &&
            audio > 0 &&
            (audio - now.inMilliseconds / 1000).abs() <= 10
        ? Duration(milliseconds: (audio * 1000).round())
        : last;
    final action = StallAction.values[_stage++];
    final target = action == StallAction.seek
        ? base
        : base > const Duration(seconds: 3)
        ? base - const Duration(seconds: 3)
        : Duration.zero;
    final generation = _generation;
    bool current() {
      if (generation != _generation || !eligible()) return false;
      final currentAudio = _number('audio-pts');
      if (currentAudio != null &&
          (audio == null || (currentAudio - audio).abs() > .02)) {
        return false;
      }
      final latestCache = _number('demuxer-cache-duration');
      if (latestCache != null && cache != null && latestCache > cache + .01) {
        return false;
      }
      return read('pause') == 'no' &&
          read(_frameKey) == frame &&
          (frame.isNotEmpty || position() == now);
    }

    _busy = true;
    try {
      await recover((action: action, position: target), current);
    } finally {
      _busy = false;
      if (_generation == generation) _clearSamples();
    }
  }
}
