import 'dart:async' show Timer, StreamSubscription;
import 'dart:io' show Platform;

import 'package:PiliPlus/models/common/audio_normalization.dart';
import 'package:PiliPlus/models/video/play/url.dart' show Volume;
import 'package:PiliPlus/pages/sponsor_block/block_mixin.dart';
import 'package:PiliPlus/pages/video/controller.dart';
import 'package:PiliPlus/plugin/pl_player/controller.dart';
import 'package:PiliPlus/plugin/pl_player/models/play_repeat.dart';
import 'package:PiliPlus/plugin/pl_player/models/play_status.dart';
import 'package:PiliPlus/services/service_locator.dart';
import 'package:PiliPlus/services/shutdown_timer_service.dart'
    show shutdownTimerService;
import 'package:PiliPlus/utils/extension/num_ext.dart';
import 'package:PiliPlus/utils/platform_utils.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:PiliPlus/utils/storage_key.dart';
import 'package:PiliPlus/utils/storage_pref.dart';
import 'package:PiliPlus/utils/video_utils.dart' show playerHeaders;
import 'package:flutter/widgets.dart'
    show AnimationController, TickerProvider, BuildContext;
import 'package:get/get.dart';
import 'package:media_kit/media_kit.dart';

mixin AudioControls
    on GetxController, BlockConfigMixin, BlockMixin, AudioNormalizationMixin {
  RxInt get position;
  RxInt get duration;

  Rx<PlayRepeat> get playMode;
  AnimationController get animController;
  double get speed;
  set speed(double value);
  set isDragging(bool value);
  void didChangeDependencies(BuildContext context);
  double? _lastVolume;
  late final RxDouble desktopVolume = RxDouble(Pref.desktopVolume);

  Media buildAudioMedia(
    String url, {
    Duration? start,
    required Volume? volume,
  }) => Media(url, start: start, extras: audioFilterExtras(volume));

  Future<void> initDesktopVolume() async {
    if (!PlatformUtils.isDesktop) return;
    resetVolumeFilterCache();
    await setVolumeCapped(player, desktopVolume.value);
  }

  void toggleVolume() {
    if (_lastVolume == null) {
      _lastVolume = desktopVolume.value;
      setVolume(0, clearLastVolume: false);
    } else {
      setVolume(_lastVolume!);
    }
  }

  void setVolume(double volume, {bool clearLastVolume = true}) {
    if (clearLastVolume) {
      _lastVolume = null;
    }
    desktopVolume.value = volume;
    setVolumeCapped(player, volume);
  }

  void syncVolume([_]) {
    final volume = desktopVolume.value;
    final video = PlPlayerController.instance;
    if (video != null) {
      video.volume.value = volume;
      video.setVolumeCapped(
        video.videoPlayerController,
        video.isMuted ? 0 : volume,
      );
    }
    GStorage.setting.put(SettingBoxKey.desktopVolume, volume.toPrecision(3));
  }

  void setSpeed(double value);
  bool isPlaying();
  bool playNext();
  bool playPrev();
  Future<void>? onPause();
  Future<void>? playOrPause();
  Future<void>? onSeek(Duration duration);
}

mixin BaseAudioController<T>
    on
        GetxController,
        TickerProvider,
        BlockConfigMixin,
        BlockMixin,
        AudioControls {
  bool hasInit = false;
  @override
  Player? player;
  List<StreamSubscription>? subscriptions;

  int? index;
  List<T>? playlist;
  final audioItem = Rxn<T>();

  Duration? start;
  VideoDetailController? videoDetailController;

  late bool isDragging = false;
  @override
  final RxInt position = RxInt(0);
  @override
  final RxInt duration = RxInt(0);

  Timer? _statusTimer;
  @override
  late double speed = 1.0;
  PlayerStatus playerStatus = .paused;
  @override
  late final Rx<PlayRepeat> playMode = Pref.audioPlayMode.obs;
  @override
  late final AnimationController animController;

  @override
  void didChangeDependencies(BuildContext context) {}

  @override
  void onInit() {
    super.onInit();
    final args = Get.arguments;
    start = args['start'];
    if (args['heroTag'] case String heroTag) {
      try {
        videoDetailController = Get.find<VideoDetailController>(tag: heroTag);
      } catch (_) {}
    }

    videoPlayerServiceHandler
      ?..onPlay = onPlay
      ..onPause = onPause
      ..onSeek = onSeek
      ..onSkipToNext = (() async {
        playNext();
      })
      ..onSkipToPrevious = (() async {
        playPrev();
      })
      ..shouldKeepAlive = (() => player?.state.playing ?? false)
      ..hasEpisodes = (() => playlist != null && playlist!.length > 1);

    animController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 200),
    );

    if (shutdownTimerService.isActive) {
      shutdownTimerService
        ..onPause = onPause
        ..isPlaying = isPlaying;
    }
  }

  @override
  void setSpeed(double value) {
    if (player case final player?) {
      speed = value;
      player.setRate(value);
      updatePlaybackState();
    }
  }

  void startStatusTimer() {
    _statusTimer?.cancel();
    _statusTimer = Timer(
      const Duration(milliseconds: 500),
      updatePlaybackState,
    );
  }

  void stopStatusTimer() {
    _statusTimer?.cancel();
    _statusTimer = null;
  }

  @override
  bool isPlaying() {
    return player?.state.playing ?? false;
  }

  Future<void> onPlay() async {
    if (player == null) return;
    videoPlayerServiceHandler?.onLocalPlayRequested();
    await player!.play();
    await audioSessionHandler?.setActive(true);
  }

  @override
  Future<void> onPause() async {
    if (player == null) return;
    await player!.pause();
    await audioSessionHandler?.setActive(false);
  }

  @override
  Future<void>? playOrPause() {
    if (player == null) return null;
    if (player!.state.playing) {
      return onPause();
    } else {
      return onPlay();
    }
  }

  @override
  Future<void>? seekTo(Duration duration, {required bool isSeek}) =>
      onSeek(duration);

  @override
  Future<void>? onSeek(Duration duration) {
    updatePlaybackState(position: duration);
    return player?.seek(duration);
  }

  void updateCurrItem(T item) {
    audioItem.value = item;
  }

  bool? _grpcHeader;

  void _setMediaHeaderIfNeeded(bool grpc) {
    if (isFileSource || _grpcHeader == grpc) return;
    _grpcHeader = grpc;
    final (String userAgent, String? referer) = playerHeaders(grpc);
    player!.setMediaHeader(
      userAgent: userAgent,
      // mpv cannot clear referer option
      headers: {'Referer': ?referer},
    );
  }

  Future<void> onOpenMedia(
    String url, {
    bool grpc = true,
    required Volume? volume,
  }) async {
    await _initPlayerIfNeeded();
    if (player == null) return;
    _setMediaHeaderIfNeeded(grpc);
    await player!.open(
      buildAudioMedia(url, start: start, volume: volume),
      play: false,
    );
    await onPlay();
    start = null;
  }

  void updatePlaybackState({Duration? position, String? debugLabel}) {
    videoPlayerServiceHandler?.onUpdateState(
      playerStatus,
      false,
      false,
      position: position ?? player?.state.position ?? .zero,
      speed: speed,
      debugLabel: debugLabel,
    );
  }

  Future<void> _initPlayerIfNeeded() async {
    if (hasInit) return;
    hasInit = true;
    assert(player == null, subscriptions = null);
    player = await Player.create(
      configuration: PlayerConfiguration(
        options: {
          'volume': PlatformUtils.isDesktop
              ? '100'
              : Pref.playerVolume.toString(),
          ...Pref.initBuffer(),
        },
      ),
    );
    if (isClosed) {
      player!.dispose();
      player = null;
      return;
    }
    await initDesktopVolume();
    if (isClosed) return;
    final stream = player!.stream;
    subscriptions = [
      stream.position.listen((position) {
        if (isDragging) return;
        final seconds = position.inSeconds;
        if (seconds != this.position.value) {
          if ((seconds == 0 || Platform.isWindows) && playerStatus.isPlaying) {
            updatePlaybackState(position: position);
          }
          this.position.value = seconds;
          videoDetailController?.playedTime = position;
        }
      }),
      stream.duration.listen((duration) {
        this.duration.value = duration.inSeconds;
      }),
      stream.playing.listen((playing) {
        if (playing) {
          animController.forward();
          playerStatus = .playing;
          stopStatusTimer();
          updatePlaybackState();
        } else {
          animController.reverse();
          playerStatus = .paused;
          startStatusTimer();
        }
      }),
      stream.buffering.listen((bool buffering) {
        if (!playerStatus.isCompleted) {
          stopStatusTimer();
          updatePlaybackState();
        }
      }),
      stream.completed.listen((completed) {
        videoDetailController?.playedTime = player!.state.duration;
        if (completed) {
          playerStatus = .completed;
          startStatusTimer();
          if (shutdownTimerService.isWaiting) {
            shutdownTimerService.handleWaiting();
          } else {
            switch (playMode.value) {
              case .pause:
                break;
              case .listOrder:
                playNext();
                break;
              case .singleCycle:
                onPlay();
                break;
              case .listCycle:
                if (!playNext()) {
                  if (index != null && index != 0 && playlist != null) {
                    playIndex(0);
                  } else {
                    onPlay();
                  }
                }
                break;
              case .autoPlayRelated:
            }
          }
        }
      }),
    ];
  }

  @override
  bool playPrev();

  @override
  bool playNext();

  void playIndex(int index);

  @override
  BlockConfigMixin get blockConfig => this;

  @override
  int get currPosInMilliseconds => player?.state.position.inMilliseconds ?? 0;

  @override
  int? get timeLength => player?.state.duration.inMilliseconds ?? 0;

  @override
  bool get autoPlay => true;

  @override
  bool get preInitPlayer => true;

  @override
  void onClose() {
    stopStatusTimer();
    shutdownTimerService
      ..onPause = null
      ..isPlaying = null
      ..reset();
    videoPlayerServiceHandler
      ?..onPlay = null
      ..onPause = null
      ..onSeek = null
      ..onSkipToNext = null
      ..onSkipToPrevious = null
      ..shouldKeepAlive = null
      ..hasEpisodes = null
      ..onVideoDetailDispose(hashCode.toString());
    subscriptions?.forEach((e) => e.cancel());
    subscriptions?.clear();
    subscriptions = null;
    player?.dispose();
    player = null;
    animController.dispose();
    videoDetailController = null;
    super.onClose();
  }
}
