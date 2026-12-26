import 'dart:async';
import 'dart:io' show Platform;

import 'package:PiliPlus/common/assets.dart';
import 'package:PiliPlus/common/style.dart';
import 'package:PiliPlus/common/widgets/flutter/pop_scope.dart';
import 'package:PiliPlus/common/widgets/icon/custom_icons.dart';
import 'package:PiliPlus/common/widgets/image/network_img_layer.dart';
import 'package:PiliPlus/common/widgets/keep_alive_wrapper.dart';
import 'package:PiliPlus/common/widgets/route_aware_mixin.dart';
import 'package:PiliPlus/common/widgets/scaffold/mini_scaffold.dart';
import 'package:PiliPlus/common/widgets/scaffold/simple_scaffold.dart';
import 'package:PiliPlus/common/widgets/scroll_behavior.dart'
    show NoOverscrollIndicator;
import 'package:PiliPlus/common/widgets/scroll_physics.dart'
    show tabBarView, platformAlwaysClampingPhysics, platformClampingPhysics;
import 'package:PiliPlus/common/widgets/simple_app_bar.dart';
import 'package:PiliPlus/common/widgets/svg/play_icon.dart';
import 'package:PiliPlus/models/common/episode_panel_type.dart';
import 'package:PiliPlus/models/common/pgc_episode_type.dart';
import 'package:PiliPlus/models_new/pgc/pgc_info_model/result.dart';
import 'package:PiliPlus/models_new/video/video_stein_edgeinfo/choice.dart';
import 'package:PiliPlus/models_new/video/video_tag/data.dart';
import 'package:PiliPlus/pages/common/common_intro_controller.dart';
import 'package:PiliPlus/pages/danmaku/view.dart';
import 'package:PiliPlus/pages/episode_panel/view.dart';
import 'package:PiliPlus/pages/video/ai_conclusion/view.dart';
import 'package:PiliPlus/pages/video/controller.dart';
import 'package:PiliPlus/pages/video/introduction/local/controller.dart';
import 'package:PiliPlus/pages/video/introduction/local/view.dart';
import 'package:PiliPlus/pages/video/introduction/pgc/controller.dart';
import 'package:PiliPlus/pages/video/introduction/pgc/view.dart';
import 'package:PiliPlus/pages/video/introduction/pgc/widgets/intro_detail.dart';
import 'package:PiliPlus/pages/video/introduction/pgc/widgets/season.dart'
    as pgc;
import 'package:PiliPlus/pages/video/introduction/ugc/controller.dart';
import 'package:PiliPlus/pages/video/introduction/ugc/view.dart';
import 'package:PiliPlus/pages/video/introduction/ugc/widgets/page.dart';
import 'package:PiliPlus/pages/video/introduction/ugc/widgets/season.dart'
    as ugc;
import 'package:PiliPlus/pages/video/member/controller.dart';
import 'package:PiliPlus/pages/video/member/view.dart';
import 'package:PiliPlus/pages/video/related/view.dart';
import 'package:PiliPlus/pages/video/reply/controller.dart';
import 'package:PiliPlus/pages/video/reply/view.dart';
import 'package:PiliPlus/pages/video/view_point/view.dart';
import 'package:PiliPlus/pages/video/widgets/header_control.dart';
import 'package:PiliPlus/pages/video/widgets/intro_layout.dart';
import 'package:PiliPlus/pages/video/widgets/player_focus.dart';
import 'package:PiliPlus/pages/video/widgets/player_menu_layout.dart';
import 'package:PiliPlus/pages/video/widgets/player_overlay_layout.dart';
import 'package:PiliPlus/pages/video/widgets/video_cover_layout.dart';
import 'package:PiliPlus/pages/video/widgets/video_header.dart';
import 'package:PiliPlus/pages/video/widgets/video_layout.dart';
import 'package:PiliPlus/pages/video/widgets/video_layout_builder.dart';
import 'package:PiliPlus/pages/video/widgets/video_layout_constraints.dart';
import 'package:PiliPlus/pages/video/widgets/video_layout_v.dart';
import 'package:PiliPlus/plugin/pl_player/controller.dart';
import 'package:PiliPlus/plugin/pl_player/models/play_repeat.dart';
import 'package:PiliPlus/plugin/pl_player/models/play_status.dart';
import 'package:PiliPlus/plugin/pl_player/utils/fullscreen.dart';
import 'package:PiliPlus/plugin/pl_player/view/view.dart';
import 'package:PiliPlus/services/service_locator.dart';
import 'package:PiliPlus/services/shutdown_timer_service.dart'
    show shutdownTimerService;
import 'package:PiliPlus/utils/accounts.dart';
import 'package:PiliPlus/utils/android/bindings.g.dart';
import 'package:PiliPlus/utils/extension/context_ext.dart';
import 'package:PiliPlus/utils/extension/scroll_controller_ext.dart';
import 'package:PiliPlus/utils/extension/theme_ext.dart';
import 'package:PiliPlus/utils/image_utils.dart';
import 'package:PiliPlus/utils/max_screen_size.dart';
import 'package:PiliPlus/utils/mobile_observer.dart';
import 'package:PiliPlus/utils/num_utils.dart';
import 'package:PiliPlus/utils/page_utils.dart';
import 'package:PiliPlus/utils/platform_utils.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:PiliPlus/utils/storage_key.dart';
import 'package:PiliPlus/utils/theme_utils.dart';
import 'package:extended_nested_scroll_view/extended_nested_scroll_view.dart';
import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';
import 'package:screen_brightness_platform_interface/screen_brightness_platform_interface.dart';
import 'package:PiliPlus/common/widgets/pip_mini_video_content.dart';
import 'package:PiliPlus/services/live_pip_overlay_service.dart';
import 'package:PiliPlus/services/logger.dart';
import 'package:PiliPlus/services/pip_overlay_service.dart';
import 'package:PiliPlus/utils/storage_pref.dart';

const _kIconShaows = [Shadow(blurRadius: 1.5, color: Colors.black)];

enum _VideoDetailTabType { intro, reply, season }

typedef _VideoDetailTab = ({_VideoDetailTabType type, String label});

class VideoDetailPageV extends StatefulWidget {
  const VideoDetailPageV({super.key});

  @override
  State<VideoDetailPageV> createState() => _VideoDetailPageVState();
}

class _VideoDetailPageVState extends State<VideoDetailPageV>
    with RouteAware, RouteAwareMixin, WidgetsBindingObserver {
  final heroTag = Get.arguments['heroTag'];

  late final VideoDetailController videoDetailController;
  late final VideoReplyController _videoReplyController;
  PlPlayerController? plPlayerController;

  // intro ctr
  late final CommonIntroController introController;
  late final UgcIntroController ugcIntroController;
  late final PgcIntroController pgcIntroController;
  late final LocalIntroController localIntroController;

  // dart format off
  CommonIntroController _initIntroCtr() {
    if (videoDetailController.isFileSource) {
      return localIntroController = Get.put(LocalIntroController(), tag: heroTag);
    } else if (videoDetailController.isUgc) {
      return ugcIntroController = Get.put(UgcIntroController(), tag: heroTag);
    } else {
      return pgcIntroController = Get.put(PgcIntroController(), tag: heroTag);
    }
  }
  // dart format on

  bool get autoExitFullscreen =>
      videoDetailController.plPlayerController.autoExitFullscreen;

  bool get autoPlayEnable =>
      videoDetailController.plPlayerController.autoPlayEnable;

  bool get enableVerticalExpand =>
      videoDetailController.plPlayerController.enableVerticalExpand;

  bool get pipNoDanmaku =>
      videoDetailController.plPlayerController.pipNoDanmaku;

  bool isShowing = true;

  /// 是否正在进入应用内小窗（防止 dispose / didPushNext 清理播放器状态）
  bool _isEnteringPipMode = false;

  void _logSponsorBlock(String message) {
    if (!kDebugMode) return;
    logger.i('[${videoDetailController.hashCode}] [SponsorBlock] $message');
  }

  /// 小窗相关标志位全部复位。进入/退出小窗的每条路径都必须走到，
  /// 否则 controller 会误以为还在小窗里而跳过 onClose 清理。
  void _resetEnteringPipFlags() {
    _isEnteringPipMode = false;
    videoDetailController.isEnteringPip = false;
    if (videoDetailController.showReply) {
      _videoReplyController.isEnteringPip = false;
    }
    if (videoDetailController.isFileSource) {
      localIntroController.isEnteringPip = false;
    } else if (videoDetailController.isUgc) {
      ugcIntroController.isEnteringPip = false;
    } else {
      pgcIntroController.isEnteringPip = false;
    }
  }

  /// 量取页面播放器当前屏幕矩形，作为小窗收起动画的源矩形。
  /// pop/push 甫一触发页面尚未移动，全局坐标即所见位置；
  /// 量取失败返回 null，小窗会无动画直接以活跃态出现。
  Rect? _playerRect() {
    final renderObject = videoDetailController.videoPlayerKey.currentContext
        ?.findRenderObject();
    if (renderObject is! RenderBox ||
        !renderObject.attached ||
        !renderObject.hasSize ||
        // 占位副本挂载初期是零尺寸 SizedBox.shrink，视为未量到
        renderObject.size.isEmpty) {
      return null;
    }
    return renderObject.localToGlobal(Offset.zero) & renderObject.size;
  }

  /// 是否应该进入应用内小窗。任一条件不满足都不进 —— 宁可退回
  /// "返回时正常暂停"的老行为，也不要误开小窗。
  bool _shouldStartInAppPip({bool isPushingRoute = false}) {
    _logSponsorBlock(
      'Checking PiP: count=${VideoStackManager.getCount()}, previousRoute=${Get.previousRoute}',
    );
    if (!Pref.enableInAppPip) {
      _logSponsorBlock('Reject PiP: in-app PiP is disabled in settings');
      return false;
    }
    if (PipOverlayService.isInPipMode) {
      _logSponsorBlock('Reject PiP: already in PiP mode');
      return false;
    }
    plPlayerController ??= videoDetailController.plPlayerController;
    final controller = plPlayerController;
    if (controller == null || controller.videoController == null) {
      _logSponsorBlock('Reject PiP: controller or videoController is null');
      return false;
    }
    if (controller.isDesktopPip || controller.isPipMode) {
      _logSponsorBlock(
        'Reject PiP: isDesktopPip=${controller.isDesktopPip}, isPipMode=${controller.isPipMode}',
      );
      return false;
    }
    if (controller.playerStatus != PlayerStatus.playing) {
      _logSponsorBlock('Reject PiP: video is paused');
      return false;
    }
    if (!videoDetailController.autoPlay) {
      _logSponsorBlock('Reject PiP: autoPlay is false');
      return false;
    }
    // 即将进入听视频界面时不开启小窗
    if (Get.currentRoute == '/audio') {
      _logSponsorBlock('Reject PiP: navigating to audio page');
      return false;
    }
    // push 时新视频页尚未初始化，页数可能仍为 1，必须按目的路由判断。
    // 否则 A -> B 先建小窗，再被 B 按关闭小窗清理，将 A 的快照改为暂停。
    if (isPushingRoute &&
        !PipOverlayService.canStartPipOnPush(Get.currentRoute)) {
      _logSponsorBlock('Reject PiP: another page is taking over playback');
      return false;
    }
    // 只有 pop 才需要判断是否返回下层视频页。
    final prevRoute = Get.previousRoute;
    if (!isPushingRoute && VideoStackManager.isReturningToVideo()) {
      // 返回目标不是视频/直播详情页时才允许开小窗
      if (!prevRoute.startsWith('/video') &&
          !prevRoute.startsWith('/liveRoom')) {
        _logSponsorBlock(
          'Allowing PiP: returning to non-video page ($prevRoute)',
        );
      } else {
        _logSponsorBlock(
          'Reject PiP: isReturningToVideo is true (count=${VideoStackManager.getCount()}, previous=$prevRoute)',
        );
        return false;
      }
    }
    return true;
  }

  void _startInAppPipIfNeeded({bool isPushingRoute = false}) {
    if (!_shouldStartInAppPip(isPushingRoute: isPushingRoute)) {
      return;
    }

    // 置标志：让 didPushNext / dispose / 各 controller 的 onClose 保留资源
    _isEnteringPipMode = true;
    videoDetailController.isEnteringPip = true;

    // 保存所有相关 controller，小窗期间它们的 onClose 会跳过清理
    final additionalControllers = <String, dynamic>{};
    if (videoDetailController.showReply) {
      try {
        final replyController = Get.find<VideoReplyController>(tag: heroTag);
        replyController.isEnteringPip = true;
        additionalControllers['reply'] = replyController;
      } catch (_) {}
    }
    if (videoDetailController.isFileSource) {
      try {
        final intro = Get.find<LocalIntroController>(tag: heroTag);
        intro.isEnteringPip = true;
        additionalControllers['intro'] = intro;
      } catch (_) {}
    } else if (videoDetailController.isUgc) {
      try {
        final intro = Get.find<UgcIntroController>(tag: heroTag);
        intro.isEnteringPip = true;
        additionalControllers['intro'] = intro;
      } catch (_) {}
    } else {
      try {
        final intro = Get.find<PgcIntroController>(tag: heroTag);
        intro.isEnteringPip = true;
        additionalControllers['intro'] = intro;
      } catch (_) {}
    }

    // 收起动画源矩形：pop/push 甫一触发页面尚未移动，全局坐标即所见位置；
    // 量取失败则为 null，小窗无动画直接以活跃态出现
    final sourceRect = _playerRect();

    PipOverlayService.startPip(
      plPlayerController: plPlayerController!,
      controller: videoDetailController,
      additionalControllers: additionalControllers,
      context: context,
      sourceRect: sourceRect,
      // 轻量小窗内容：纹理 + 弹幕 + 缓冲指示，不复用完整 PLVideoPlayer，
      // 小窗副本与页面副本彻底解耦（字幕随之不在小窗显示）
      videoPlayerBuilder: (isNative, w, h) => PipMiniVideoContent(
        plPlayerController: plPlayerController!,
        transition: PipOverlayService.transition,
        danmuWidget: pipNoDanmaku
            ? null
            : Obx(
                () => PlDanmaku(
                  key: ValueKey(videoDetailController.cid.value),
                  isPipMode: true,
                  cid: videoDetailController.cid.value,
                  playerController: plPlayerController!,
                  isFullScreen: false,
                  isFileSource: videoDetailController.isFileSource,
                ),
              ),
      ),
      onClose: (transferringPlayback) {
        _isEnteringPipMode = false;
        _handleInAppPipCloseCleanup(transferringPlayback: transferringPlayback);
      },
      onTapToReturn: () {
        // 不取消 position subscription，让它在新页面继续工作
        _logSponsorBlock('Returning from PiP, preserving positionSubscription');
        // 小窗期间后台自动连播会把 bvid/cid 等字段改写成 nextPlay 之后的
        // 那个视频，而 args 仍是进入小窗时的旧快照；展开回大窗要按当前
        // 正在播的视频重建页面，否则会跳回列表创建时打开的那个视频。
        videoDetailController.syncArgsWithPlayingVideo();
        final args = Map<String, dynamic>.from(videoDetailController.args);
        final progress =
            plPlayerController?.positionInMilliseconds ??
            videoDetailController.playedTime?.inMilliseconds;
        if (progress != null) {
          args['progress'] = progress;
        }
        args['fromPip'] = true;

        _isEnteringPipMode = false;
        Get.toNamed('/videoV', arguments: args);
      },
    );

    _logSponsorBlock('PiP started, positionSubscription preserved');
  }

  /// 视频页被 pop 时：先尝试进入应用内小窗，再交给播放器处理返回
  void _onPopInvokedWithResult(bool didPop, Object? result) {
    final returningToVideoPage =
        VideoStackManager.getCount() > 1 &&
        Get.previousRoute.startsWith('/video');
    if (didPop) {
      if (Platform.isAndroid) {
        // 返回时立即清空 Auto-PiP 状态，切断系统自动进入的时机，防止误触
        plPlayerController?.disableAutoEnterPip();
      }
      _startInAppPipIfNeeded();
    }
    videoDetailController.plPlayerController.onPopInvokedWithResult(
      didPop,
      result,
      // 本页被 pop 但下层仍是另一个视频页时，播放器单例的 owner 会在
      // didPopNext 中切回可见页面；这里不能再由旧页面去 pause 共享播放器
      pauseOnPop: !_isEnteringPipMode && !returningToVideoPage,
      // 进入应用内小窗后页面会被销毁，但播放仍在继续，通知栏/耳机的
      // 上一集/下一集必须继续命中本页的 intro controller，不能在此清掉。
      preservePlayCallBack: _isEnteringPipMode,
    );
  }

  /// 交接时仍保存进度、释放旧页面引用，但不能暂停共享播放器。
  void _handleInAppPipCloseCleanup({required bool transferringPlayback}) {
    if (videoDetailController.plPlayerController.isCloseAll) {
      return;
    }
    if (Platform.isAndroid && !videoDetailController.setSystemBrightness) {
      ScreenBrightnessPlatform.instance.resetApplicationScreenBrightness();
    }
    PlPlayerController.setPlayCallBack(null);
    videoPlayerServiceHandler?.onVideoDetailDispose(heroTag);
    plPlayerController ??= videoDetailController.plPlayerController;
    if (plPlayerController != null) {
      if (videoDetailController.isFileSource) {
        videoDetailController.playedTime = Duration(
          milliseconds: plPlayerController!.positionInMilliseconds,
        );
        videoDetailController.cacheLocalProgress();
      }
      videoDetailController.makeHeartBeat();
      if (mounted) {
        if (transferringPlayback) return;
        // owner 页面仍在路由栈内，只能暂停：dispose 会消耗页面持有的
        // _playerCount，返回后 setDataSource 会因计数为 0 静默中止，
        // 播放器区域永久黑屏且失去交互
        plPlayerController!.pause();
        // 按 X 是明确的停止意图，改写快照使返回后保持暂停而非续播
        videoDetailController.playerStatus = PlayerStatus.paused;
      } else {
        plPlayerController!.dispose();
      }
    } else {
      PlPlayerController.updatePlayCount();
    }
  }

  bool get isFullScreen =>
      videoDetailController.plPlayerController.isFullScreen.value;

  bool get _shouldShowSeasonPanel {
    if (videoDetailController.isFileSource ||
        isPortrait ||
        !videoDetailController.plPlayerController.horizontalSeasonPanel) {
      return false;
    }
    if (videoDetailController.isUgc) {
      return ugcIntroController.videoDetail.value.hasSeasonOrParts;
    }
    return pgcIntroController.pgcItem.hasEpisodesOrSeasons;
  }

  final videoReplyPanelKey = GlobalKey();
  final videoRelatedKey = GlobalKey();
  final videoIntroKey = GlobalKey();

  @override
  void initState() {
    super.initState();

    VideoStackManager.increment(); // 追踪视频页面层级

    // GetX 已注册同一 tag 且实例有效时，Get.put 返回旧实例并丢弃新建的
    // candidate；candidate 构造时会调用 PlPlayerController.getInstance()。
    // 普通导航保持原有计数；只有确认处于同视频小窗恢复时才回收这条引用。
    final candidate = VideoDetailController();
    videoDetailController = Get.put(candidate, tag: heroTag);
    final bool reusedCandidate = !identical(candidate, videoDetailController);

    // 复用了仍注册中的 controller 时 onInit 不会再执行，小窗恢复需要在这里
    // 接管：同视频同上下文时不能暂停播放器，后续 playerInit 也不能重新 open。
    // listener 由紧随其后的 videoSourceInit 统一挂载，这里不重复注册。
    if (reusedCandidate &&
        Get.arguments['fromPip'] == true &&
        PipOverlayService.isInPipMode) {
      final String? pipContextKey = PipOverlayService.contextKeyFromArgs(
        Get.arguments,
      );
      if (PipOverlayService.savedVideoContextKey == pipContextKey) {
        PlPlayerController.releaseExtraPlayerCount();
        // 进入小窗时简介等附加控制器被置为保活。恢复的若是同一个
        // controller，这些实例不会被新建，必须在这里复位，否则其
        // onClose 会一直跳过清理。
        for (final key in const ['reply', 'intro']) {
          final ctrl = PipOverlayService.getAdditionalController(key);
          try {
            ctrl?.isEnteringPip = false;
          } catch (_) {}
        }
        videoDetailController
          ..isRestoringFromPip = true
          ..isEnteringPip = false
          ..videoState.value = true
          ..autoPlay = true;
        PipOverlayService.stopPip(
          callOnClose: false,
          immediate: true,
          targetContextKey: pipContextKey,
        );
      }
    }

    introController = _initIntroCtr();

    _setPlayCallBack();

    if (videoDetailController.removeSafeArea) {
      hideSystemBar();
    }

    if (videoDetailController.showReply) {
      _videoReplyController = Get.put(
        VideoReplyController(heroTag: heroTag),
        tag: heroTag,
      );
    }

    videoSourceInit();

    addObserverMobile(this);
  }

  // 获取视频资源，初始化播放器
  void videoSourceInit() {
    // 小窗恢复时仍需拉取画质/字幕等元数据；播放器侧的恢复守卫会让首次
    // playerInit 只接管现有实例，不会再次 setDataSource/open
    videoDetailController.queryVideoUrl(autoFullScreenFlag: true);
    if (videoDetailController.autoPlay) {
      plPlayerController = videoDetailController.plPlayerController;
      plPlayerController!
        ..addStatusLister(playerListener)
        ..addPositionListener(positionListener);
    }
  }

  void positionListener(Duration position) {
    videoDetailController.playedTime = position;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final isResume = state == .resumed;
    final ctr = videoDetailController.plPlayerController..visible = isResume;
    if (isResume) {
      if (videoPlayerServiceHandler case final handler?) {
        handler.restoreMediaSession(
          position: Duration(
            milliseconds: ctr.positionInMilliseconds,
          ),
          speed: ctr.playbackSpeed,
          playing: ctr.playerStatus.isPlaying,
          buffering: ctr.isBuffering.value,
        );
      }
      if (!ctr.showDanmaku) {
        introController.startTimer();
        ctr.showDanmaku = true;
      }
    } else if (state == .paused || state == .detached) {
      // paused 已覆盖常规后台路径; detached 是防御性补充,
      // 确保页面被系统回收前一定停掉在线人数轮询
      introController.cancelTimer();
      ctr.showDanmaku = false;
    }
  }

  void _setPlayCallBack() {
    // 单一注册路径：playOwner（上游，供 audio_handler 解析 intro controller）
    // 与 skip 回调（本地，供耳机/媒体通知切集）必须一起注册。
    // 若这里漏掉 skip，会把它清成 null，导致耳机切集静默失效。
    // 闭包延迟求值：introController 的分页 controller 可能尚未 Get.put，
    // 直接取属性会触发 LateInitializationError。
    PlPlayerController.setPlayCallBack(
      playCallBack,
      playOwner: (tag: heroTag, type: introController.runtimeType),
      skipToNext: () => introController.nextPlay(),
      skipToPrevious: () => introController.prevPlay(),
    );
    videoPlayerServiceHandler?.shouldKeepAlive = () =>
        plPlayerController?.wantsPlayback ?? false;
  }

  Future<void>? playCallBack() {
    if (!isShowing) {
      plPlayerController
        ?..addStatusLister(playerListener)
        ..addPositionListener(positionListener);
    }
    return plPlayerController?.play();
  }

  // 播放器状态监听
  Future<void> playerListener(PlayerStatus status) async {
    _overlayContext?.refresh();

    final positions = videoDetailController.nestedScrollController.positions;
    if (positions.isNotEmpty) {
      final position = positions.single as NestedScrollPosition;
      if (status.isPlaying) position.localJumpTo(0);
      position.applyContentDimensions(
        position.minScrollExtent,
        position.maxScrollExtent + videoDetailController.lastPinnedHeight,
      );
    }

    if (status.isCompleted) {
      try {
        if (videoDetailController
                .steinEdgeInfo
                ?.edges
                ?.questions
                ?.firstOrNull
                ?.choices
                ?.isNotEmpty ==
            true) {
          videoDetailController.showSteinEdgeInfo.value = true;
          return;
        }
      } catch (_) {}

      bool exitFlag = true;

      /// 顺序播放 列表循环
      if (shutdownTimerService.isWaiting) {
        shutdownTimerService.handleWaiting();
      } else {
        switch (plPlayerController!.playRepeat) {
          case PlayRepeat.singleCycle:
            exitFlag = false;
            introController.replayCurrent();
          case PlayRepeat.listOrder:
          case PlayRepeat.listCycle:
          case PlayRepeat.autoPlayRelated:
            exitFlag = !introController.nextPlay();
          case PlayRepeat.pause:
        }
      }

      if (exitFlag) {
        videoPlayerServiceHandler?.endTransition(playing: false);
        if (autoExitFullscreen) {
          plPlayerController!.triggerFullScreen(status: false);
          if (plPlayerController!.controlsLock.value) {
            plPlayerController!.onLockControl(false);
          }
        } else {
          if (plPlayerController!.controlsLock.value &&
              (!Platform.isAndroid || !AndroidHelper.isPipMode)) {
            plPlayerController!.onLockControl(false);
          }
        }
      }
    }
  }

  // 继续播放或重新播放
  void continuePlay() {
    plPlayerController!.play();
  }

  /// 未开启自动播放时触发播放
  Future<void>? handlePlay() {
    if (!videoDetailController.isFileSource) {
      if (videoDetailController.isQuerying) {
        if (kDebugMode) debugPrint('handlePlay: querying');
        return null;
      }
      if (videoDetailController.videoUrl == null ||
          videoDetailController.audioUrl == null) {
        if (kDebugMode) {
          debugPrint('handlePlay: videoUrl/audioUrl not initialized');
        }
        videoDetailController.queryVideoUrl();
        return null;
      }
    }
    final plPlayerController = this.plPlayerController =
        videoDetailController.plPlayerController;
    videoDetailController.autoPlay = true;
    plPlayerController
      ..addStatusLister(playerListener)
      ..addPositionListener(positionListener);
    if (plPlayerController.preInitPlayer) {
      if (plPlayerController.autoEnterFullScreen) {
        plPlayerController.triggerFullScreen();
      }
      return plPlayerController.play();
    } else {
      return videoDetailController.playerInit(
        autoplay: true,
        autoFullScreenFlag: true,
      );
    }
  }

  @override
  void dispose() {
    _clearOverlay();
    VideoStackManager.decrement(); // 减少视频页面层级追踪
    final isInAppPip = PipOverlayService.isInPipMode;

    // 应用内小窗是在 pop 本页时开启的，因此小窗运行期间本页必然被销毁。
    // 此时不能摘掉播放监听：小窗内容(PipMiniVideoContent)自身不注册状态
    // 监听，摘掉之后 stream.completed 就再没人接——播放停在片尾，无人调用
    // introController.nextPlay() 连播下一集，过渡态兜底到期还会把前台服务与
    // 唤醒锁一并收走，后台表现为"卡住"。改为移交给小窗会话保管，
    // 由 PipOverlayService.stopPip 在小窗结束时统一摘除。
    if (PipOverlayService.shouldHandOverListeners(
      inPipMode: PipOverlayService.isInPipMode,
      savedControllerMatches: PipOverlayService.isSavedVideoController(
        videoDetailController,
      ),
      hasPlayer: plPlayerController != null,
    )) {
      PipOverlayService.adoptPlaybackListeners(
        plPlayerController: plPlayerController!,
        onStatus: playerListener,
        onPosition: positionListener,
      );
    } else {
      plPlayerController
        ?..removeStatusLister(playerListener)
        ..removePositionListener(positionListener);
    }

    Get.delete<HorizontalMemberPageController>(
      tag: videoDetailController.heroTag,
    );

    // 小窗仍在运行时不关掉简介的定时器，返回页面时还要用
    if (!videoDetailController.isFileSource &&
        !isInAppPip &&
        !_isEnteringPipMode) {
      if (videoDetailController.isUgc) {
        ugcIntroController
          ..cancelTimer()
          ..videoDetail.close();
      } else {
        pgcIntroController.cancelTimer();
      }
    }

    if (!videoDetailController.removeSafeArea) {
      showSystemBar();
    }

    if (!videoDetailController.plPlayerController.isCloseAll) {
      if (isInAppPip || _isEnteringPipMode) {
        // 小窗持有播放器，页面只留下心跳，不能 dispose
        videoDetailController.makeHeartBeat();
      } else {
        videoPlayerServiceHandler?.onVideoDetailDispose(heroTag);
        if (plPlayerController != null) {
          videoDetailController.makeHeartBeat();
          plPlayerController!.dispose();
        } else {
          PlPlayerController.updatePlayCount();
        }
      }
    }
    removeObserverMobile(this);

    super.dispose();
  }

  @override
  // 离开当前页面时
  void didPushNext() {
    super.didPushNext();
    isShowing = false;

    removeObserverMobile(this);

    if (Platform.isAndroid && !videoDetailController.setSystemBrightness) {
      ScreenBrightnessPlatform.instance.resetApplicationScreenBrightness();
    }

    introController.cancelTimer();

    // 计算是否要进入应用内小窗：正在播放 + 非全屏 + 通过各项检查
    final playerStatusBeforePush = plPlayerController?.playerStatus;
    final bool willStartPip =
        plPlayerController != null &&
        playerStatusBeforePush?.isPlaying == true &&
        !plPlayerController!.isFullScreen.value &&
        _shouldStartInAppPip(isPushingRoute: true);

    // 进入小窗或已在小窗时必须保活，否则播放器会被暂停/清理
    final bool shouldKeepAlive =
        _isEnteringPipMode || PipOverlayService.isInPipMode || willStartPip;

    videoDetailController
      ..videoState.value = false
      ..playerStatus = willStartPip
          ? PlayerStatus.playing
          : playerStatusBeforePush
      ..brightness = plPlayerController?.brightness.value;

    if (shouldKeepAlive) {
      _logSponsorBlock(
        'didPushNext() preserving blockListener (entering PiP or in PiP mode)',
      );
    } else {
      _logSponsorBlock('didPushNext() cancelling blockListener');
      videoDetailController.cancelBlockListener();
    }

    if (plPlayerController != null) {
      videoDetailController.makeHeartBeat();
      if (shouldKeepAlive) {
        // The hidden video page remains the owner of automatic list playback
        // while the in-app PiP overlay is active. Keep the listeners attached
        // so completion can still call introController.nextPlay() in the
        // background; removing them here leaves the PiP player stuck at EOF.
        if (willStartPip) {
          _startInAppPipIfNeeded(isPushingRoute: true);
        }
      } else {
        plPlayerController!
          ..removeStatusLister(playerListener)
          ..removePositionListener(positionListener);
        // 只有在确定不进入小窗时才暂停播放
        plPlayerController!.pause();
      }
    }
  }

  @override
  // 返回当前页面时
  void didPopNext() {
    super.didPopNext();

    if (videoDetailController.plPlayerController.isCloseAll) {
      return;
    }

    isShowing = true;

    addObserverMobile(this);

    // local 的实例可能指向已被销毁的单例，刷新它
    if (plPlayerController != videoDetailController.plPlayerController) {
      plPlayerController = videoDetailController.plPlayerController;
    }

    plPlayerController?.isLive = false;

    // 从应用内小窗返回：关闭小窗，把播放控制权交回本页
    if (PipOverlayService.isInPipMode) {
      // 用 controller 的实时状态推导上下文 key：小窗期间后台自动连播会改写
      // bvid/cid，`args` 却停留在进入小窗时的旧视频上，拿它比对会把"同一
      // 视频"误判成"别的视频"而走销毁式关闭（暂停 + 重开媒体）。
      final String? targetContextKey =
          PipOverlayService.contextKeyFromController(videoDetailController);
      if (PipOverlayService.savedVideoContextKey == targetContextKey) {
        // 小窗播的就是本页视频：非销毁式关闭，保留播放器供本页续用。
        // callOnClose 会 pause，而本页随后会再次 playerInit 重新 open，
        // 因此这里标记恢复流程，让 playerInit 只接管现有实例。
        _logSponsorBlock('didPopNext() closing PiP for same video');
        videoDetailController.isRestoringFromPip = true;
        PipOverlayService.stopPip(
          callOnClose: false,
          targetContextKey: targetContextKey,
        );
      } else {
        // 续播时由 setDataSource 负责中断旧媒体。手动 pause 异步释放
        // 音频焦点，可能在目标视频已开始播放后才完成。
        _logSponsorBlock('didPopNext() closing PiP for different video');
        PipOverlayService.stopPip(
          immediate: true,
          transferringPlayback: videoDetailController.autoPlay &&
              videoDetailController.playerStatus == PlayerStatus.playing,
        );
      }
      _resetEnteringPipFlags();
    } else if (_isEnteringPipMode || videoDetailController.isEnteringPip) {
      // 曾尝试进小窗但被抢占/中止，复位标志避免 controller 卡在"小窗中"状态
      _resetEnteringPipFlags();
    }

    // 视频页返回时，若直播小窗仍在运行，也需关闭
    if (LivePipOverlayService.isInPipMode) {
      LivePipOverlayService.stopLivePip(callOnClose: true, immediate: true);
    }

    if (videoDetailController.plPlayerController.playerStatus.isPlaying &&
        videoDetailController.playerStatus != PlayerStatus.playing &&
        !videoDetailController.isRestoringFromPip) {
      videoDetailController.plPlayerController.pause();
    }

    _setPlayCallBack();

    introController.startTimer();

    if (mounted &&
        Platform.isAndroid &&
        !videoDetailController.setSystemBrightness) {
      if (videoDetailController.brightness != null) {
        plPlayerController?.brightness.value =
            videoDetailController.brightness!;
        if (videoDetailController.brightness != -1.0) {
          ScreenBrightnessPlatform.instance.setApplicationScreenBrightness(
            videoDetailController.brightness!,
          );
        } else {
          ScreenBrightnessPlatform.instance.resetApplicationScreenBrightness();
        }
      } else {
        ScreenBrightnessPlatform.instance.resetApplicationScreenBrightness();
      }
    }

    plPlayerController
      ?..addStatusLister(playerListener)
      ..addPositionListener(positionListener);
    if (videoDetailController.autoPlay) {
      videoDetailController.playerInit(
        autoplay: videoDetailController.playerStatus?.isPlaying ?? false,
      );
    } else if (videoDetailController.plPlayerController.preInitPlayer &&
        !videoDetailController.isQuerying &&
        videoDetailController.videoUrl != null) {
      videoDetailController.playerInit();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (videoDetailController.removeSafeArea) {
      padding = .zero;
    } else {
      padding = MediaQuery.viewPaddingOf(context);
    }

    theme = videoDetailController.plPlayerController.darkVideoPage
        ? ThemeUtils.darkTheme
        : Theme.of(context);
  }

  bool removeAppBar(bool isFullScreen) =>
      PlatformUtils.isDesktop ||
      videoDetailController.removeSafeArea ||
      (isWindowMode && isFullScreen && !isPortrait);

  Widget _buildAppBar() {
    final scrollRatio = videoDetailController.scrollRatio.value;
    final brightness = colorScheme.brightness;
    final Brightness statusBarBrightness;
    final Brightness statusBarIconBrightness;
    final backgroundColor = isPortrait && scrollRatio > 0
        ? Color.lerp(Colors.black, colorScheme.surface, scrollRatio)!
        : Colors.black;
    if (isPortrait && scrollRatio >= 0.5) {
      statusBarBrightness = brightness;
      statusBarIconBrightness = brightness.reverse;
    } else {
      statusBarBrightness = .dark;
      statusBarIconBrightness = .light;
    }
    return SimpleAppBar(
      height: padding.top,
      backgroundColor: backgroundColor,
      brightness: brightness,
      statusBarBrightness: statusBarBrightness,
      statusBarIconBrightness: statusBarIconBrightness,
    );
  }

  double _pinnedHeaderSliverHeightBuilder(double viewportDimension) {
    if (!isShowing) return videoDetailController.lastPinnedHeight;
    final isFullScreen = this.isFullScreen;
    return videoDetailController.lastPinnedHeight = isFullScreen || !isPortrait
        ? viewportDimension
        : (plPlayerController?.playerStatus.isPlaying ?? false)
        ? videoDetailController.minVideoHeight
        : kToolbarHeight;
  }

  List<Widget> _headerSliverBuilder(bool isPipMode) {
    return [
      VideoHeader(
        padding: padding,
        isVertical: videoDetailController.isVertical.value,
        isFullScreen: isFullScreen || !isPortrait || isPipMode,
        callback: videoDetailController.onSetVideoConstraints,
        child: videoPlayer(),
      ),
    ];
  }

  Widget _layoutV(bool isPipMode) {
    final isFullScreen = this.isFullScreen;
    return VideoVLayout(
      padding: padding,
      isFullScreen: isFullScreen,
      appBar: PlatformUtils.isDesktop ? null : Obx(_buildAppBar),
      body: ExtendedNestedScrollView(
        onlyOneScrollInBody: true,
        physics: platformClampingPhysics,
        key: videoDetailController.nestedKey,
        controller: videoDetailController.nestedScrollController,
        scrollBehavior: const NoOverscrollIndicator(),
        pinnedHeaderSliverHeightBuilder: _pinnedHeaderSliverHeightBuilder,
        headerSliverBuilder: (_, _) => _headerSliverBuilder(isPipMode),
        body: MiniScaffold(
          key: videoDetailController.childKey,
          body: Column(
            children: [
              buildTabBar(onTap: videoDetailController.animToTop),
              Expanded(
                child: tabBarView(
                  hitTestBehavior: .translucent,
                  controller: videoDetailController.tabCtr,
                  children: [
                    videoIntro(needCtr: false),
                    if (videoDetailController.showReply)
                      videoReplyPanel(isNested: true),
                    if (_shouldShowSeasonPanel) seasonPanel,
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  BuildContext? _overlayContext;
  void _clearOverlay() {
    _overlayContext = null;
  }

  Widget _buildOverlayToolBar(BuildContext context) {
    _overlayContext = context;
    final IconData icon;
    final String playStat;
    if (videoDetailController.playedTime == null) {
      icon = Icons.play_arrow_rounded;
      playStat = '立即';
    } else if (plPlayerController!.isCompleted) {
      icon = CustomIcons.replay_rounded;
      playStat = '重新';
    } else {
      icon = Icons.play_arrow_rounded;
      playStat = '继续';
    }
    final playBtn = Row(
      spacing: 2,
      mainAxisSize: .min,
      children: [
        Icon(icon, color: colorScheme.primary),
        Text(
          '$playStat播放',
          style: TextStyle(color: colorScheme.primary),
        ),
      ],
    );
    return PlayerOverlayLayout(
      onPlay: _overlayPlay,
      color: colorScheme.surface,
      onScrollRatioChanged: videoDetailController.scrollRatio.call,
      leading: Row(
        mainAxisSize: .min,
        children: [
          SizedBox(
            width: 42,
            height: 34,
            child: IconButton(
              tooltip: '返回',
              icon: Icon(
                FontAwesomeIcons.arrowLeft,
                size: 15,
                color: colorScheme.onSurface,
              ),
              onPressed: Get.back,
            ),
          ),
          SizedBox(
            width: 42,
            height: 34,
            child: IconButton(
              tooltip: '返回主页',
              icon: Icon(
                FontAwesomeIcons.house,
                size: 15,
                color: colorScheme.onSurface,
              ),
              onPressed: videoDetailController.plPlayerController.onCloseAll,
            ),
          ),
        ],
      ),
      content: playBtn,
      action: videoDetailController.playedTime == null
          ? _moreBtn(colorScheme.onSurface)
          : SizedBox(
              width: 42,
              height: 34,
              child: IconButton(
                tooltip: "更多设置",
                style: const ButtonStyle(
                  padding: WidgetStatePropertyAll(.zero),
                ),
                onPressed: () =>
                    videoDetailController.onShowSettingSheet?.call(),
                icon: Icon(
                  Icons.more_vert_outlined,
                  size: 19,
                  color: colorScheme.onSurface,
                ),
              ),
            ),
    );
  }

  void _overlayPlay() {
    if (!videoDetailController.isFileSource) {
      if (videoDetailController.isQuerying) {
        if (kDebugMode) {
          debugPrint('handlePlay: querying');
        }
        return;
      }
      if (videoDetailController.videoUrl == null ||
          videoDetailController.audioUrl == null) {
        if (kDebugMode) {
          debugPrint('handlePlay: videoUrl/audioUrl not initialized');
        }
        videoDetailController.queryVideoUrl();
        return;
      }
    }
    if (plPlayerController == null ||
        videoDetailController.playedTime == null) {
      handlePlay();
    } else {
      plPlayerController!.onDoubleTapCenter();
    }
  }

  /// [HL]
  // Widget get childWhenDisabledLandscape => Obx(
  //   () {
  //     final isFullScreen = this.isFullScreen;
  //     return SimpleScaffold(
  //       appBar: removeAppBar(isFullScreen)
  //           ? null
  //           : SimpleAppBar(
  //               height: padding.top,
  //               brightness: colorScheme.brightness,
  //             ),
  //       body: Padding(
  //         padding: isFullScreen
  //             ? EdgeInsets.zero
  //             : padding.copyWith(top: 0, bottom: 0),
  //         child: childWhenDisabledLandscapeInner(isFullScreen),
  //       ),
  //     );
  //   },
  // );

  // Widget childSplit(double ratio) {
  //   final double videoHeight = maxHeight - padding.vertical;
  //   final double width = videoHeight * ratio;
  //   final videoWidth = isFullScreen ? maxWidth : width;
  //   final introWidth = maxWidth - width - padding.horizontal;
  //   return Row(
  //     crossAxisAlignment: CrossAxisAlignment.start,
  //     children: [
  //       SizedBox(
  //         width: videoWidth,
  //         height: videoHeight,
  //         child: videoPlayer(
  //           width: videoWidth,
  //           height: videoHeight,
  //         ),
  //       ),
  //       Offstage(
  //         offstage: isFullScreen,
  //         child: SizedBox(
  //           width: introWidth,
  //           height: maxHeight - padding.top,
  //           child: MiniScaffold(
  //             key: videoDetailController.childKey,
  //             body: Column(
  //               crossAxisAlignment: CrossAxisAlignment.start,
  //               children: [
  //                 buildTabBar(),
  //                 Expanded(
  //                   child: tabBarView(
  //                     controller: videoDetailController.tabCtr,
  //                     children: [
  //                       videoIntro(
  //                         width: introWidth,
  //                         height: maxHeight,
  //                       ),
  //                       if (videoDetailController.showReply) videoReplyPanel(),
  //                       if (_shouldShowSeasonPanel) seasonPanel,
  //                     ],
  //                   ),
  //                 ),
  //               ],
  //             ),
  //           ),
  //         ),
  //       ),
  //     ],
  //   );
  // }

  // Widget childWhenDisabledLandscapeInner(bool isFullScreen) {
  //   if (enableVerticalExpand) {
  //     return Obx(() {
  /// [HLV]
  //       if (videoDetailController.isVertical.value && !isPortrait) {
  //         final double videoHeight = maxHeight - padding.vertical;
  //         final double width = videoHeight / Style.aspectRatio16x9;
  //         final videoWidth = isFullScreen ? maxWidth : width;
  //         final introWidth = (maxWidth - padding.horizontal - width) / 2;
  //         final introHeight = maxHeight - padding.top;
  //         return Row(
  //           crossAxisAlignment: CrossAxisAlignment.start,
  //           children: [
  //             Offstage(
  //               offstage: isFullScreen,
  //               child: SizedBox(
  //                 width: introWidth,
  //                 height: introHeight,
  //                 child: videoIntro(
  //                   width: introWidth,
  //                   height: introHeight,
  //                 ),
  //               ),
  //             ),
  //             SizedBox(
  //               width: videoWidth,
  //               height: videoHeight,
  //               child: videoPlayer(
  //                 width: videoWidth,
  //                 height: videoHeight,
  //               ),
  //             ),
  //             Offstage(
  //               offstage: isFullScreen,
  //               child: SizedBox(
  //                 width: introWidth,
  //                 height: introHeight,
  //                 child: MiniScaffold(
  //                   key: videoDetailController.childKey,
  //                   body: Column(
  //                     children: [
  //                       buildTabBar(showIntro: false),
  //                       Expanded(
  //                         child: tabBarView(
  //                           controller: videoDetailController.tabCtr,
  //                           children: [
  //                             if (videoDetailController.showReply)
  //                               videoReplyPanel(),
  //                             if (_shouldShowSeasonPanel) seasonPanel,
  //                           ],
  //                         ),
  //                       ),
  //                     ],
  //                   ),
  //                 ),
  //               ),
  //             ),
  //           ],
  //         );
  //       }

  //       return _childWhenDisabledLandscapeInner(isFullScreen);
  //     });
  //   }
  //   return _childWhenDisabledLandscapeInner(isFullScreen);
  // }

  /// [HLH]
  // Widget _childWhenDisabledLandscapeInner(bool isFullScreen) {
  //   double width =
  //       clampDouble(maxHeight / maxWidth * 1.08, 0.5, 0.7) * maxWidth;
  //   if (maxWidth >= 560) {
  //     width = maxWidth - clampDouble(maxWidth - width, 280, 425);
  //   }
  //   final videoWidth = isFullScreen ? maxWidth : width;
  //   final double height = width / Style.aspectRatio16x9;
  //   final videoHeight = isFullScreen
  //       ? maxHeight - (isWindowMode && !isPortrait ? 0 : padding.top)
  //       : height;
  //   if (height > maxHeight) {
  //     return childSplit(Style.aspectRatio16x9);
  //   }
  //   final introHeight = maxHeight - height - padding.top;
  //   final showIntro =
  //       videoDetailController.isUgc && videoDetailController.showRelatedVideo;
  //   return Row(
  //     crossAxisAlignment: CrossAxisAlignment.start,
  //     children: [
  //       Column(
  //         crossAxisAlignment: CrossAxisAlignment.start,
  //         children: [
  //           SizedBox(
  //             width: videoWidth,
  //             height: videoHeight,
  //             child: videoPlayer(
  //               width: videoWidth,
  //               height: videoHeight,
  //             ),
  //           ),
  //           if (!videoDetailController.isFileSource)
  //             Offstage(
  //               offstage: isFullScreen,
  //               child: SizedBox(
  //                 width: width,
  //                 height: introHeight,
  //                 child: videoIntro(
  //                   width: width,
  //                   height: introHeight,
  //                   needRelated: false,
  //                   needCtr: false,
  //                 ),
  //               ),
  //             ),
  //         ],
  //       ),
  //       Offstage(
  //         offstage: isFullScreen,
  //         child: SizedBox(
  //           width: maxWidth - width - padding.horizontal,
  //           height: maxHeight - padding.top,
  //           child: MiniScaffold(
  //             key: videoDetailController.childKey,
  //             body: Column(
  //               crossAxisAlignment: CrossAxisAlignment.start,
  //               children: [
  //                 buildTabBar(
  //                   introText: '相关视频',
  //                   showIntro: videoDetailController.isFileSource
  //                       ? true
  //                       : showIntro,
  //                 ),
  //                 Expanded(
  //                   child: tabBarView(
  //                     controller: videoDetailController.tabCtr,
  //                     children: [
  //                       if (videoDetailController.isFileSource)
  //                         localIntroPanel()
  //                       else if (showIntro)
  //                         KeepAliveWrapper(
  //                           child: CustomScrollView(
  //                             key: const PageStorageKey(CommonIntroController),
  //                             controller:
  //                                 videoDetailController.effectiveIntroScrollCtr,
  //                             slivers: [
  //                               RelatedVideoPanel(
  //                                 key: videoRelatedKey,
  //                                 heroTag: heroTag,
  //                               ),
  //                             ],
  //                           ),
  //                         ),
  //                       if (videoDetailController.showReply) videoReplyPanel(),
  //                       if (_shouldShowSeasonPanel) seasonPanel,
  //                     ],
  //                   ),
  //                 ),
  //               ],
  //             ),
  //           ),
  //         ),
  //       ),
  //     ],
  //   );
  // }

  // Widget get childWhenDisabledAlmostSquare => Obx(() {
  //   final isFullScreen = this.isFullScreen;
  //   return SimpleScaffold(
  //     appBar: removeAppBar(isFullScreen)
  //         ? null
  //         : SimpleAppBar(
  //             height: padding.top,
  //             brightness: colorScheme.brightness,
  //           ),
  //     body: Padding(
  //       padding: isFullScreen
  //           ? EdgeInsets.zero
  //           : padding.copyWith(top: 0, bottom: 0),
  //       child: childWhenDisabledAlmostSquareInner(isFullScreen),
  //     ),
  //   );
  // });

  // Widget childWhenDisabledAlmostSquareInner(bool isFullScreen) {
  //   if (enableVerticalExpand) {
  //     return Obx(
  //       () {
  /// [HSV]
  //         if (videoDetailController.isVertical.value && !isPortrait) {
  //           return childSplit(9 / 16);
  //         }

  //         return _childWhenDisabledAlmostSquareInner(isFullScreen);
  //       },
  //     );
  //   }

  //   return _childWhenDisabledAlmostSquareInner(isFullScreen);
  // }

  /// [HSH]
  // Widget _childWhenDisabledAlmostSquareInner(bool isFullScreen) {
  //   final shouldShowSeasonPanel = _shouldShowSeasonPanel;
  //   final double height = maxHeight / 2.5;
  //   final videoHeight = isFullScreen
  //       ? maxHeight - (isWindowMode && !isPortrait ? 0 : padding.top)
  //       : height;
  //   final bottomHeight = maxHeight - height - padding.top;
  //   return Column(
  //     crossAxisAlignment: CrossAxisAlignment.start,
  //     children: [
  //       SizedBox(
  //         width: maxWidth,
  //         height: videoHeight,
  //         child: videoPlayer(
  //           width: maxWidth,
  //           height: videoHeight,
  //         ),
  //       ),
  //       Offstage(
  //         offstage: isFullScreen,
  //         child: SizedBox(
  //           width: maxWidth - padding.horizontal,
  //           height: bottomHeight,
  //           child: MiniScaffold(
  //             key: videoDetailController.childKey,
  //             body: Column(
  //               crossAxisAlignment: CrossAxisAlignment.start,
  //               children: [
  //                 buildTabBar(needIndicator: false),
  //                 Expanded(
  //                   child: Row(
  //                     crossAxisAlignment: CrossAxisAlignment.start,
  //                     children: [
  //                       Expanded(
  //                         child: videoIntro(
  //                           width: () {
  //                             double flex = 1;
  //                             if (videoDetailController.showReply) flex++;
  //                             if (shouldShowSeasonPanel) flex++;
  //                             return maxWidth / flex;
  //                           }(),
  //                           height: bottomHeight,
  //                         ),
  //                       ),
  //                       if (videoDetailController.showReply)
  //                         Expanded(child: videoReplyPanel()),
  //                       if (shouldShowSeasonPanel) Expanded(child: seasonPanel),
  //                     ],
  //                   ),
  //                 ),
  //               ],
  //             ),
  //           ),
  //         ),
  //       ),
  //     ],
  //   );
  // }

  Widget manualPlayerWidget(double height) => Obx(() {
    if (!videoDetailController.autoPlay) {
      return Stack(
        children: [
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            height: kToolbarHeight,
            child: Row(
              children: [
                SizedBox(
                  width: 42,
                  height: 34,
                  child: IconButton(
                    tooltip: '返回',
                    icon: const Icon(
                      FontAwesomeIcons.arrowLeft,
                      size: 15,
                      color: Colors.white,
                      shadows: [
                        Shadow(
                          blurRadius: 1.5,
                          color: Colors.black,
                        ),
                      ],
                    ),
                    onPressed: Get.back,
                  ),
                ),
                SizedBox(
                  width: 42,
                  height: 34,
                  child: IconButton(
                    tooltip: '返回主页',
                    icon: const Icon(
                      FontAwesomeIcons.house,
                      size: 15,
                      color: Colors.white,
                      shadows: [
                        Shadow(
                          blurRadius: 1.5,
                          color: Colors.black,
                        ),
                      ],
                    ),
                    onPressed:
                        videoDetailController.plPlayerController.onCloseAll,
                  ),
                ),
                const Spacer(),
                _moreBtn(
                  Colors.white,
                  shadows: const [
                    Shadow(
                      blurRadius: 1.5,
                      color: Colors.black,
                    ),
                  ],
                ),
              ],
            ),
          ),
          Positioned(
            right: 12,
            top: height - 70,
            child: const PlayIcon(),
          ),
        ],
      );
    }
    return const SizedBox.shrink();
  });

  Widget _moreBtn(Color color, {List<Shadow>? shadows}) => PopupMenuButton(
    icon: Icon(
      size: 22,
      Icons.more_vert,
      color: color,
      shadows: shadows,
    ),
    itemBuilder: (BuildContext context) => <PopupMenuEntry>[
      PopupMenuItem(
        onTap: introController.viewLater,
        child: const Text('稍后再看'),
      ),
      if (videoDetailController.epId == null)
        PopupMenuItem(
          onTap: () => videoDetailController.showNoteList(context),
          child: const Text('查看笔记'),
        ),
      if (!videoDetailController.isFileSource)
        PopupMenuItem(
          onTap: () => videoDetailController.onDownload(this.context),
          child: const Text('缓存视频'),
        ),
      if (videoDetailController.cover.value.isNotEmpty)
        PopupMenuItem(
          onTap: () =>
              ImageUtils.downloadImg([videoDetailController.cover.value]),
          child: const Text('保存封面'),
        ),
      if (!videoDetailController.isFileSource && videoDetailController.isUgc)
        PopupMenuItem(
          onTap: videoDetailController.toAudioPage,
          child: const Text('听音频'),
        ),
      PopupMenuItem(
        onTap: () {
          if (!Accounts.main.isLogin) {
            SmartDialog.showToast('账号未登录');
          } else {
            PageUtils.reportVideo(videoDetailController.aid);
          }
        },
        child: const Text('举报'),
      ),
    ],
  );

  Widget plPlayer({
    bool isPipMode = false,
  }) => popScope(
    key: videoDetailController.videoPlayerKey,
    canPop:
        !isFullScreen &&
        !videoDetailController.plPlayerController.isDesktopPip &&
        (videoDetailController.horizontalScreen || isPortrait),
    onPopInvokedWithResult: _onPopInvokedWithResult,
    child: Obx(
      () =>
          !videoDetailController.videoState.value ||
              !videoDetailController.autoPlay ||
              plPlayerController?.videoController == null
          ? const SizedBox.shrink()
          : PLVideoPlayer(
              isPipMode: isPipMode,
              plPlayerController: plPlayerController!,
              videoDetailController: videoDetailController,
              introController: introController,
              toolbarAnimCtr: videoDetailController.toolbarAnimCtr,
              headerControl: HeaderControl(
                controller: videoDetailController.plPlayerController,
                videoDetailCtr: videoDetailController,
                heroTag: heroTag,
              ),
              danmuWidget: isPipMode && pipNoDanmaku
                  ? null
                  : Obx(
                      () => AnimatedOpacity(
                        opacity: plPlayerController!.enableShowDanmaku.value
                            ? plPlayerController!.danmakuOpacity.value
                            : 0,
                        duration: const Duration(milliseconds: 100),
                        child: PlDanmaku(
                          isPipMode: isPipMode,
                          cid: videoDetailController.cid.value,
                          playerController: plPlayerController!,
                          isFullScreen: plPlayerController!.isFullScreen.value,
                          isFileSource: videoDetailController.isFileSource,
                        ),
                      ),
                    ),
              showEpisodes: showEpisodes,
              showViewPoints: showViewPoints,
            ),
    ),
  );

  late ThemeData theme;
  ColorScheme get colorScheme => theme.colorScheme;
  late bool isPortrait;
  bool isWindowMode = false;
  late EdgeInsets padding;

  Widget _layoutBuilder(
    BuildContext context,
    VideoLayoutConstraints layoutInfo,
  ) {
    final maxWidth = layoutInfo.maxWidth;
    final maxHeight = layoutInfo.maxHeight;
    final layoutType = layoutInfo.layoutType;

    videoDetailController.isPortrait = layoutInfo.isWindowPortrait;
    isPortrait = layoutType == .V;
    isWindowMode = MaxScreenSize.isWindowMode(
      width: maxWidth * videoDetailController.uiScale,
      height: maxHeight * videoDetailController.uiScale,
    );
    videoDetailController.plPlayerController.screenRatio = maxHeight / maxWidth;

    final isPipMode = Platform.isAndroid && AndroidHelper.isPipMode;

    if (isPortrait) {
      return Obx(() => _layoutV(isPipMode));
    }

    final appBar = PlatformUtils.isDesktop
        ? null
        : SimpleAppBar(height: padding.top, brightness: colorScheme.brightness);

    final introInTabs = layoutType.introInTabs;
    final showIntro =
        introInTabs ||
        videoDetailController.isFileSource ||
        (videoDetailController.isUgc && videoDetailController.showRelatedVideo);

    return Obx(
      () => VideoLayout(
        layoutType: layoutType,
        appBar: removeAppBar(isFullScreen) ? null : appBar,
        player: videoPlayer(),
        body: MiniScaffold(
          key: videoDetailController.childKey,
          body: ScaffoldLayout(
            appBar: buildTabBar(
              introText: introInTabs ? null : '相关视频',
              showIntro: showIntro,
            ),
            body: tabBarView(
              controller: videoDetailController.tabCtr,
              children: [
                if (introInTabs)
                  videoIntro()
                else if (videoDetailController.isFileSource)
                  localIntroPanel()
                else if (showIntro)
                  KeepAliveWrapper(
                    child: CustomScrollView(
                      key: const PageStorageKey(CommonIntroController),
                      controller: videoDetailController.effectiveIntroScrollCtr,
                      slivers: [
                        RelatedVideoPanel(
                          key: videoRelatedKey,
                          heroTag: heroTag,
                        ),
                      ],
                    ),
                  ),
                if (videoDetailController.showReply) videoReplyPanel(),
                if (_shouldShowSeasonPanel) seasonPanel,
              ],
            ),
          ),
        ),
        padding: padding,
        isPortrait: isPortrait,
        isFullScreen: isFullScreen || isPipMode,
        isVertical: videoDetailController.isVertical.value,
        intro: introInTabs
            ? null
            : videoIntro(needRelated: false, needCtr: false),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    Widget child = Obx(
      () => VideoLayoutBuilder(
        padding: padding,
        theme: theme.hashCode,
        isVertical:
            videoDetailController.isVertical.value && enableVerticalExpand,
        horizontalScreen: videoDetailController.horizontalScreen,
        builder: _layoutBuilder,
      ),
    );
    if (videoDetailController.plPlayerController.keyboardControl) {
      child = PlayerFocus(
        plPlayerController: videoDetailController.plPlayerController,
        introController: introController,
        onSendDanmaku: videoDetailController.showShootDanmakuSheet,
        canPlay: _canPlay,
        onSkipSegment: videoDetailController.onSkipSegment,
        child: child,
      );
    }
    child = Material(child: child);
    return videoDetailController.plPlayerController.darkVideoPage
        ? Theme(data: theme, child: child)
        : child;
  }

  bool _canPlay() {
    if (videoDetailController.autoPlay) return true;
    handlePlay();
    return false;
  }

  Widget buildTabBar({
    bool needIndicator = true,
    String? introText,
    bool showIntro = true,
    VoidCallback? onTap,
  }) {
    final tabs = <_VideoDetailTab>[
      if (showIntro)
        (
          type: _VideoDetailTabType.intro,
          label: videoDetailController.isFileSource
              ? '离线视频'
              : introText ?? '简介',
        ),
      if (videoDetailController.showReply)
        (type: _VideoDetailTabType.reply, label: '评论'),
      if (_shouldShowSeasonPanel)
        (type: _VideoDetailTabType.season, label: '播放列表'),
    ];
    if (videoDetailController.tabCtr.length != tabs.length) {
      final currentType = videoDetailController.tabCtr.length == 2
          ? videoDetailController.tabCtr.index == 1
                ? _VideoDetailTabType.reply
                : _VideoDetailTabType.intro
          : null;
      videoDetailController.tabCtr.dispose();
      videoDetailController.tabCtr = TabController(
        vsync: videoDetailController,
        length: tabs.length,
        initialIndex: tabs.isEmpty
            ? 0
            : tabs
                  .indexWhere((tab) => tab.type == currentType)
                  .clamp(
                    0,
                    tabs.length - 1,
                  ),
      );
    }

    Widget tabBar() {
      final flag = !needIndicator || tabs.length == 1;
      return TabBar(
        padding: .zero,
        dividerHeight: 0,
        labelPadding: .zero,
        dividerColor: Colors.transparent,
        controller: videoDetailController.tabCtr,
        indicator: flag ? const BoxDecoration() : null,
        labelColor: flag ? colorScheme.onSurface : null,
        labelStyle:
            TabBarTheme.of(context).labelStyle?.copyWith(fontSize: 13) ??
            const TextStyle(fontSize: 13),
        onTap: (value) {
          void animToTop() {
            if (onTap != null) {
              onTap();
              return;
            }
            final type = tabs[value].type;
            if (type == _VideoDetailTabType.intro) {
              videoDetailController.introScrollCtr?.animToTop();
            } else if (type == _VideoDetailTabType.reply) {
              _videoReplyController.animateToTop();
            }
          }

          if (flag) {
            animToTop();
          } else if (!videoDetailController.tabCtr.indexIsChanging) {
            animToTop();
          }
        },
        tabs: tabs.map((tab) {
          if (tab.type == _VideoDetailTabType.reply) {
            return Obx(() {
              final count = _videoReplyController.count.value;
              return Tab(
                child: Text(
                  '评论${count == -1 ? '' : ' ${NumUtils.numFormat(count)}'}',
                  softWrap: false,
                  overflow: .visible,
                ),
              );
            });
          } else {
            return Tab(
              child: Text(tab.label, softWrap: false, overflow: .visible),
            );
          }
        }).toList(),
      );
    }

    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(
            color: theme.dividerColor.withValues(alpha: 0.1),
          ),
        ),
      ),
      child: SizedBox(
        height: 45,
        child: Row(
          children: [
            if (tabs.isEmpty)
              const Spacer()
            else
              Expanded(
                child: Align(
                  alignment: .centerLeft,
                  child: ConstrainedBox(
                    constraints: BoxConstraints(maxWidth: 96.0 * tabs.length),
                    child: tabBar(),
                  ),
                ),
              ),
            SizedBox(
              height: 32,
              child: TextButton(
                style: const ButtonStyle(
                  padding: WidgetStatePropertyAll(.zero),
                ),
                onPressed: videoDetailController.showShootDanmakuSheet,
                child: Text(
                  '发弹幕',
                  style: TextStyle(
                    fontSize: 12,
                    color: colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
            ),
            SizedBox.square(
              dimension: 38,
              child: Obx(
                () {
                  final ctr = videoDetailController.plPlayerController;
                  final enableShowDanmaku = ctr.enableShowDanmaku.value;
                  return IconButton(
                    onPressed: () {
                      final newVal = !enableShowDanmaku;
                      ctr.enableShowDanmaku.value = newVal;
                      if (!ctr.tempPlayerConf) {
                        GStorage.setting.put(
                          SettingBoxKey.enableShowDanmaku,
                          newVal,
                        );
                      }
                    },
                    icon: Icon(
                      size: 22,
                      enableShowDanmaku
                          ? CustomIcons.dm_on
                          : CustomIcons.dm_off,
                      color: enableShowDanmaku
                          ? colorScheme.secondary
                          : colorScheme.outline,
                    ),
                  );
                },
              ),
            ),
            const SizedBox(width: 14),
          ],
        ),
      ),
    );
  }

  Widget _buildManualPlay() {
    if (!videoDetailController.autoPlay) {
      return VideoCoverLayout(
        cover: Obx(
          () => NetworkImgLayer.adaptive(
            quality: 60,
            type: .emote,
            isCacheWidth: true,
            fit: isPortrait ? .cover : .contain,
            src: videoDetailController.cover.value,
            placeHolder: () => Image.asset(Assets.loading),
          ),
        ),
        playIcon: const PlayIcon(),
        toolbar: Row(
          children: [
            SizedBox(
              width: 42,
              height: 34,
              child: IconButton(
                tooltip: '返回',
                icon: const Icon(
                  FontAwesomeIcons.arrowLeft,
                  size: 15,
                  color: Colors.white,
                  shadows: _kIconShaows,
                ),
                onPressed: Get.back,
              ),
            ),
            SizedBox(
              width: 42,
              height: 34,
              child: IconButton(
                tooltip: '返回主页',
                icon: const Icon(
                  FontAwesomeIcons.house,
                  size: 15,
                  color: Colors.white,
                  shadows: _kIconShaows,
                ),
                onPressed: videoDetailController.plPlayerController.onCloseAll,
              ),
            ),
            const Spacer(),
            _moreBtn(Colors.white, shadows: _kIconShaows),
          ],
        ),
        onPlay: handlePlay,
      );
    }
    return const SizedBox.shrink();
  }

  Widget videoPlayer() {
    final isFullScreen = this.isFullScreen;

    Widget? overlay;
    if (isPortrait) {
      overlay = Builder(builder: _buildOverlayToolBar);
    } else {
      _clearOverlay();
    }

    return Stack(
      fit: .passthrough,
      clipBehavior: .none,
      children: [
        const Positioned.fill(
          child: ColoredBox(color: Colors.black, isAntiAlias: false),
        ),

        plPlayer(isPipMode: videoDetailController.plPlayerController.isPipMode),

        Obx(_buildManualPlay),

        if (videoDetailController.plPlayerController.enableBlock ||
            videoDetailController.continuePlayingPart)
          Positioned(
            left: 16,
            top: 0,
            bottom: 0,
            width: MediaQuery.textScalerOf(context).scale(120),
            child: PlayerMenuLayout(
              isFullScreen: isFullScreen,
              child: AnimatedList(
                padding: EdgeInsets.zero,
                key: videoDetailController.listKey,
                reverse: true,
                shrinkWrap: true,
                initialItemCount: videoDetailController.listData.length,
                itemBuilder: (context, index, animation) =>
                    videoDetailController.buildItem(
                      videoDetailController.listData[index],
                      animation,
                    ),
              ),
            ),
          ),
        // Positioned(
        //   right: 16,
        //   bottom: 75,
        //   child: FilledButton.tonal(
        //     onPressed: () {
        //       videoDetailController.onAddItem(
        //         SegmentModel(
        //           uuid: '',
        //           segmentType:
        //               .values[Utils.random.nextInt(SegmentType.values.length)],
        //           segment: const (0, 0),
        //           skipType: .alwaysSkip,
        //         ),
        //       );
        //     },
        //     child: const Text('skip'),
        //   ),
        // ),
        // Positioned(
        //   right: 16,
        //   bottom: 120,
        //   child: FilledButton.tonal(
        //     onPressed: () {
        //       videoDetailController.onAddItem(2);
        //     },
        //     child: const Text('index'),
        //   ),
        // ),

        Obx(_buildSteinEdge),

        ?overlay,
      ],
    );
  }

  Widget _buildSteinItem(Choice item) {
    return FilledButton.tonal(
      style: FilledButton.styleFrom(
        shape: const RoundedRectangleBorder(
          borderRadius: .all(.circular(6)),
        ),
        backgroundColor: theme.colorScheme.secondaryContainer.withValues(
          alpha: 0.8,
        ),
        padding: const EdgeInsets.symmetric(
          horizontal: 15,
          vertical: 10,
        ),
        visualDensity: VisualDensity.compact,
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      ),
      onPressed: () {
        ugcIntroController.onChangeEpisode(item, isStein: true);
        videoDetailController.getSteinEdgeInfo(item.id);
      },
      child: Text(item.option!),
    );
  }

  Widget _buildSteinEdge() {
    if (videoDetailController.showSteinEdgeInfo.value) {
      try {
        return Align(
          alignment: Alignment.bottomCenter,
          child: Padding(
            padding: EdgeInsets.only(
              left: 16,
              right: 16,
              bottom: plPlayerController?.showControls.value == true ? 75 : 16,
            ),
            child: Wrap(
              spacing: 25,
              runSpacing: 10,
              children: videoDetailController
                  .steinEdgeInfo!
                  .edges!
                  .questions!
                  .first
                  .choices!
                  .map(_buildSteinItem)
                  .toList(),
            ),
          ),
        );
      } catch (e) {
        if (kDebugMode) debugPrint('build stein edges: $e');
        return const SizedBox.shrink();
      }
    }
    return const SizedBox.shrink();
  }

  Widget localIntroPanel({bool needCtr = true}) {
    return ScaffoldLayout(
      body: CustomScrollView(
        controller: needCtr
            ? videoDetailController.effectiveIntroScrollCtr
            : null,
        physics: !needCtr ? platformAlwaysClampingPhysics : null,
        key: const PageStorageKey(CommonIntroController),
        slivers: [
          SliverPadding(
            padding: .only(top: 7, bottom: padding.bottom + 100),
            sliver: const LocalIntroPanel(),
          ),
        ],
      ),
      fab: Padding(
        padding: .only(
          right: kFloatingActionButtonMargin,
          bottom: kFloatingActionButtonMargin + padding.bottom,
        ),
        child: FloatingActionButton(
          onPressed: localIntroController.jumpToCurr,
          child: const Icon(Icons.gps_fixed),
        ),
      ),
    );
  }

  Widget videoIntro({
    bool needRelated = true,
    bool needCtr = true,
  }) {
    if (videoDetailController.isFileSource) {
      return localIntroPanel(needCtr: needCtr);
    }

    Widget child = CustomScrollView(
      key: const PageStorageKey(CommonIntroController),
      controller: needCtr
          ? videoDetailController.effectiveIntroScrollCtr
          : null,
      physics: !needCtr ? platformAlwaysClampingPhysics : null,
      slivers: [
        if (videoDetailController.isUgc) ...[
          UgcIntroPanel(
            key: videoIntroKey,
            heroTag: heroTag,
            showAiBottomSheet: showAiBottomSheet,
            showEpisodes: showEpisodes,
            onShowMemberPage: onShowMemberPage,
            isPortrait: isPortrait,
          ),
          if (needRelated && videoDetailController.showRelatedVideo) ...[
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.only(top: Style.safeSpace),
                child: Divider(
                  height: 1,
                  indent: 12,
                  endIndent: 12,
                  color: colorScheme.outline.withValues(alpha: .08),
                ),
              ),
            ),
            RelatedVideoPanel(key: videoRelatedKey, heroTag: heroTag),
          ],
        ] else
          PgcIntroPage(
            key: videoIntroKey,
            heroTag: heroTag,
            showEpisodes: showEpisodes,
            showIntroDetail: showIntroDetail,
            isPortrait: isPortrait,
          ),
        SliverToBoxAdapter(
          child: SizedBox(
            height:
                (videoDetailController.isPlayAll && !isPortrait
                    ? 80
                    : Style.safeSpace) +
                padding.bottom,
          ),
        ),
      ],
    );

    if (videoDetailController.isPlayAll) {
      child = IntroLayout(
        body: child,
        playlist: Padding(
          padding: .only(left: 12, right: 12, bottom: 12 + padding.bottom),
          child: Material(
            type: .transparency,
            child: InkWell(
              onTap: () => videoDetailController.showMediaListPanel(context),
              borderRadius: const .all(.circular(14)),
              child: Container(
                height: 54,
                padding: const .symmetric(horizontal: 16),
                decoration: BoxDecoration(
                  color: colorScheme.secondaryContainer.withValues(alpha: 0.95),
                  borderRadius: const .all(.circular(14)),
                ),
                child: Row(
                  spacing: 10,
                  children: [
                    const Icon(Icons.playlist_play, size: 24),
                    Expanded(
                      child: Text(
                        videoDetailController.watchLaterTitle,
                        style: TextStyle(
                          color: colorScheme.onSecondaryContainer,
                          fontWeight: .bold,
                          letterSpacing: 0.2,
                        ),
                      ),
                    ),
                    const Icon(Icons.keyboard_arrow_up_rounded, size: 26),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    }
    return KeepAliveWrapper(child: child);
  }

  Widget get seasonPanel {
    if (videoDetailController.isUgc) return ugcSeasonPanel;
    return pgcSeasonPanel;
  }

  Widget get pgcSeasonPanel {
    Widget child = EpisodePanel(
      type: .pgc,
      isSidePanel: true,
      enableSlide: false,
      introController: introController,
    );
    if (pgcIntroController.pgcItem.hasSeasons) {
      child = Column(
        children: [
          Padding(
            padding: const .only(left: 12, top: 8, right: 12),
            child: Builder(
              builder: (context) => pgc.SeasonPanel(
                pgcController: pgcIntroController,
                onSeasonChanged: () {
                  if (context.mounted) (context as Element).markNeedsBuild();
                  final introState = videoIntroKey.currentState;
                  if (introState != null && introState.mounted) {
                    introState.setState(() {});
                  }
                },
              ),
            ),
          ),
          Expanded(child: child),
        ],
      );
    }
    return KeepAliveWrapper(child: child);
  }

  Widget get ugcSeasonPanel {
    final videoDetail = ugcIntroController.videoDetail.rawValue;
    return KeepAliveWrapper(
      child: Column(
        children: [
          if (videoDetail.hasParts)
            if (videoDetail.ugcSeason != null)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14),
                child: PagePanel(
                  showList: false,
                  showEpisodes: showEpisodes,
                  ugcIntroController: ugcIntroController,
                ),
              )
            else
              Expanded(
                child: EpisodePanel(
                  type: .part,
                  isSidePanel: true,
                  enableSlide: false,
                  onReverse: () => onReversePlay(isSeason: false),
                  introController: introController,
                ),
              ),
          if (videoDetail.ugcSeason != null) ...[
            if (videoDetail.hasParts) ...[
              const SizedBox(height: 8),
              Divider(
                height: 1,
                color: colorScheme.outline.withValues(alpha: 0.1),
              ),
            ],
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: ugc.SeasonPanel(
                canTap: false,
                showEpisodes: showEpisodes,
                ugcIntroController: ugcIntroController,
              ),
            ),
            Expanded(
              child: EpisodePanel(
                type: .season,
                isSidePanel: true,
                enableSlide: false,
                onReverse: () => onReversePlay(isSeason: true),
                introController: introController,
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget videoReplyPanel({bool isNested = false}) => VideoReplyPanel(
    key: videoReplyPanelKey,
    isNested: isNested,
    heroTag: heroTag,
  );

  // ai总结
  void showAiBottomSheet() {
    videoDetailController.childKey.currentState?.showBottomSheet(
      constraints: const BoxConstraints(),
      (context) =>
          AiConclusionPanel(item: ugcIntroController.aiConclusionResult!),
    );
  }

  void showIntroDetail(
    PgcInfoModel videoDetail,
    List<VideoTagItem>? videoTags,
  ) {
    videoDetailController.childKey.currentState?.showBottomSheet(
      constraints: const BoxConstraints(),
      (context) => PgcIntroPanel(
        item: videoDetail,
        videoTags: videoTags,
      ),
    );
  }

  void showEpisodes({EpisodeType? type, PgcEpisodeType? episodeType}) {
    final Widget child;
    if (type == null && !videoDetailController.isFileSource) {
      videoDetailController.showMediaListPanel(context);
      return;
    }
    final isModal = isFullScreen || videoDetailController.showVideoSheet;
    if (videoDetailController.isFileSource) {
      WidgetsBinding.instance.addPostFrameCallback(
        localIntroController.jumpToCurr,
      );
      child = SimpleScaffold(
        body: CustomScrollView(
          controller: videoDetailController.effectiveIntroScrollCtr,
          slivers: [
            SliverPadding(
              padding: .only(top: 7, bottom: padding.bottom + 100),
              sliver: const LocalIntroPanel(dismissOnChanged: true),
            ),
          ],
        ),
      );
    } else {
      child = EpisodePanel(
        type: type!,
        episodeType: episodeType,
        isSidePanel: false,
        enableSlide: !isModal,
        onReverse: () => onReversePlay(isSeason: type == .season),
        introController: introController,
      );
    }

    if (isModal) {
      PageUtils.showVideoBottomSheet(context, child: child);
    } else {
      videoDetailController.childKey.currentState?.showBottomSheet(
        constraints: const BoxConstraints(),
        (context) => child,
      );
    }
  }

  void onReversePlay({required bool isSeason}) {
    if (isSeason && videoDetailController.isPlayAll) {
      SmartDialog.showToast('当前为播放全部，合集不支持倒序');
      return;
    }

    final videoDetail = ugcIntroController.videoDetail.value;

    void updateIndex() {
      ugcIntroController.updateIndex(data: videoDetail, force: true);
    }

    if (isSeason) {
      if (!videoDetail.hasSeason) return;
      // reverse season
      final section =
          videoDetail.ugcSeason!.sections![ugcIntroController.sectionIndex];
      section
        ..isReversed = !section.isReversed
        ..episodes = section.episodes!.reversed.toList();

      if (!videoDetailController.plPlayerController.reverseFromFirst) {
        // keep current episode
        updateIndex();
      } else {
        // switch to first episode
        final episode = section.episodes!.first;
        if (episode.cid != videoDetailController.cid.value) {
          ugcIntroController.onChangeEpisode(episode);
        } else {
          updateIndex();
        }
      }
    } else {
      if (!videoDetail.hasParts) return;
      // reverse part
      videoDetail
        ..isPageReversed = !videoDetail.isPageReversed
        ..pages = videoDetail.pages!.reversed.toList();
      if (!videoDetailController.plPlayerController.reverseFromFirst) {
        // keep current episode
        updateIndex();
      } else {
        // switch to first episode
        final episode = videoDetail.pages!.first;
        if (episode.cid != videoDetailController.cid.value) {
          ugcIntroController.onChangeEpisode(episode);
        } else {
          updateIndex();
        }
      }
    }
  }

  void showViewPoints() {
    if (isFullScreen || videoDetailController.showVideoSheet) {
      final child = ViewPointsPage(
        enableSlide: false,
        videoDetailController: videoDetailController,
        plPlayerController: plPlayerController,
      );
      PageUtils.showVideoBottomSheet(
        context,
        child: videoDetailController.plPlayerController.darkVideoPage
            ? Theme(data: theme, child: child)
            : child,
      );
    } else {
      videoDetailController.childKey.currentState?.showBottomSheet(
        constraints: const BoxConstraints(),
        (context) => ViewPointsPage(
          videoDetailController: videoDetailController,
          plPlayerController: plPlayerController,
        ),
      );
    }
  }

  void onShowMemberPage(int mid) {
    videoDetailController.childKey.currentState?.showBottomSheet(
      constraints: const BoxConstraints(),
      dragHeight: 100,
      (context) => HorizontalMemberPage(
        mid: mid,
        videoDetailController: videoDetailController,
        ugcIntroController: ugcIntroController,
      ),
    );
  }
}
