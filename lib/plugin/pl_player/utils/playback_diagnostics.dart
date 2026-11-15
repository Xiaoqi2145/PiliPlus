import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'dart:ui' as ui;

/// Read native values independently: audio-only playback and some VOs do not
/// expose every property. Missing measurements must not look like zero drift.
Map<String, String> readPlaybackDiagnostics(
  String Function(String) readProperty,
) {
  final view = ui.PlatformDispatcher.instance.implicitView;
  return {
    if (view != null) ...{
      'flutter-refresh-hz': view.display.refreshRate.toString(),
      'flutter-view-size':
          '${view.physicalSize.width}x${view.physicalSize.height}',
    },
    for (final name in const [
      'speed',
      'time-pos',
      'audio-pts',
      'video-sync',
      'autosync',
      'framedrop',
      'display-sync-active',
      'current-vo',
      'current-gpu-context',
      'current-ao',
      'audio-out-params',
      'audio-pitch-correction',
      'hwdec-current',
      'video-params/w',
      'video-params/h',
      'video-params/pixelformat',
      'video-params/hw-pixelformat',
      'video-params/gamma',
      'android-surface-size',
      'container-fps',
      'avsync',
      'audio-speed-correction',
      'video-speed-correction',
      'total-avsync-change',
      'frame-drop-count',
      'decoder-frame-drop-count',
      'vo-delayed-frame-count',
      'estimated-vf-fps',
      'display-fps',
      'estimated-display-fps',
      'demuxer-cache-duration',
      'paused-for-cache',
      'pause',
    ])
      name: _readProperty(readProperty, name),
  };
}

String _readProperty(String Function(String) readProperty, String name) {
  try {
    final value = readProperty(name);
    return value.isEmpty ? 'unavailable' : value;
  } catch (_) {
    return 'unavailable';
  }
}

/// Estimate the texture and compositor bandwidth required by a video source.
/// This is intentionally pure so the diagnostic thresholds can be tested.
Map<String, Object> estimateCompositorLoad({
  required int sourceWidth,
  required int sourceHeight,
  required int displayWidth,
  required int displayHeight,
  required double frameRate,
  required double speed,
  double? rasterAverageMs,
  double? refreshHz,
}) {
  final texturePixels = sourceWidth * sourceHeight;
  final displayPixels = displayWidth * displayHeight;
  final sourceFrameRateAfterSpeed = frameRate * speed;
  final textureWritesPerSecond = sourceFrameRateAfterSpeed;
  final textureMegaPixelsPerSecond =
      texturePixels * textureWritesPerSecond / 1000000;
  final result = <String, Object>{
    'texturePixels': texturePixels,
    'displayPixels': displayPixels,
    'sourceFrameRateAfterSpeed': _rounded(sourceFrameRateAfterSpeed, 3),
    'textureWritesPerSecond': _rounded(textureWritesPerSecond, 3),
    'textureMegaPixelsPerSecond': _rounded(textureMegaPixelsPerSecond, 3),
  };
  if (displayPixels > 0) {
    result['textureToDisplayPixelRatio'] = _rounded(
      texturePixels / displayPixels,
      3,
    );
  }
  if (rasterAverageMs != null && refreshHz != null && refreshHz > 0) {
    final rasterBudgetMs = 1000 / refreshHz;
    result['rasterBudgetMs'] = _rounded(rasterBudgetMs, 3);
    result['rasterBudgetUtilization'] = _rounded(
      rasterAverageMs / rasterBudgetMs,
      2,
    );
  }
  return result;
}

double _rounded(double value, int digits) {
  final factor = math.pow(10, digits).toDouble();
  return (value * factor).round() / factor;
}

enum _BlockingBufferReason { none, cachePause, sustainedIdle }

/// mpv exposes both `paused-for-cache` and `core-idle` through media_kit's
/// distinct `stream.buffering`. A seek can emit `core-idle` before
/// `paused-for-cache` turns on, so the later property change does not emit
/// another `true` event. Poll the native state while the combined stream stays
/// true: a brief decoder gap clears without ever showing the indicator, while
/// a sustained stall or an actual cache pause keeps it visible.
class BlockingBufferDetector {
  BlockingBufferDetector({
    required this.readProperty,
    required this.onChanged,
    this.pollInterval = const Duration(milliseconds: 100),
    this.blockingDelay = const Duration(milliseconds: 250),
  });

  final String Function(String) readProperty;
  final void Function(bool) onChanged;
  final Duration pollInterval;
  final Duration blockingDelay;

  Timer? _pollTimer;
  Timer? _delayTimer;
  bool _streamBuffering = false;
  bool _isBlocking = false;
  _BlockingBufferReason _reason = .none;

  bool get isBlocking => _isBlocking;

  void update(bool buffering) {
    _streamBuffering = buffering;
    if (!buffering) {
      _cancelTimers();
      _setBlocking(false, .none);
      return;
    }

    _pollTimer ??= Timer.periodic(pollInterval, (_) => refresh());
    refresh();
  }

  /// Re-read mpv after a property change that the distinct boolean stream may
  /// have swallowed. Once a real buffer is detected, keep the indicator until
  /// the stream itself reports false; a debounce handles long `core-idle`
  /// stalls that never set `paused-for-cache`.
  void refresh() {
    if (!_streamBuffering || _reason != .none) return;

    final cachePause = isBlockingBufferState(
      buffering: _streamBuffering,
      pausedForCache: readProperty('paused-for-cache'),
      demuxerCacheDuration: readProperty('demuxer-cache-duration'),
    );
    _delayTimer ??= Timer(blockingDelay, () {
      _delayTimer = null;
      if (_streamBuffering) {
        _cancelPoll();
        _setBlocking(true, .sustainedIdle);
      }
    });
    if (!cachePause) return;

    _delayTimer?.cancel();
    _delayTimer = null;
    _cancelPoll();
    _setBlocking(true, .cachePause);
  }

  void _cancelPoll() {
    _pollTimer?.cancel();
    _pollTimer = null;
  }

  void _cancelTimers() {
    _cancelPoll();
    _delayTimer?.cancel();
    _delayTimer = null;
  }

  void _setBlocking(bool blocking, _BlockingBufferReason reason) {
    _reason = reason;
    if (_isBlocking == blocking) return;
    _isBlocking = blocking;
    onChanged(blocking);
  }

  void dispose() {
    _cancelTimers();
    _streamBuffering = false;
    _isBlocking = false;
    _reason = .none;
  }
}

/// A cache pause is always blocking. When only `core-idle` is active and the
/// native cache properties are unavailable, an exhausted cache is the fallback
/// signal for a real underrun.
bool isBlockingBufferState({
  required bool buffering,
  required String pausedForCache,
  required String demuxerCacheDuration,
}) {
  if (!buffering) return false;
  if (pausedForCache == 'yes') return true;
  if (pausedForCache == 'no') return false;

  final cacheSeconds = double.tryParse(demuxerCacheDuration);
  return cacheSeconds != null && cacheSeconds <= 0;
}

/// Wall-clock sampling continues even if media position stops advancing, and
/// it outlives a single rate request: on Android a desync can persist for
/// seconds after the release/restore request has completed. Created only in
/// debug/profile builds by the player controller.
class PlaybackRateTrace {
  PlaybackRateTrace({
    required this.readProperty,
    required this.onSample,
    this.window = const Duration(seconds: 8),
    this.interval = const Duration(seconds: 1),
  });

  final String Function(String) readProperty;
  final void Function(String) onSample;
  final Duration window;
  final Duration interval;
  Timer? _timer;
  final _clock = Stopwatch();
  Duration _sampledUntil = Duration.zero;
  int? _request;
  String? _source;
  double? _target;
  final _context = <String, Object?>{};

  bool get isRunning => _request != null;

  /// 在没有请求可跟踪时也打一条快照（例如长按按下时的时刻）。
  void forceSample(String event) {
    final request = _request;
    if (request == null) return;
    onSample(
      '[PlaybackRate] ${jsonEncode({
        'request': request,
        'source': _source,
        'event': event,
        'elapsedMs': _sampledUntil.inMilliseconds,
        'target': _target,
        ..._context,
        ...readPlaybackDiagnostics(readProperty),
      })}',
    );
  }

  void start({
    required int request,
    required String source,
    required double target,
    Map<String, Object?> context = const {},
  }) {
    stop('superseded');
    _request = request;
    _source = source;
    _target = target;
    _context
      ..clear()
      ..addAll(context);
    _clock
      ..reset()
      ..start();
    _sampledUntil = Duration.zero;
    sample('start');
    _timer = Timer.periodic(interval, (_) {
      // 用累加的采样时刻判断窗口，而不是重新读墙钟：Timer 迟到时两者会
      // 不一致。
      _sampledUntil += interval;
      if (_sampledUntil >= window) {
        stop('windowComplete');
      } else {
        sample('tick');
      }
    });
  }

  void sample(String event) {
    if (_request == null) return;
    onSample(
      '[PlaybackRate] ${jsonEncode({
        'request': _request,
        'source': _source,
        'event': event,
        'elapsedMs': _sampledUntil.inMilliseconds,
        'target': _target,
        ..._context,
        ...readPlaybackDiagnostics(readProperty),
      })}',
    );
  }

  void stop(String event) {
    _timer?.cancel();
    _timer = null;
    sample(event);
    _request = null;
    _source = null;
    _target = null;
    _context.clear();
    _clock.stop();
  }
}
