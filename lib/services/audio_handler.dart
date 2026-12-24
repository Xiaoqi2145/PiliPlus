import 'dart:async';
import 'dart:io' show File, Platform;
import 'dart:ui' show PlatformDispatcher;

import 'package:PiliPlus/common/constants.dart';
import 'package:PiliPlus/grpc/bilibili/app/listener/v1.pb.dart' show DetailItem;
import 'package:PiliPlus/models_new/download/bili_download_entry_info.dart';
import 'package:PiliPlus/models_new/live/live_room_info_h5/data.dart';
import 'package:PiliPlus/models_new/pgc/pgc_info_model/episode.dart';
import 'package:PiliPlus/models_new/video/video_detail/data.dart';
import 'package:PiliPlus/models_new/video/video_detail/page.dart';
import 'package:PiliPlus/pages/common/common_intro_controller.dart';
import 'package:PiliPlus/pages/video/introduction/local/controller.dart';
import 'package:PiliPlus/pages/video/introduction/pgc/controller.dart';
import 'package:PiliPlus/pages/video/introduction/ugc/controller.dart';
import 'package:PiliPlus/plugin/pl_player/controller.dart';
import 'package:PiliPlus/plugin/pl_player/models/play_status.dart';
import 'package:PiliPlus/utils/android/bindings.g.dart';
import 'package:PiliPlus/utils/device_utils.dart';
import 'package:PiliPlus/utils/image_utils.dart';
import 'package:PiliPlus/utils/path_utils.dart';
import 'package:PiliPlus/utils/storage_pref.dart';
import 'package:audio_service/audio_service.dart';
import 'package:audio_service_mpris/audio_service_mpris.dart';
import 'package:collection/collection.dart';
import 'package:flutter/foundation.dart'
    show ValueGetter, kDebugMode, visibleForTesting;
import 'package:get/get_core/src/get_main.dart';
import 'package:get/get_instance/src/extension_instance.dart';
import 'package:jni/jni.dart' show JStringExtension;
import 'package:path/path.dart' as path;

Future<VideoPlayerServiceHandler> initAudioService() {
  if (Platform.isLinux) {
    AudioServiceMpris.init(
      dBusName: 'com.example.piliplus.audio',
      identity: Constants.appName,
      desktopEntry: 'com.example.piliplus',
      canGoNext: true,
      canGoPrevious: true,
      canPlay: true,
      canPause: true,
      canControl: true,
    );
  }
  return AudioService.init(
    builder: VideoPlayerServiceHandler.new,
    config: const AudioServiceConfig(
      androidNotificationChannelId: 'com.example.piliplus.audio',
      androidNotificationChannelName: 'Audio Service ${Constants.appName}',
      androidNotificationOngoing: true,
      androidStopForegroundOnPause: true,
      fastForwardInterval: Duration(seconds: 10),
      rewindInterval: Duration(seconds: 10),
      androidNotificationChannelDescription: 'Media notification channel',
      androidNotificationIcon: 'drawable/ic_notification_icon',
    ),
  );
}

typedef _StatusConfig = (
  PlayerStatus status,
  bool isBuffering,
  bool isLive,
  double speed,
  bool isTransitioning,
);

const _skipToPrevious = MediaControl(
  androidIcon: 'drawable/ic_player_skip_previous',
  label: 'Previous',
  action: .skipToPrevious,
);

const _skipToNext = MediaControl(
  androidIcon: 'drawable/ic_player_skip_next',
  label: 'Next',
  action: .skipToNext,
);

class VideoPlayerServiceHandler extends BaseAudioHandler with SeekHandler {
  VideoPlayerServiceHandler() {
    // Android 14 dispatches volume keys from the activity straight to the
    // session without checking canHandleVolumeKey(), so a FIXED remote
    // session swallows them there. Only verified to fall back on Android 16.
    if (Platform.isAndroid && DeviceUtils.sdkInt >= 36) {
      final jStr = AndroidHelper.manufacturer();
      if (jStr != null &&
          jStr.toDartString(releaseOriginal: true).toLowerCase() == 'vivo') {
        androidPlaybackInfo.add(
          RemoteAndroidPlaybackInfo(
            volumeControlType: .fixed,
            maxVolume: 100,
            volume: 50,
          ),
        );
      }
    }
    _instances.add(this);
  }

  final List<MediaItem> _item = [];
  static final List<VideoPlayerServiceHandler> _instances = [];
  bool enableBackgroundPlay = Platform.isWindows || Pref.enableBackgroundPlay;

  Future<void>? Function()? onPlay;
  Future<void>? Function()? onPause;
  Future<void>? Function(Duration position)? onSeek;
  bool Function()? hasEpisodes;
  Future<void>? Function()? onSkipToNext;
  Future<void>? Function()? onSkipToPrevious;
  ValueGetter<bool>? shouldKeepAlive;

  bool _isTransitioning = false;
  bool _userPaused = false;
  bool _interrupted = false;
  Timer? _pauseTimer;
  Timer? _transitionTimer;
  int _transitionGeneration = 0;
  bool _recoveryPending = false;
  bool _playRequested = false;
  Timer? _backgroundRetryTimer;
  Duration _lastPublishedPosition = Duration.zero;
  DateTime _lastPublishedAt = DateTime.fromMillisecondsSinceEpoch(0);

  static const _kBackgroundRetryWindow = Duration(minutes: 10);

  @visibleForTesting
  static const backgroundRetryWindow = _kBackgroundRetryWindow;

  @visibleForTesting
  static void resetForTesting() {
    for (final instance in _instances) {
      instance._item.clear();
      instance.enableBackgroundPlay = false;
    }
    _instances.clear();
  }

  @override
  Future<void> play() {
    _transitionGeneration++;
    _transitionTimer?.cancel();
    _transitionTimer = null;
    _pauseTimer?.cancel();
    _pauseTimer = null;
    _cancelBackgroundRetry();
    _isTransitioning = false;
    _recoveryPending = false;
    _interrupted = false;
    _lastConfig = null;
    _playRequested = false;
    _playRequested = true;
    _userPaused = false;
    _interrupted = false;
    _updateGeneration++;
    final callback = onPlay?.call();
    if (callback != null && _isTransitioning) {
      extendTransition();
    }
    return callback ??
        PlPlayerController.playIfExists() ??
        Future.syncValue(null);
  }

  @override
  Future<void> pause() {
    _playRequested = false;
    _userPaused = true;
    _interrupted = false;
    _updateGeneration++;
    _publishPaused();
    return onPause?.call() ??
        PlPlayerController.pauseIfExists() ??
        Future.syncValue(null);
  }

  /// Pause caused by another app taking audio focus. Keep the resumable intent
  /// so the focus handler can resume later, but show a paused media session.
  void pauseForInterruption() {
    _playRequested = true;
    _userPaused = true;
    _interrupted = true;
    _updateGeneration++;
    _publishPaused();
  }

  void clearInterruption() {
    _interrupted = false;
  }

  /// Replay the current media session after Android has reclaimed and recreated
  /// the foreground service. Media metadata and playback state live in this
  /// handler, so the notification cannot come back by itself.
  void restoreMediaSession({
    required Duration position,
    required double speed,
    required bool playing,
    required bool buffering,
  }) {
    if (!enableBackgroundPlay || _item.isEmpty) return;
    final item = _item.last;
    setMediaItem(item);
    _userPaused = !playing;
    _interrupted = false;
    _isTransitioning = false;
    _recoveryPending = false;
    _playRequested = playing;
    _lastConfig = null;
    _lastPublishedPosition = position;
    _lastPublishedAt = DateTime.now();
    final isPaused = !playing && !buffering;
    _updateState(
      isPaused
          ? AudioProcessingState.ready
          : buffering
          ? AudioProcessingState.buffering
          : AudioProcessingState.ready,
      !isPaused,
      item.isLive ?? false,
      position: position,
      speed: speed,
    );
  }

  void _publishPaused() {
    if (!enableBackgroundPlay) return;
    _pauseTimer?.cancel();
    _pauseTimer = null;
    _transitionTimer?.cancel();
    _transitionTimer = null;
    _cancelBackgroundRetry();
    _isTransitioning = false;
    _recoveryPending = false;
    _interrupted = false;
    _lastConfig = null;
    final position = playbackState.value.position;
    playbackState.add(
      playbackState.value.copyWith(
        processingState: AudioProcessingState.ready,
        updatePosition: position,
        playing: false,
      ),
    );
  }

  CommonIntroController? _findIntroController() {
    final playOwner = PlPlayerController.playOwner;
    if (playOwner != null) {
      final tag = playOwner.tag;
      try {
        return switch (playOwner.type) {
          const (UgcIntroController) => Get.find<UgcIntroController>(tag: tag),
          const (PgcIntroController) => Get.find<PgcIntroController>(tag: tag),
          const (LocalIntroController) => Get.find<LocalIntroController>(
            tag: tag,
          ),
          _ => throw UnimplementedError(playOwner.type.toString()),
        };
      } catch (_) {
        if (kDebugMode) rethrow;
      }
    }
    return null;
  }

  @override
  Future<void> seek(Duration position) {
    final target = _clampSeekPosition(position);
    final callback =
        onSeek?.call(target) ??
        PlPlayerController.seekToIfExists(target, isSeek: false);
    // Media sessions extrapolate from updatePosition while playing. Publish
    // the target immediately so repeated notification seeks start from the
    // newly requested position instead of the pre-seek timestamp.
    if (callback != null) {
      playbackState.add(
        playbackState.value.copyWith(updatePosition: target),
      );
    }
    return callback ?? Future.syncValue(null);
  }

  @override
  Future<void> fastForward() => _seekRelative(seekInterval);

  @override
  Future<void> rewind() => _seekRelative(-seekInterval);

  static const seekInterval = Duration(seconds: 10);

  Duration get _currentPlaybackPosition {
    final state = playbackState.value;
    final base = state.updatePosition;
    if (!state.playing || state.speed <= 0) return base;
    final elapsed = DateTime.now().difference(state.updateTime);
    if (elapsed <= Duration.zero) return base;
    return base + elapsed * state.speed;
  }

  Duration _clampSeekPosition(Duration position) {
    if (position < Duration.zero) return Duration.zero;
    final duration = mediaItem.value?.duration;
    if (duration != null && position > duration) return duration;
    return position;
  }

  Future<void> _seekRelative(Duration offset) {
    return seek(_currentPlaybackPosition + offset);
  }

  // BaseAudioHandler implements these as no-ops, so without these overrides a
  // headset/notification "next"/"previous" is silently swallowed.
  //
  // 三级串联：页面回调（音频页显式返回非 null Future，避免穿透到栈下方
  // 视频页）→ 静态兜底（视频页注册的 skip 回调）→ 上游的 playOwner 解析。
  @override
  Future<void> skipToNext() => _skip(toNext: true);

  @override
  Future<void> skipToPrevious() => _skip(toNext: false);

  Future<void> _skip({required bool toNext}) {
    final callback = toNext
        ? (onSkipToNext?.call() ?? PlPlayerController.skipToNextIfExists())
        : (onSkipToPrevious?.call() ??
              PlPlayerController.skipToPreviousIfExists());
    if (callback != null) return callback;
    final intro = _findIntroController();
    if (intro != null) {
      if (toNext) {
        intro.nextPlay();
      } else {
        intro.prevPlay();
      }
    }
    return Future<void>.value();
  }

  void setMediaItem(MediaItem newMediaItem) {
    if (!enableBackgroundPlay) return;
    // if (kDebugMode) {
    //   debugPrint("此时调用栈为：");
    //   debugPrint(newMediaItem);
    //   debugPrint(newMediaItem.title);
    //   debugPrint(StackTrace.current.toString());
    // }
    if (!mediaItem.isClosed) mediaItem.add(newMediaItem);
  }

  Duration? _lastPos;
  _StatusConfig? _lastConfig;
  int _updateGeneration = 0;
  // Only a fresh play request can supersede a media-key pause. Native
  // playing events can arrive late, after the user has already paused.
  void onLocalPlayRequested() {
    if (!Platform.isWindows || _interrupted) return;
    _userPaused = false;
    _playRequested = true;
    _lastConfig = null;
  }

  void onUpdateState(
    PlayerStatus status,
    bool isBuffering,
    bool isLive, {
    required Duration position,
    required double speed,
    String? debugLabel,
  }) {
    if (!enableBackgroundPlay || _item.isEmpty) {
      return;
    }
    // Every native update starts a new generation. Delayed pause/recovery
    // work captured below may finish after a new play/completion state and
    // must not publish over it.
    final generation = ++_updateGeneration;

    if (_userPaused || _interrupted) {
      if (status.isPlaying) return;
      _publishPaused();
      return;
    }

    if (onPlay != null && debugLabel == 'onVideoPaused' && !_shouldKeepAlive) {
      _publishPaused();
      return;
    }

    // A media_kit playing=false can arrive just before completed. Delay the
    // paused publication so an automatic item transition or an unexpected
    // media-stream interruption can keep the foreground service alive.
    if (!Platform.isWindows &&
        !status.isPlaying &&
        !isBuffering &&
        !_isTransitioning) {
      _pauseTimer?.cancel();
      _pauseTimer = Timer(const Duration(milliseconds: 450), () {
        if (generation != _updateGeneration) return;
        if (_shouldKeepAlive && !_userPaused && !_interrupted) {
          _recoveryPending = true;
          beginTransition();
        } else if (!_isTransitioning) {
          _publishState(
            status,
            false,
            isLive,
            position: position,
            speed: speed,
          );
        }
      });
      return;
    }
    _pauseTimer?.cancel();
    // A confirmed playing state supersedes any transition left by the
    // completed item or an error callback from an older request. Completion
    // must not keep the new item in buffering after playback has resumed.
    if (status.isPlaying && _isTransitioning) {
      _transitionGeneration++;
      _transitionTimer?.cancel();
      _transitionTimer = null;
      _cancelBackgroundRetry();
      _isTransitioning = false;
      _recoveryPending = false;
      _userPaused = false;
      _playRequested = true;
      _lastConfig = null;
    }
    _publishState(
      status,
      isBuffering,
      isLive,
      position: position,
      speed: speed,
    );
  }

  void _publishState(
    PlayerStatus status,
    bool isBuffering,
    bool isLive, {
    required Duration position,
    required double speed,
  }) {
    if (!enableBackgroundPlay || _item.isEmpty) return;

    // `_isTransitioning` is part of the dedup key: otherwise a transition
    // flipping on/off with unchanged playback status would be swallowed and
    // the foreground service would never be kept alive.
    final newConfig = (status, isBuffering, isLive, speed, _isTransitioning);
    if (_lastConfig == newConfig) {
      // 位置去重：_lastPos 必须在这里先落值，否则它永远是 null，
      // 下面的早退分支永远进不去，去重形同失效（每次回调都全量发布）。
      final lastPos = _lastPos?.inSeconds;
      final pos = position.inSeconds;
      _lastPos = position;
      if (lastPos != null && pos == lastPos && pos != 0) return;
    } else {
      _lastPos = position;
    }
    _lastConfig = newConfig;

    final AudioProcessingState processingState;
    final bool playing;
    switch (status) {
      case .completed:
        playing = _isTransitioning;
        processingState = _isTransitioning ? .buffering : .completed;
      case .playing:
        playing = true;
        processingState = (_isTransitioning || isBuffering)
            ? .buffering
            : .ready;
      case .paused:
        playing = _isTransitioning || isBuffering;
        processingState = (_isTransitioning || isBuffering)
            ? .buffering
            : .ready;
    }
    _updateState(
      processingState,
      playing,
      isLive,
      position: position,
      speed: speed,
    );
  }

  bool get _hasEpisodes {
    return hasEpisodes?.call() ?? _findIntroController()?.hasEpisodes ?? false;
  }

  void _updateState(
    AudioProcessingState state,
    bool playing,
    bool isLive, {
    required Duration position,
    required double speed,
  }) {
    _lastPublishedPosition = position;
    _lastPublishedAt = DateTime.now();
    final hasEpisodes = !isLive && _hasEpisodes;
    playbackState.add(
      playbackState.value.copyWith(
        processingState: state,
        updatePosition: position,
        speed: speed,
        controls: [
          if (hasEpisodes) _skipToPrevious,
          if (!isLive)
            const MediaControl(
              androidIcon: 'drawable/ic_player_rewind_10s',
              label: 'Rewind',
              action: .rewind,
            ),
          if (playing)
            const MediaControl(
              androidIcon: 'drawable/ic_player_pause',
              label: 'Pause',
              action: .pause,
            )
          else
            const MediaControl(
              androidIcon: 'drawable/ic_player_play',
              label: 'Play',
              action: .play,
            ),
          if (!isLive)
            const MediaControl(
              androidIcon: 'drawable/ic_player_fast_forward_10s',
              label: 'Fast Forward',
              action: .fastForward,
            ),
          if (hasEpisodes) _skipToNext,
        ],
        // Keep the pre-existing compact view on API < 33 (rewind/play-pause/
        // fast-forward; live has a single play/pause control). The skip
        // controls stay in the expanded notification. These indices must stay
        // in range of the list above or the notification cannot be built.
        androidCompactActionIndices: isLive
            ? const [0]
            : hasEpisodes
            ? const [1, 2, 3]
            : const [0, 1, 2],
        playing: playing,
        systemActions: const {.seek},
      ),
    );
    if (Platform.isAndroid &&
        (AndroidHelper.isPipMode ||
            PlPlayerController.instance?.isAutoEnterPip == true)) {
      AndroidHelper.updatePipActions(
        PlatformDispatcher.instance.engineId!,
        isLive,
        playing,
      );
    }
  }

  /// Android media sessions extrapolate the seek bar from updatePosition and
  /// updateTime. Long-running background playback must periodically replace
  /// that anchor with the native position, otherwise a recreated notification
  /// can resume from a stale point.
  void syncPosition(Duration position) {
    if (!enableBackgroundPlay || !playbackState.value.playing) return;
    final state = playbackState.value;
    if (state.processingState == AudioProcessingState.buffering) return;
    final elapsed = DateTime.now().difference(_lastPublishedAt);
    final expected =
        _lastPublishedPosition +
        Duration(
          milliseconds: (elapsed.inMilliseconds * state.speed).round(),
        );
    if ((position - expected).abs() < const Duration(milliseconds: 750)) {
      return;
    }
    _lastPublishedPosition = position;
    _lastPublishedAt = DateTime.now();
    playbackState.add(
      PlaybackState(
        processingState: state.processingState,
        playing: state.playing,
        controls: state.controls,
        androidCompactActionIndices: state.androidCompactActionIndices,
        systemActions: state.systemActions,
        updatePosition: position,
        bufferedPosition: state.bufferedPosition,
        speed: state.speed,
        updateTime: _lastPublishedAt,
        errorCode: state.errorCode,
        errorMessage: state.errorMessage,
        repeatMode: state.repeatMode,
        shuffleMode: state.shuffleMode,
        captioningEnabled: state.captioningEnabled,
        queueIndex: state.queueIndex,
      ),
    );
  }

  /// Keep the notification/foreground service active while the next media
  /// item is being resolved. This is intentionally separate from user pause.
  ///
  /// 过渡期上限是**兜底**而非预期路径：正常恢复会在每次重试时调用
  /// [extendTransition] 续命，只有彻底失去恢复意图时才会真正到点。
  /// 取值需覆盖最坏恢复窗口（playurl 退避重试约 7.5s + 媒体源重开 4 轮约 7.5s），
  /// 并留出余量。
  static const _kTransitionTimeout = Duration(seconds: 45);

  void beginTransition() {
    if (!enableBackgroundPlay) return;
    _updateGeneration++;
    if (_interrupted) {
      _publishPaused();
      return;
    }
    _userPaused = false;
    _pauseTimer?.cancel();
    _backgroundRetryTimer ??= Timer(_kBackgroundRetryWindow, () {
      _backgroundRetryTimer = null;
      if (_isTransitioning && !_userPaused) {
        // The service kept running through the bounded retry window. If the
        // media is still stalled, release it so Android can reclaim the
        // process instead of leaving a permanently buffering notification.
        endTransition(playing: false);
      }
    });
    // 已处于过渡态时仍要刷新兜底计时器。媒体错误往往紧随缓冲状态变化，
    // 不能因为标志位已经为 true 就沿用旧的到点时间提前断开恢复。
    if (_isTransitioning) {
      _recoveryPending = true;
      _playRequested = true;
      _armTransitionTimer(_transitionGeneration);
      return;
    }
    _recoveryPending = true;
    _isTransitioning = true;
    _playRequested = true;
    // 过渡态参与去重键，必须失效上一次缓存，否则状态翻转会被吞掉
    _lastConfig = null;
    _transitionGeneration++;
    _armTransitionTimer(_transitionGeneration);
    playbackState.add(
      playbackState.value.copyWith(
        processingState: AudioProcessingState.buffering,
        playing: true,
      ),
    );
  }

  void resumeFromMediaError() {
    if (!_recoveryPending ||
        _userPaused ||
        _interrupted ||
        shouldKeepAlive?.call() == false) {
      return;
    }
    _playRequested = true;
    _updateGeneration++;
    endTransition(playing: true);
  }

  void _armTransitionTimer(int generation) {
    _transitionTimer?.cancel();
    _transitionTimer = Timer(_kTransitionTimeout, () {
      if (generation == _transitionGeneration && _isTransitioning) {
        endTransition(playing: false);
      }
    });
  }

  /// 重试 / 重取播放地址期间续命，避免把"正在恢复"误判成"已失败"。
  ///
  /// 若不加此机制，弱网下自动连播的地址请求超过上限就会走到
  /// [endTransition](playing: false)，进而退出前台服务并释放
  /// audio_service 的 PARTIAL_WAKE_LOCK，使后台恢复彻底失去保障。
  ///
  /// 仅在过渡态生效；非过渡期调用是 no-op。
  void extendTransition() {
    if (!_isTransitioning || !enableBackgroundPlay) return;
    _armTransitionTimer(_transitionGeneration);
  }

  /// 媒体流报错后，media_kit 可能先发出 `playing=false` 并短暂清除
  /// `buffering`。这不是用户暂停：在恢复结果出来前必须继续保持前台服务
  /// 和唤醒锁，否则 Android 会在进程被回收后留下“播放器缓冲、通知消失”。
  void onMediaError() {
    if (!enableBackgroundPlay) return;
    if (_userPaused || _interrupted || shouldKeepAlive?.call() == false) {
      return;
    }
    _recoveryPending = true;
    beginTransition();
  }

  bool get _shouldKeepAlive =>
      !_userPaused && (shouldKeepAlive?.call() ?? _playRequested);

  void endTransition({required bool playing}) {
    if (!_isTransitioning) {
      // A media stream can fail without going through buffering. If the
      // transient `playing=false` already left transition state, this still
      // needs to be treated as an automatic recovery, not a user pause.
      if (playing || !_recoveryPending) return;
    }
    _updateGeneration++;
    _transitionGeneration++;
    _transitionTimer?.cancel();
    _transitionTimer = null;
    _cancelBackgroundRetry();
    _isTransitioning = false;
    _recoveryPending = false;
    if (!playing) _userPaused = true;
    // 过渡态离开后同样要让去重键失效
    _lastConfig = null;
    if (!enableBackgroundPlay || _item.isEmpty) return;
    _pauseTimer?.cancel();
    playbackState.add(
      playbackState.value.copyWith(
        processingState: playing
            ? AudioProcessingState.ready
            : AudioProcessingState.idle,
        playing: playing,
      ),
    );
  }

  void _cancelBackgroundRetry() {
    _backgroundRetryTimer?.cancel();
    _backgroundRetryTimer = null;
  }

  void onVideoDetailChange(
    dynamic data,
    int cid,
    String herotag, {
    String? artist,
    String? cover,
  }) {
    if (!enableBackgroundPlay) return;
    // if (kDebugMode) {
    //   debugPrint('当前调用栈为：');
    //   debugPrint(StackTrace.current);
    // }
    if (data == null) return;

    Uri getUri(String? cover) => Uri.parse(ImageUtils.safeThumbnailUrl(cover));

    late final id = '$cid$herotag';
    final MediaItem mediaItem;
    switch (data) {
      case VideoDetailData(:final pages):
        if (pages != null && pages.length > 1) {
          final current = pages.firstWhereOrNull((e) => e.cid == cid);
          mediaItem = MediaItem(
            id: id,
            title: current?.part ?? '',
            artist: data.owner?.name,
            duration: Duration(seconds: current?.duration ?? 0),
            artUri: getUri(data.pic),
          );
        } else {
          mediaItem = MediaItem(
            id: id,
            title: data.title ?? '',
            artist: data.owner?.name,
            duration: Duration(seconds: data.duration ?? 0),
            artUri: getUri(data.pic),
          );
        }
      case EpisodeItem():
        mediaItem = MediaItem(
          id: id,
          title: data.showTitle ?? data.longTitle ?? data.title ?? '',
          artist: artist,
          duration: data.from == 'pugv'
              ? Duration(seconds: data.duration ?? 0)
              : Duration(milliseconds: data.duration ?? 0),
          artUri: getUri(data.cover),
        );
      case RoomInfoH5Data():
        mediaItem = MediaItem(
          id: id,
          title: data.roomInfo?.title ?? '',
          artist: data.anchorInfo?.baseInfo?.uname,
          artUri: getUri(data.roomInfo?.cover),
          isLive: true,
        );
      case Part():
        mediaItem = MediaItem(
          id: id,
          title: data.part ?? '',
          artist: artist,
          duration: Duration(seconds: data.duration ?? 0),
          artUri: getUri(cover),
        );
      case DetailItem(:final arc):
        mediaItem = MediaItem(
          id: id,
          title: arc.title,
          artist: data.owner.name,
          duration: Duration(seconds: arc.duration.toInt()),
          artUri: getUri(arc.cover),
        );
      case BiliDownloadEntryInfo():
        final coverFile = File(
          path.join(data.entryDirPath, PathUtils.coverName),
        );
        final uri = coverFile.existsSync()
            ? coverFile.absolute.uri
            : getUri(data.cover);
        mediaItem = MediaItem(
          id: id,
          title: data.showTitle,
          artist: data.ownerName,
          duration: Duration(milliseconds: data.totalTimeMilli),
          artUri: uri,
        );
      default:
        return;
    }
    _item.add(mediaItem);
    setMediaItem(mediaItem);
  }

  void onVideoDetailDispose(String herotag) {
    if (!enableBackgroundPlay) return;

    if (_item.isNotEmpty) {
      _item.removeWhere((item) => item.id.endsWith(herotag));
    }
    if (_item.isNotEmpty) {
      setMediaItem(_item.last);
      playbackState.add(
        playbackState.value.copyWith(processingState: .ready, playing: false),
      );
    }
  }

  void clearIfNeeded() {
    if (!enableBackgroundPlay) return;
    if (_item.isEmpty) clear();
  }

  void clear() {
    if (!enableBackgroundPlay) return;
    _pauseTimer?.cancel();
    _transitionTimer?.cancel();
    _cancelBackgroundRetry();
    shouldKeepAlive = null;
    _isTransitioning = false;
    _recoveryPending = false;
    _playRequested = false;
    _userPaused = false;
    _interrupted = false;
    _lastConfig = null;
    _updateGeneration++;
    _transitionGeneration++;
    mediaItem.add(null);
    _item.clear();
    _lastPos = null;
    _lastConfig = null;
    /**
     * if (playbackState.processingState == AudioProcessingState.idle &&
            previousState?.processingState != AudioProcessingState.idle) {
          await AudioService._stop();
        }
     */
    if (playbackState.value.processingState == .idle) {
      playbackState.add(PlaybackState(processingState: .completed));
    }
    playbackState.add(PlaybackState(processingState: .idle));
    _instances.remove(this);
  }
}
