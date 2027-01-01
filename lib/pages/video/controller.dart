import 'dart:async';
import 'dart:convert' show utf8, jsonDecode;
import 'dart:io' show Platform, File;

import 'package:PiliPlus/common/style.dart';
import 'package:PiliPlus/common/widgets/modal_bottom_sheet_layout.dart';
import 'package:PiliPlus/common/widgets/pair.dart';
import 'package:PiliPlus/common/widgets/progress_bar/segment_progress_bar.dart';
import 'package:PiliPlus/common/widgets/scaffold/mini_scaffold.dart';
import 'package:PiliPlus/grpc/bilibili/app/listener/v1.pbenum.dart'
    show PlaylistSource;
import 'package:PiliPlus/grpc/dm.dart';
import 'package:PiliPlus/http/browser_ua.dart';
import 'package:PiliPlus/http/fav.dart';
import 'package:PiliPlus/http/init.dart';
import 'package:PiliPlus/http/loading_state.dart';
import 'package:PiliPlus/http/user.dart';
import 'package:PiliPlus/http/video.dart';
import 'package:PiliPlus/models/common/account_type.dart';
import 'package:PiliPlus/models/common/sponsor_block/action_type.dart';
import 'package:PiliPlus/models/common/sponsor_block/post_segment_model.dart';
import 'package:PiliPlus/models/common/sponsor_block/segment_model.dart';
import 'package:PiliPlus/models/common/sponsor_block/segment_type.dart';
import 'package:PiliPlus/models/common/video/base_quality.dart';
import 'package:PiliPlus/models/common/video/cdn_type.dart';
import 'package:PiliPlus/models/common/video/source_type.dart';
import 'package:PiliPlus/models/common/video/video_decode_type.dart';
import 'package:PiliPlus/models/common/video/video_type.dart';
import 'package:PiliPlus/models/video/play/url.dart';
import 'package:PiliPlus/models_new/download/bili_download_entry_info.dart';
import 'package:PiliPlus/models_new/media_list/data.dart';
import 'package:PiliPlus/models_new/media_list/media_list.dart';
import 'package:PiliPlus/models_new/pgc/pgc_info_model/result.dart';
import 'package:PiliPlus/models_new/video/video_detail/data.dart';
import 'package:PiliPlus/models_new/video/video_detail/episode.dart' as ugc;
import 'package:PiliPlus/models_new/video/video_pbp/data.dart';
import 'package:PiliPlus/models_new/video/video_play_info/subtitle.dart';
import 'package:PiliPlus/models_new/video/video_stein_edgeinfo/data.dart';
import 'package:PiliPlus/pages/audio/view.dart';
import 'package:PiliPlus/pages/common/publish/publish_route.dart';
import 'package:PiliPlus/pages/search/widgets/search_text.dart';
import 'package:PiliPlus/pages/sponsor_block/block_mixin.dart';
import 'package:PiliPlus/pages/video/download_panel/view.dart';
import 'package:PiliPlus/pages/video/introduction/local/controller.dart';
import 'package:PiliPlus/pages/video/introduction/pgc/controller.dart';
import 'package:PiliPlus/pages/video/introduction/ugc/controller.dart';
import 'package:PiliPlus/pages/video/medialist/view.dart';
import 'package:PiliPlus/pages/video/note/view.dart';
import 'package:PiliPlus/pages/video/post_panel/view.dart';
import 'package:PiliPlus/pages/video/send_danmaku/view.dart';
import 'package:PiliPlus/plugin/pl_player/controller.dart';
import 'package:PiliPlus/plugin/pl_player/models/data_source.dart';
import 'package:PiliPlus/plugin/pl_player/models/heart_beat_type.dart';
import 'package:PiliPlus/plugin/pl_player/models/play_status.dart';
import 'package:PiliPlus/plugin/pl_player/utils/cdn_routes.dart';
import 'package:PiliPlus/services/download/download_service.dart';
import 'package:PiliPlus/services/pip_overlay_service.dart';
import 'package:PiliPlus/services/service_locator.dart';
import 'package:PiliPlus/utils/accounts.dart';
import 'package:PiliPlus/utils/connectivity_utils.dart';
import 'package:PiliPlus/utils/extension/nested_scroll_ext.dart';
import 'package:PiliPlus/utils/extension/num_ext.dart';
import 'package:PiliPlus/utils/page_utils.dart';
import 'package:PiliPlus/utils/path_utils.dart';
import 'package:PiliPlus/utils/platform_utils.dart';
import 'package:PiliPlus/utils/reply_scheme_helper.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:PiliPlus/utils/storage_pref.dart';
import 'package:PiliPlus/utils/subtitle_utils.dart';
import 'package:PiliPlus/utils/theme_utils.dart';
import 'package:PiliPlus/utils/utils.dart';
import 'package:PiliPlus/utils/video_utils.dart';
import 'package:collection/collection.dart';
import 'package:dio/dio.dart' show Options;
import 'package:extended_nested_scroll_view/extended_nested_scroll_view.dart'
    show ExtendedNestedScrollViewState, NestedScrollPosition;
import 'package:flutter/foundation.dart' show kDebugMode, compute;
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:flutter_volume_controller/flutter_volume_controller.dart';
import 'package:get/get.dart';
import 'package:hive_ce/hive.dart';
import 'package:material_ui/material_ui.dart';
import 'package:media_kit/media_kit.dart' hide Subtitle;

typedef SubtitleData = ({bool isData, String id});

class VideoDetailController extends GetxController
    with GetTickerProviderStateMixin, BlockMixin {
  /// 路由传参
  late final Map args;
  late String bvid;
  late int aid;
  late final RxInt cid;
  int? epId;
  int? seasonId;
  int? pgcType;
  late final String heroTag;
  late final RxString cover;

  // 视频类型 默认投稿视频
  late final VideoType videoType;
  @override
  late final isUgc = videoType == VideoType.ugc;
  VideoType? _actualVideoType;
  late final localIntroCtr = Get.find<LocalIntroController>(tag: heroTag);
  late final ugcIntroCtr = Get.find<UgcIntroController>(tag: heroTag);
  late final pgcIntroCtr = Get.find<PgcIntroController>(tag: heroTag);

  // 页面来源 稍后再看 收藏夹
  late bool isPlayAll;
  late SourceType sourceType;
  late BiliDownloadEntryInfo entry;
  @override
  late bool isFileSource;
  late bool _mediaDesc = false;
  late final RxList<MediaListItemModel> mediaList = <MediaListItemModel>[].obs;
  late String watchLaterTitle;

  /// tabs相关配置
  late TabController tabCtr;

  // 请求返回的视频信息
  late PlayUrlModel data;
  final RxBool videoState = false.obs;

  /// 播放器配置 画质 音质 解码格式
  final Rxn<VideoQuality> currentVideoQa = Rxn<VideoQuality>();
  AudioQuality? currentAudioQa;
  late VideoDecodeFormatType currentDecodeFormats;

  // 是否开始自动播放 存在多p的情况下，第二p需要为true
  final RxBool _autoPlay = Pref.autoPlayEnable.obs;

  final videoPlayerKey = GlobalKey();
  final childKey = GlobalKey<MiniScaffoldState>();

  /// 是否正在进入应用内小窗
  bool isEnteringPip = false;

  /// 是否正处于应用内小窗恢复流程。恢复时播放器与媒体都还在，
  /// 只能续用现有数据源，重建会导致黑帧且重置播放位置。
  bool isRestoringFromPip = false;

  final plPlayerController = PlPlayerController.getInstance()
    ..brightness.value = -1;
  bool get setSystemBrightness => plPlayerController.setSystemBrightness;
  bool get removeSafeArea => plPlayerController.removeSafeArea;
  double get uiScale => plPlayerController.uiScale;

  late VideoItem firstVideo;
  String? videoUrl;
  String? audioUrl;
  CdnTrack? _videoTrack, _audioTrack;

  String _selectTrack(Iterable<String> urls, {bool audio = false}) {
    final primary = VideoUtils.getCdnUrl(urls, isAudio: audio);
    if (Platform.isAndroid) {
      final track = CdnTrack(
        primary,
        urls,
        adaptive: VideoUtils.cdnService == CDNService.backupUrl,
      );
      if (audio) {
        _audioTrack = track;
      } else {
        _videoTrack = track;
        _audioTrack = null;
      }
    }
    return primary;
  }

  NetworkSource _networkSource() {
    final video = _videoTrack;
    final audio = _audioTrack;
    if (video != null &&
        video.primary == videoUrl &&
        (audio?.primary ?? '') == (audioUrl ?? '')) {
      final routes = CdnRoutes(
        video,
        audio,
        CdnHistory.shared,
        smart: Pref.smartCdn,
      );
      return NetworkSource(
        videoSource: routes.video,
        audioSource: routes.audio,
        routes: routes,
      );
    }
    return NetworkSource(videoSource: videoUrl!, audioSource: audioUrl);
  }

  Duration? defaultST;
  Duration? playedTime;
  String playedTimePos(bool hasParams) {
    final pos = playedTime?.inMilliseconds;
    if (pos != null && pos > 0) {
      return '${hasParams ? '&' : '?'}t=${pos / 1000}';
    }
    return '';
  }

  // 亮度
  double? brightness;

  int? _rotate = PlatformUtils.isDesktop ? 0 : null;
  int calcRotate(int value) => (_rotate! + value) % 360;
  set rotate(int value) {
    if (_rotate == value) return;
    final player = plPlayerController.videoPlayerController;
    if (player == null) return;
    _rotate = value;
    player.setProperty('video-rotate', _rotate.toString());
  }

  VoidCallback? onShowSettingSheet;
  AnimationController? _toolbarAnimCtr;
  AnimationController get toolbarAnimCtr =>
      _toolbarAnimCtr ??= AnimationController(
        vsync: this,
        duration: const Duration(milliseconds: 100),
      );

  Box setting = GStorage.setting;

  // 预设的解码格式
  late List<VideoDecodeFormatType> preferCodecs = Pref.preferCodecs;

  bool get showReply => isFileSource
      ? false
      : isUgc
      ? plPlayerController.showVideoReply
      : plPlayerController.showBangumiReply;

  bool get showRelatedVideo =>
      isFileSource ? false : plPlayerController.showRelatedVideo;

  ScrollController? introScrollCtr;
  ScrollController get effectiveIntroScrollCtr =>
      introScrollCtr ??= ScrollController();

  PlayerStatus? playerStatus;

  late final nestedKey = GlobalKey<ExtendedNestedScrollViewState>();
  ScrollController? _nestedScrollController;
  ScrollController get nestedScrollController =>
      _nestedScrollController ??= ScrollController();

  late final RxBool isVertical;
  late final RxDouble scrollRatio = 0.0.obs;

  late double minVideoHeight;
  late double maxVideoHeight;
  late double videoHeight;
  late double lastPinnedHeight = maxVideoHeight;

  bool _hasVideoConstraints = false;

  void onSetVideoConstraints(
    double videoHeight,
    double minVideoHeight,
    double maxVideoHeight,
  ) {
    _hasVideoConstraints = true;
    this.videoHeight = videoHeight;
    this.minVideoHeight = minVideoHeight;
    this.maxVideoHeight = maxVideoHeight;
  }

  void _refreshPage() {
    final positions = _nestedScrollController?.positions;
    if (positions == null || positions.isEmpty) return;
    (positions.single as NestedScrollPosition).localJumpTo(0);
    nestedKey.currentState?.refresh();
  }

  void animToTop([_]) {
    nestedKey.currentState?.animToTop();
  }

  bool _needRefreshOnDimensionChanged(bool isVertical) {
    if (isFullScreen) {
      if (PlatformUtils.isMobile) {
        plPlayerController.changeOrientation(isVertical: isVertical);
      }
      return false;
    }
    return true;
  }

  @pragma('vm:notify-debugger-on-exception')
  void _setVideoHeight() {
    try {
      var width = firstVideo.width;
      var height = firstVideo.height;
      if (width == null || height == null) {
        if (isUgc && !isFileSource) {
          final cid = this.cid.value;
          final part = ugcIntroCtr.videoDetail.value.pages?.firstWhereOrNull(
            (e) => e.cid == cid,
          );
          if (part != null) {
            final dimension = part.dimension!;
            width = dimension.width!;
            height = dimension.height!;
          } else {
            return;
          }
        } else {
          return;
        }
      }
      final newIsVertical = height > width;
      if (_nestedScrollController?.hasClients != true) {
        // VideoHeader initializes the heights only in the single-column
        // layout. Metadata can arrive earlier or in a landscape layout.
        if (_hasVideoConstraints) {
          videoHeight = newIsVertical ? maxVideoHeight : minVideoHeight;
        }
        if (isVertical.rawValue != newIsVertical) {
          isVertical.value = newIsVertical;
          _needRefreshOnDimensionChanged(newIsVertical);
        }
        return;
      }
      if (isVertical.rawValue != newIsVertical) {
        isVertical.value = newIsVertical;
        final newVideoHeight = newIsVertical ? maxVideoHeight : minVideoHeight;
        if (videoHeight != newVideoHeight) {
          if (newVideoHeight > videoHeight) {
            // current minVideoHeight
            videoHeight = maxVideoHeight;
            if (_needRefreshOnDimensionChanged(newIsVertical)) {
              _refreshPage();
            }
          } else {
            // current maxVideoHeight
            final currentHeight =
                (maxVideoHeight - nestedScrollController.offset).toPrecision(2);
            double minVideoHeightPrecise = minVideoHeight.toPrecision(2);
            if (currentHeight == minVideoHeightPrecise) {
              videoHeight = minVideoHeight;
              if (_needRefreshOnDimensionChanged(newIsVertical)) {
                _refreshPage();
              }
            } else if (currentHeight < minVideoHeightPrecise) {
              // expand
              videoHeight = minVideoHeight;
              if (_needRefreshOnDimensionChanged(newIsVertical)) {
                _refreshPage();
              }
            } else {
              // collapse
              videoHeight = minVideoHeight;
              if (_needRefreshOnDimensionChanged(newIsVertical)) {
                _refreshPage();
              }
            }
          }
        }
      }
    } catch (_) {}
  }

  final isLoginVideo = Accounts.get(AccountType.video).isLogin;

  late final watchProgress = GStorage.watchProgress;
  void cacheLocalProgress() {
    if (plPlayerController.playerStatus.isCompleted) {
      watchProgress.put(cid.value.toString(), entry.totalTimeMilli);
    } else if (playedTime case final playedTime?) {
      watchProgress.put(cid.value.toString(), playedTime.inMilliseconds);
    }
  }

  void _initLocalSkipIfNeeded() {
    if (plPlayerController.enableBlock) {
      resetBlock();
      if (entry.segments case final list? when list.isNotEmpty) {
        handleSBData(list);
      }
    }
  }

  void initFileSource(BiliDownloadEntryInfo entry) {
    this.entry = entry;
    // block
    _initLocalSkipIfNeeded();
    // viewPoint
    if (plPlayerController.showViewPoints) {
      final viewPoints = entry.viewPoints;
      if (viewPoints != null && viewPoints.isNotEmpty) {
        try {
          final duration = (entry.totalTimeMilli / 1000);
          viewPointList.value = viewPoints
              .map((e) => e.toSegment(duration))
              .toList();
        } catch (_) {
          if (kDebugMode) rethrow;
        }
      }
    }
    // subtitle
    final subtitles = entry.subtitles;
    if (subtitles != null && subtitles.isNotEmpty) {
      this.subtitles.assignAll(subtitles);
      vttSubtitlesIndex.value = 0;
    }
    // volume
    volume = entry.volume;
    firstVideo = VideoItem(
      id: entry.preferedVideoQuality,
      quality: VideoQuality.fromCode(entry.preferedVideoQuality),
      width: entry.ep?.width ?? entry.pageData?.width ?? 1,
      height: entry.ep?.height ?? entry.pageData?.height ?? 1,
    );
    if (watchProgress.get(cid.value.toString()) case final int progress?) {
      if (progress >= entry.totalTimeMilli - 400) {
        defaultST = Duration.zero;
      } else {
        defaultST = Duration(milliseconds: progress);
      }
    } else {
      defaultST = Duration.zero;
    }
    data = PlayUrlModel(timeLength: entry.totalTimeMilli);
    _setVideoHeight();
  }

  @override
  void onInit() {
    super.onInit();
    args = Get.arguments;

    // 开启新视频时，如果存在前代播放器的应用内小窗，则按播放上下文决定是否重置旧状态
    // 避免不同视频/分P之间 SponsorBlock 片段状态污染，同时保留同上下文无缝恢复能力
    if (PipOverlayService.isInPipMode) {
      final String? pipContextKey = PipOverlayService.contextKeyFromArgs(args);
      // 同上下文恢复：小窗里的播放器就是本页要接管的那一个，
      // 此时既不能暂停也不能重置，否则恢复后停在暂停态并重新 open 媒体
      isRestoringFromPip =
          PipOverlayService.savedVideoContextKey == pipContextKey;
      if (isRestoringFromPip) {
        // 复用现有播放器：先显示播放器区域，避免拉取元数据期间空白；
        // 同时复位进入小窗时留下的保活标志，并确保页面按播放态渲染
        videoState.value = true;
        isEnteringPip = false;
        // 小窗只在自动播放开启时才会进入，恢复后沿用该状态渲染播放器
        _autoPlay.value = true;
      }

      if (kDebugMode) {
        debugPrint(
          '[VideoDetailController] Active PiP detected, restoring=$isRestoringFromPip',
        );
      }
      PipOverlayService.stopPip(
        immediate: true,
        callOnClose: !isRestoringFromPip,
        targetContextKey: pipContextKey,
      );
      if (isRestoringFromPip) {
        // 旧页面进入小窗时其引用计数被刻意保留，用来续命播放器；本页
        // 新建 controller 时又加了一条。这里释放属于旧页面的那条多余引用
        // （只剩一条时不动，避免销毁正在复用的播放器），否则本页销毁后
        // 计数停在 1，播放器永远不会释放。
        PlPlayerController.releaseExtraPlayerCount();
      }

      if (!isRestoringFromPip) {
        // 同步清理旧视频的 SponsorBlock 状态，避免污染新视频
        // 不能放在 stopPip 里异步执行，否则会与新视频初始化竞态
        resetBlock();
      }
    }

    videoType = args['videoType'];
    if (videoType == VideoType.pgc) {
      if (!isLoginVideo) {
        _actualVideoType = VideoType.ugc;
      }
    }

    bvid = args['bvid'];
    aid = args['aid'];
    cid = RxInt(args['cid']);
    epId = args['epId'];
    seasonId = args['seasonId'];
    pgcType = args['pgcType'];
    heroTag = args['heroTag'];
    cover = RxString(args['cover'] ?? '');
    isVertical = RxBool(args['isVertical'] ?? false);

    sourceType = args['sourceType'] ?? SourceType.normal;
    isFileSource = sourceType == SourceType.file;
    isPlayAll = sourceType != SourceType.normal && !isFileSource;
    if (isFileSource) {
      initFileSource(args['entry']);
    } else if (isPlayAll) {
      watchLaterTitle = args['favTitle'];
      _mediaDesc = args['desc'];
      getMediaList();
    }

    tabCtr = TabController(
      length: 2,
      vsync: this,
      initialIndex: Pref.defaultShowComment || args.containsKey(rootRpIdKey)
          ? 1
          : 0,
    );
  }

  /// 分页 in-flight 闩锁：面板在构建/滚动时会多次触发加载，
  /// 没有它会出现同 oid 的并发请求，各自 append 同一页 → 列表出现重复项。
  Completer<void>? _mediaRequest;

  /// 往后翻页已到底（服务端返回空页）。避免每次滚到底都重发请求。
  bool _mediaListEnded = false;
  bool _mediaListAtStart = false;
  bool get _hasFullList {
    final count = args['count'];
    return count != null && mediaList.length >= count;
  }

  bool get mediaListEnded => _mediaListEnded || _hasFullList;

  // 本地最后一项未必是服务端末尾，本地第一项也未必是循环起点。
  Future<MediaListItemModel?> nextInMediaCycle() async {
    final current = bvid;
    final desc = _mediaDesc;
    bool valid() =>
        (!isClosed || isPlaybackOwnedByPip) &&
        current == bvid &&
        desc == _mediaDesc;
    while (valid()) {
      final pending = _mediaRequest;
      if (pending != null) {
        await pending.future;
        continue;
      }
      final index = mediaList.indexWhere((e) => e.bvid == current);
      if (index < 0) return null;
      for (int i = index + 1; i < mediaList.length; i++) {
        if (mediaList[i].cid != null) return mediaList[i];
      }
      if (mediaListEnded) {
        if (!_mediaListAtStart && !_hasFullList) {
          // 沿用当前排序，无游标请求真正的第一页，之后仍按需向后分页。
          await getMediaList(fromStart: true);
          if (!valid() || !_mediaListAtStart) return null;
        }
        return mediaList.where((e) => e.cid != null).firstOrNull;
      }
      final length = mediaList.length;
      await getMediaList();
      if (length == mediaList.length && !mediaListEnded) return null;
    }
    return null;
  }

  /// 按 aid 去重后追加到末尾
  void _appendMediaList(List<MediaListItemModel> items) {
    final seen = mediaList.map((e) => e.aid).toSet();
    mediaList.addAll(items.where((e) => seen.add(e.aid)));
  }

  /// 按 aid 去重后插入到头部（向前翻页）
  void _insertMediaList(int index, List<MediaListItemModel> items) {
    final seen = mediaList.map((e) => e.aid).toSet();
    mediaList.insertAll(index, items.where((e) => seen.add(e.aid)));
  }

  /// 整表替换（倒序重建），并按 aid 去重
  void _replaceMediaList(List<MediaListItemModel> items) {
    final seen = <int?>{};
    mediaList.value = items.where((e) => seen.add(e.aid)).toList();
    // 列表被整表替换，之前的"已到底"判断失效
    _mediaListEnded = false;
    _mediaListAtStart = true;
  }

  Future<void> getMediaList({
    bool fromStart = false,
    bool isLoadPrevious = false,
  }) async {
    if (isLoadPrevious && (_mediaListAtStart || mediaList.isEmpty)) return;
    final count = args['count'];
    if (!fromStart && count != null && mediaList.length >= count) {
      return;
    }
    if (!fromStart && !isLoadPrevious && _mediaListEnded) {
      return;
    }
    if (_mediaRequest != null) {
      return;
    }
    final request = _mediaRequest = Completer<void>();
    final anchored =
        !fromStart &&
        mediaList.isEmpty &&
        args['isContinuePlaying'] == true &&
        args['oid'] != null;
    Future<LoadingState<MediaListData>> fetch({
      dynamic oid,
      int? otype,
      bool previous = false,
      bool include = false,
    }) => UserHttp.getMediaList(
      type: args['mediaType'] ?? sourceType.mediaType,
      bizId: args['mediaId'] ?? -1,
      ps: 20,
      direction: previous,
      oid: oid,
      otype: otype,
      desc: _mediaDesc,
      sortField: args['sortField'] ?? 1,
      withCurrent: include,
    );
    try {
      final cursor = fromStart || mediaList.isEmpty
          ? null
          : isLoadPrevious
          ? mediaList.first
          : mediaList.last;
      final res = await fetch(
        oid: anchored ? args['oid'] : cursor?.aid,
        otype: cursor?.type,
        previous: isLoadPrevious,
        include: anchored,
      );
      if (res case Success(:final response)) {
        if (isLoadPrevious) {
          final before = mediaList.length;
          _insertMediaList(0, response.mediaList);
          _mediaListAtStart = mediaList.length == before;
        } else if (response.mediaList.isEmpty && !fromStart) {
          // 服务端已无更多项，标记到底，避免重复触发
          _mediaListEnded = true;
        } else if (response.mediaList.isNotEmpty) {
          if (fromStart) {
            // 只重建列表顺序，不改变当前播放目标：
            // 倒序是列表排序操作，与"正在播哪个视频"无关。
            // 此前这里会调 onChangeEpisode 切到新顺序的首个视频，
            // 导致点一下"顺序/倒序"就把播放切走。
            _replaceMediaList(response.mediaList);
          } else {
            final items = response.mediaList;
            final first = items.first;
            // 在面板计算初始位置前补齐当前视频之前的一页。
            if (anchored &&
                first.aid != null &&
                (count == null || items.length < count)) {
              try {
                final prev = await fetch(
                  oid: first.aid,
                  otype: first.type,
                  previous: true,
                );
                if (prev case Success(:final response)) {
                  _mediaListAtStart = response.mediaList.isEmpty;
                  _appendMediaList([...response.mediaList, ...items]);
                  return;
                }
              } catch (_) {
                // 前页请求失败仍展示当前页，允许下拉重试。
              }
            }
            if (mediaList.isEmpty && !anchored) _mediaListAtStart = true;
            final before = mediaList.length;
            _appendMediaList(items);
            if (mediaList.length == before) _mediaListEnded = true;
          }
        }
      } else {
        res.toast();
      }
    } finally {
      _mediaRequest = null;
      request.complete();
    }
  }

  bool _waitingForMediaPanel = false;

  Future<void> showMediaListPanel(BuildContext context) async {
    if (_waitingForMediaPanel) return;
    if (mediaList.isEmpty) {
      _waitingForMediaPanel = true;
      try {
        await (_mediaRequest?.future ?? getMediaList());
      } finally {
        _waitingForMediaPanel = false;
      }
      if (!context.mounted ||
          isClosed ||
          mediaList.isEmpty ||
          ModalRoute.of(context)?.isCurrent == false) {
        return;
      }
    }
    _openMediaListPanel(context);
  }

  void _openMediaListPanel(BuildContext context) {
    Widget panel() => MediaListPanel(
      mediaList: mediaList,
      onChangeEpisode: (episode) {
        try {
          ugcIntroCtr.onChangeEpisode(episode);
        } catch (_) {}
      },
      panelTitle: watchLaterTitle,
      bvid: bvid,
      count: args['count'],
      loadMoreMedia: getMediaList,
      desc: _mediaDesc,
      onReverse: () {
        _mediaDesc = !_mediaDesc;
        getMediaList(fromStart: true);
      },
      loadPrevious: args['isContinuePlaying'] == true
          ? () => getMediaList(isLoadPrevious: true)
          : null,
      onDelete:
          sourceType == SourceType.watchLater ||
              (sourceType == SourceType.fav && args['isOwner'] == true)
          ? (item) async {
              if (sourceType == SourceType.watchLater) {
                final res = await UserHttp.toViewDel(aids: item.aid!);
                if (res.isSuccess) {
                  // 按 aid 删除：index 是面板构建时捕获的，其间列表可能
                  // 被倒序整表替换或追加分页，用 index 会删错项。
                  mediaList.removeWhere((e) => e.aid == item.aid);
                }
              } else {
                final res = await FavHttp.favVideo(
                  resources: '${item.aid}:${item.type}',
                  delIds: '${args['mediaId']}',
                );
                if (res.isSuccess) {
                  mediaList.removeWhere((e) => e.aid == item.aid);
                  SmartDialog.showToast('取消收藏');
                } else {
                  res.toast();
                }
              }
            }
          : null,
    );
    if (plPlayerController.isFullScreen.value || showVideoSheet) {
      PageUtils.showVideoBottomSheet(
        context,
        child: plPlayerController.darkVideoPage
            ? Theme(data: ThemeUtils.darkTheme, child: panel())
            : panel(),
      );
    } else {
      childKey.currentState?.showBottomSheet(
        constraints: const BoxConstraints(),
        (context) => panel(),
      );
    }
  }

  bool isPortrait = true;

  bool get horizontalScreen => plPlayerController.horizontalScreen;

  bool get showVideoSheet =>
      (!horizontalScreen && !isPortrait) || plPlayerController.isDesktopPip;

  @override
  late final RxString videoLabel = ''.obs;
  @override
  int? get timeLength => data.timeLength;
  @override
  BlockConfigMixin get blockConfig => plPlayerController;
  @override
  Player? get player => plPlayerController.videoPlayerController;
  @override
  bool get isFullScreen => plPlayerController.isFullScreen.value;
  @override
  bool get autoPlay => _autoPlay.value;
  set autoPlay(bool value) => _autoPlay.value = value;
  @override
  bool get preInitPlayer => plPlayerController.preInitPlayer;
  @override
  int get currPosInMilliseconds =>
      defaultST?.inMilliseconds ?? plPlayerController.positionInMilliseconds;
  @override
  Future<void> seekTo(Duration duration, {required bool isSeek}) =>
      plPlayerController.seekTo(duration, isSeek: isSeek);

  @override
  Widget buildItem(Object item, Animation<double> animation) {
    final theme = ThemeUtils.theme;
    return Align(
      alignment: Alignment.centerLeft,
      child: SlideTransition(
        position: animation.drive(
          Tween<Offset>(
            begin: const Offset(-1.0, 0.0),
            end: Offset.zero,
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.only(top: 5),
          child: GestureDetector(
            onHorizontalDragUpdate: (DragUpdateDetails details) {
              if (details.delta.dx < 0) {
                onRemoveItem(listData.indexOf(item), item);
              }
            },
            child: SearchText(
              bgColor: theme.colorScheme.secondaryContainer.withValues(
                alpha: 0.8,
              ),
              textColor: theme.colorScheme.onSecondaryContainer,
              padding: const .symmetric(horizontal: 8, vertical: 4),
              fontSize: 14,
              text: item is SegmentModel
                  ? '跳过: ${item.segmentType.shortTitle}'
                  : '上次看到第${(item as int) + 1}P，点击跳转',
              onTap: (_) {
                if (item is int) {
                  try {
                    final part = ugcIntroCtr.videoDetail.value.pages![item];
                    ugcIntroCtr.onChangeEpisode(part);
                    SmartDialog.showToast('已跳至第${item + 1}P');
                  } catch (e) {
                    if (kDebugMode) debugPrint('$e');
                    SmartDialog.showToast('跳转失败');
                  }
                  onRemoveItem(listData.indexOf(item), item);
                } else if (item is SegmentModel) {
                  onSkip(item);
                  onRemoveItem(listData.indexOf(item), item);
                }
              },
            ),
          ),
        ),
      ),
    );
  }

  ({int mode, int fontSize, Color color})? dmConfig;
  String? savedDanmaku;

  /// 发送弹幕
  Future<void> showShootDanmakuSheet() async {
    if (plPlayerController.dmState.contains(cid.value)) {
      SmartDialog.showToast('UP主已关闭弹幕');
      return;
    }
    final isPlaying =
        _autoPlay.value && plPlayerController.playerStatus.isPlaying;
    if (isPlaying) {
      await plPlayerController.pause();
    }
    await Get.key.currentState!.push(
      PublishRoute(
        pageBuilder: (buildContext, animation, secondaryAnimation) {
          final child = SendDanmakuPanel(
            cid: cid.value,
            bvid: bvid,
            progress: plPlayerController.positionInMilliseconds,
            initialValue: savedDanmaku,
            onSave: (danmaku) => savedDanmaku = danmaku,
            onSuccess: (danmakuModel) {
              savedDanmaku = null;
              plPlayerController.danmakuController?.addDanmaku(danmakuModel);
            },
            dmConfig: dmConfig,
            onSaveDmConfig: (dmConfig) => this.dmConfig = dmConfig,
          );
          if (plPlayerController.darkVideoPage) {
            return Theme(data: ThemeUtils.darkTheme, child: child);
          }
          return child;
        },
      ),
    );
    if (isPlaying) {
      plPlayerController.play();
    }
  }

  VideoItem findVideoByQa(int qa, {bool setCodecs = false}) {
    /// 根据currentVideoQa和currentDecodeFormats 重新设置videoUrl
    final videoList = data.dash!.video!.where((i) => i.id == qa).toList();

    final currentCodes = currentDecodeFormats.codes;
    VideoItem? bestVideo;
    int bestIndex = preferCodecs.length;
    for (final video in videoList) {
      final codecs = video.codecs!;
      if (currentCodes.any(codecs.startsWith)) {
        return video;
      }
      for (int i = 0; i < bestIndex; i++) {
        if (preferCodecs[i].codes.any(codecs.startsWith)) {
          bestIndex = i;
          bestVideo = video;
          break;
        }
      }
    }

    if (setCodecs) {
      if (bestIndex < preferCodecs.length) {
        currentDecodeFormats = preferCodecs[bestIndex];
      } else {
        currentDecodeFormats = VideoDecodeFormatType.fromString(
          videoList.first.codecs!,
        );
      }
    }

    return bestVideo ?? videoList.first;
  }

  /// 更新画质、音质
  void updatePlayer() {
    final currentVideoQa = this.currentVideoQa.value;
    if (currentVideoQa == null) return;
    // 切集/重载的元数据在途时，data 仍是上一个视频的，
    // 此时组 URL 会开错媒体源，并与随后的补跑重复 setDataSource
    if (isQuerying) return;
    // 不再无条件把 autoPlay 置真：那是"是否自动播放"的用户意图，
    // 被改画质顺手改写后，暂停中改画质会变成自动续播，且该值不会恢复。
    // 是否续播交给播放器的 _playIntent（setDataSource 后由
    // _initializePlayer 判定），保持用户当前的播放/暂停状态。
    playedTime = plPlayerController.videoPlayerController?.state.position;
    plPlayerController
      ..isBuffering.value = false
      ..buffered.value = 0;

    firstVideo = findVideoByQa(currentVideoQa.code, setCodecs: true);
    videoUrl = _selectTrack(firstVideo.playUrls);

    /// 根据currentAudioQa 重新设置audioUrl
    if (currentAudioQa != null) {
      final firstAudio = data.dash!.audio!.firstWhere(
        (i) => i.id == currentAudioQa!.code,
        orElse: () => data.dash!.audio!.first,
      );
      audioUrl = _selectTrack(firstAudio.playUrls, audio: true);
    }

    playerInit();
  }

  Future<void>? initPlayerIfNeeded(
    bool autoFullScreenFlag, [
    int? generation,
  ]) {
    if (isRestoringFromPip ||
        _autoPlay.value ||
        (plPlayerController.preInitPlayer && !plPlayerController.processing) &&
            (isFileSource
                ? true
                : videoPlayerKey.currentState?.mounted == true)) {
      return playerInit(
        autoFullScreenFlag: autoFullScreenFlag && _autoPlay.value,
        generation: generation,
      );
    }
    // 本次不会初始化播放器：恢复守卫若留下，会污染下一次主动 playerInit
    isRestoringFromPip = false;
    return null;
  }

  /// 小窗会话仍在托管本 controller 时，路由早已销毁（[isClosed] 为 true），
  /// 但后台播放链路必须继续可用：播完自动连播、CDN 地址过期恢复、并发查询
  /// 补跑都依赖它。只有真正无人持有的 controller 才该被 isClosed 拦住。
  ///
  /// 否则小窗里连播到下一集后，地址请求会被这些守卫静默丢弃：既拿不到新
  /// 媒体源，也不会有人结束过渡态，前台服务与唤醒锁到期即被回收——即
  /// "后台自动切集卡网络"。
  bool get _isPlaybackOwnedByPip => PipOverlayService.keepsPlaybackAlive(
    isClosed: isClosed,
    ownedByPip: PipOverlayService.ownsVideoController(this),
  );

  bool get isPlaybackOwnedByPip => _isPlaybackOwnedByPip;

  /// CDN 地址过期后的兜底：重新获取播放地址并重建媒体源。
  ///
  /// 仅在"当前播放器确实在播本 controller 的视频"时才接管——播放器是跨页面
  /// 共享实例，小窗与隐藏页面可能同时持有引用，不加守卫会由错误的页面接管恢复。
  ///
  /// 返回值透传 [queryVideoUrl]：true 表示已接管（成功时由 `stream.playing`
  /// 监听收尾为 `endTransition(playing: true)`），false 表示失败且已由
  /// `_queryVideoUrl` 结束过渡态。
  Future<bool> _recoverExpiredMediaSource() async {
    if (!_isPlaybackOwnedByPip || isFileSource) return false;
    if (plPlayerController.cid != cid.value) return false;
    if (videoUrl == null) return false;
    if (kDebugMode) {
      debugPrint('media source expired, re-query playurl: $bvid/${cid.value}');
    }
    // fromReset: true —— 不采用服务端 last_play_time，避免续播位置被历史进度覆盖
    return queryVideoUrl(fromReset: true);
  }

  // Fetch only matching tracks. Do not reinitialize the page, change quality
  // or start playback from an asynchronous response. The player owns the
  // final eligibility check and resume position.
  Future<NetworkSource?> _renewWindowsSource() async {
    if (isQuerying ||
        isClosed ||
        isFileSource ||
        plPlayerController.cid != cid.value ||
        data.dash == null ||
        videoUrl != VideoUtils.getCdnUrl(firstVideo.playUrls)) {
      return null;
    }
    final generation = _queryGeneration;
    final selected = firstVideo;
    final result = await _getVideoUrl(selected.id);
    if (generation != _queryGeneration ||
        isClosed ||
        isQuerying ||
        plPlayerController.cid != cid.value ||
        !identical(selected, firstVideo)) {
      return null;
    }
    final dash = result.dataOrNull?.dash;
    final video = dash?.video?.firstWhereOrNull(
      (v) => v.id == selected.id && v.codecid == selected.codecid,
    );
    if (video == null || video.playUrls.isEmpty) return null;
    String? sound;
    if (audioUrl?.isNotEmpty == true) {
      final audio = dash?.audio?.firstWhereOrNull(
        (a) => a.id == currentAudioQa?.code,
      );
      if (audio == null || audio.playUrls.isEmpty) return null;
      sound = VideoUtils.getCdnUrl(audio.playUrls, isAudio: true);
    }
    return NetworkSource(
      videoSource: VideoUtils.getCdnUrl(video.playUrls),
      audioSource: sound,
    );
  }

  Future<void> playerInit({
    bool? autoplay,
    bool autoFullScreenFlag = false,
    int? generation,
  }) async {
    plPlayerController.onMediaSourceExpired = _recoverExpiredMediaSource;
    if (Platform.isWindows) {
      plPlayerController.renewWindowsSource = _renewWindowsSource;
    }
    // 从应用内小窗恢复时播放器实例与数据源都仍然有效，再次
    // setDataSource 会重新 open 媒体（黑帧 + 回到起点）。这里只跳过媒体
    // 重建，后面的跳过片段/字幕/弹幕等元数据初始化仍然照常执行。
    // 读取即消费：标志必须在进入本函数时就清掉，否则一旦本次没有
    // 真正接管播放器（例如 initPlayerIfNeeded 直接返回 null），
    // 标志会滞留到下一次主动 playerInit，被误判成"复用现有媒体"而
    // 跳过 setDataSource → 黑屏。
    final restoring = isRestoringFromPip;
    isRestoringFromPip = false;
    if (restoring) {
      videoState.value = true;
      setSubtitle(vttSubtitlesIndex.value);
      // 恢复不重新定位，残留的 defaultST 会污染后续换清晰度/分P
      defaultST = null;
    } else {
      Duration? seek = defaultST ?? playedTime;
      if (seek == .zero) seek = null;
      seek ??= getFirstSegment();
      await plPlayerController.setDataSource(
        isFileSource
            ? FileSource(
                dir: args['dirPath'],
                typeTag: entry.typeTag!,
                isMp4: entry.mediaType == 1,
                hasDashAudio: entry.hasDashAudio,
              )
            : _networkSource(),
        seekTo: seek,
        duration: data.timeLength == null
            ? null
            : Duration(milliseconds: data.timeLength!),
        isVertical: isVertical.value,
        aid: aid,
        bvid: bvid,
        cid: cid.value,
        autoplay: autoplay ?? _autoPlay.value,
        epid: isUgc ? null : epId,
        seasonId: isUgc ? null : seasonId,
        pgcType: isUgc ? null : pgcType,
        videoType: videoType,
        onInit: () {
          videoState.value = true;
          setSubtitle(vttSubtitlesIndex.value);
        },
        width: firstVideo.width,
        height: firstVideo.height,
        volume: volume,
        autoFullScreenFlag: autoFullScreenFlag,
        rotate: _rotate,
      );
    }

    if (!_isPlaybackOwnedByPip) return;

    if (plPlayerController.enableBlock) {
      initSkip();
    }

    // setDataSource 是一次长 await，期间用户可能已经切到别的分P/视频。
    // 此时 cid 等字段已被改写，若继续跑元数据请求，会用新 cid 去拉
    // 旧媒体源的字幕/看点，随后补跑再拉一遍。带 generation 时先校验。
    if (generation != null && generation != _queryGeneration) return;

    if (!isFileSource) {
      if (vttSubtitlesIndex.value == -1) {
        _queryPlayInfo();
      }

      if (plPlayerController.showDmChart && dmTrend.value == null) {
        _getDmTrend();
      }
    }

    defaultST = null;
  }

  bool isQuerying = false;
  int _queryGeneration = 0;
  bool _queryPending = false;

  /// 补跑时使用的最新一次请求的参数（见 queryVideoUrl 的并发分支）
  bool _pendingFromReset = false;
  bool _pendingAutoFullScreenFlag = false;

  final languages = Rxn<List<LanguageItem>>();
  final currLang = Rxn<String>();
  void setLanguage(String language) {
    if (currLang.value == language) return;
    if (!isLoginVideo) {
      SmartDialog.showToast('账号未登录');
      return;
    }
    currLang.value = language;
    queryVideoUrl(fromReset: true);
  }

  Future<LoadingState<PlayUrlModel>> _getVideoUrl(int quality) {
    return VideoHttp.videoUrl(
      cid: cid.value,
      bvid: bvid,
      qn: quality,
      epid: epId,
      seasonId: seasonId,
      tryLook: plPlayerController.tryLook,
      videoType: _actualVideoType ?? videoType,
      language: currLang.value,
      voiceBalance: plPlayerController.enableAudioNormalization,
    );
  }

  Future<LoadingState<PlayUrlModel>> _getVideoUrlWithRetry(int quality) async {
    var result = await _getVideoUrl(quality);
    if (_isTransientPlayUrlFailure(result)) {
      for (final delay in const [
        Duration(milliseconds: 500),
        Duration(seconds: 1),
        Duration(seconds: 2),
        Duration(seconds: 4),
      ]) {
        await Future<void>.delayed(delay);
        // 重试期间为过渡态续命：否则弱网下自动连播的地址请求会撞上
        // audio_handler 的过渡期上限，被判为失败并退出前台服务
        videoPlayerServiceHandler?.extendTransition();
        result = await _getVideoUrl(quality);
        if (result is Success) break;
      }
    }
    return result;
  }

  bool _isTransientPlayUrlFailure(LoadingState<PlayUrlModel> result) {
    if (result case Error(:final errMsg)) {
      final message = errMsg?.toLowerCase() ?? '';
      return message.contains('network') ||
          message.contains('网络') ||
          message.contains('timeout') ||
          message.contains('connection') ||
          message.contains('连接') ||
          message.contains('超时') ||
          message.contains('reset') ||
          message.contains('unavailable');
    }
    return false;
  }

  Future<void> _supplementVideoQualities() async {
    final quality = data.missingVideoQualityBelowHighest;
    if (quality == -1) return;
    final result = await _getVideoUrl(quality);
    if (result case Success(:final response)) {
      data.dash!.video!.merge(response.dash?.video);
    }
  }

  Volume? volume;

  // 视频链接
  /// TODO: merge [DownloadHttp.getVideoUrl].
  ///
  /// 返回 true 表示本次调用后播放链路处于"已就绪或已被接管"的状态；
  /// 返回 false 表示明确失败，调用方可据此回滚页面状态。
  Future<bool> queryVideoUrl({
    bool fromReset = false,
    bool autoFullScreenFlag = false,
  }) async {
    final generation = ++_queryGeneration;
    if (isFileSource) {
      await initPlayerIfNeeded(autoFullScreenFlag);
      return true;
    }
    if (isQuerying) {
      // 并发请求会让本次初始化直接返回，恢复守卫不能一直挂着，
      // 否则之后主动换清晰度时会被误判成"复用现有媒体"而跳过重建
      isRestoringFromPip = false;
      _queryPending = true;
      // 记录本次（最新一次）请求的参数：补跑时必须用最后请求的意愿，
      // 否则"重载视频"/"CDN 切换"（fromReset: true）撞上在途查询时
      // 会被降级成普通查询，续播位置被服务端历史进度覆盖。
      _pendingFromReset = fromReset;
      _pendingAutoFullScreenFlag = autoFullScreenFlag;
      // 已登记补跑，本次不算失败：若返回 false 会让调用方回滚 bvid/cid，
      // 与即将使用新参数执行的补跑产生冲突
      return true;
    }
    isQuerying = true;
    try {
      return await _queryVideoUrl(fromReset, autoFullScreenFlag, generation);
    } finally {
      isQuerying = false;
      if (_queryPending && _isPlaybackOwnedByPip) {
        _queryPending = false;
        final pendingFromReset = _pendingFromReset;
        final pendingAutoFullScreenFlag = _pendingAutoFullScreenFlag;
        unawaited(
          queryVideoUrl(
            fromReset: pendingFromReset,
            autoFullScreenFlag: pendingAutoFullScreenFlag,
          ),
        );
      }
    }
  }

  @pragma('vm:prefer-inline')
  Future<bool> _queryVideoUrl(
    bool fromReset,
    bool autoFullScreenFlag,
    int generation,
  ) async {
    if (plPlayerController.enableSponsorBlock && isBlock && !fromReset) {
      querySponsorBlock(bvid: bvid, cid: cid.value);
    }
    if (PlatformUtils.isMobile || Platform.isLinux) {
      final isWiFi = await ConnectivityUtils.isWiFi;
      if (plPlayerController.cacheVideoQa == null) {
        plPlayerController
          ..cacheVideoQa = isWiFi
              ? Pref.defaultVideoQa
              : Pref.defaultVideoQaCellular
          ..cacheAudioQa = isWiFi
              ? Pref.defaultAudioQa
              : Pref.defaultAudioQaCellular;
      }
      preferCodecs = isWiFi ? Pref.preferCodecs : Pref.preferCodecsCellular;
    }

    final result = await _getVideoUrlWithRetry(VideoQuality.hdrVivid.code);

    if (generation != _queryGeneration) {
      // 已被更新的请求取代：不是失败，后续请求负责收尾
      return true;
    }

    if (result case Success(:final response)) {
      data = response;
      if (data.dash != null) await _supplementVideoQualities();

      languages.value = data.language?.items;
      currLang.value = data.curLanguage;

      volume = data.volume;

      if (!fromReset) {
        final progress = args.remove('progress');
        if (progress != null) {
          defaultST = Duration(milliseconds: progress);
        } else {
          defaultST = Duration(milliseconds: data.lastPlayTime);
        }
        // 服务端 last_play_time 在播完后可能停在总时长处。继续用该位置
        // 打开会让播放器立刻判定结束并暂停，因此已看完一律从头开始。
        final totalMs = data.timeLength;
        if (totalMs != null &&
            totalMs > 0 &&
            defaultST!.inMilliseconds >=
                totalMs - Duration.millisecondsPerSecond) {
          defaultST = Duration.zero;
        }
      }

      if (!isUgc && !fromReset && plPlayerController.enablePgcSkip) {
        if (data.clipInfoList case final clipInfoList?) {
          resetBlock();
          handleSBData(clipInfoList);
        }
      }

      if (data.acceptDesc?.contains('试看') == true) {
        SmartDialog.showToast(
          '该视频为专属视频，仅提供试看',
          displayTime: const Duration(seconds: 3),
        );
      }
      final dash = data.dash;
      if (dash == null) {
        if (data.durl case final durl?) {
          // it will cause all files to be opened simultaneously
          if (durl.length > 1) {
            // TODO: refa
            final sb = StringBuffer('edl://!no_chapters;');
            for (var i in durl) {
              final video = VideoUtils.getCdnUrl(i.playUrls);
              sb.write('%${video.length}%$video,length=${i.length! / 1000};');
            }
            _videoTrack = _audioTrack = null;
            videoUrl = sb.toString();
          } else {
            videoUrl = _selectTrack(durl.single.playUrls);
          }

          audioUrl = '';

          // 实际为FLV/MP4格式，但已被淘汰，这里仅做兜底处理
          final videoQuality = VideoQuality.fromFormat(
            data.quality!,
            data.supportFormats,
          );
          firstVideo = VideoItem(
            id: data.quality!,
            baseUrl: videoUrl,
            codecs: 'avc1',
            quality: videoQuality,
          );
          _setVideoHeight();
          currentDecodeFormats = VideoDecodeFormatType.AVC;
          currentVideoQa.value = videoQuality;
          await initPlayerIfNeeded(autoFullScreenFlag, generation);
          return true;
        } else {
          if (_isPlaybackOwnedByPip && videoPlayerServiceHandler != null) {
            videoPlayerServiceHandler?.extendTransition();
          } else {
            videoPlayerServiceHandler?.endTransition(playing: false);
          }
          SmartDialog.showToast('视频资源不存在');
          if (isRestoringFromPip) {
            // 播放器仍持有有效数据源，只是元数据刷新失败，保留播放状态
            isRestoringFromPip = false;
            return true;
          }
          _autoPlay.value = false;
          videoState.value = false;
          if (plPlayerController.isFullScreen.value) {
            plPlayerController.triggerFullScreen(status: false);
          }
          return false;
        }
      }

      final video = dash.video;
      if (video == null || video.isEmpty) {
        Utils.reportError(
          'null or empty dash video:\n'
          'bvid: $bvid, cid: $cid, seasonId: $seasonId, epId: $epId, '
          'videoType: $_actualVideoType',
        );
        return false;
      }
      final cacheVideoQa = plPlayerController.cacheVideoQa!;
      final (
        int targetQuality,
        FormatItem targetFormat,
        VideoDecodeFormatType targetDecode,
        VideoItem targetVideo,
      ) = VideoUtils.findTargetVideo(
        video,
        cacheVideoQa,
        response.acceptQuality,
        response.supportFormats!,
        preferCodecs,
      );
      firstVideo = targetVideo;
      currentDecodeFormats = targetDecode;
      currentVideoQa.value = VideoQuality.fromCode(targetQuality);
      _setVideoHeight();
      videoUrl = _selectTrack(firstVideo.playUrls);

      AudioItem? firstAudio;
      final audioList = dash.audio;
      if (audioList != null && audioList.isNotEmpty) {
        firstAudio = VideoUtils.findTargetAudio(
          audioList,
          plPlayerController.cacheAudioQa,
        );
        audioUrl = _selectTrack(firstAudio.playUrls, audio: true);
        currentAudioQa = AudioQuality.fromCode(firstAudio.id);
      } else {
        audioUrl = '';
      }
      await initPlayerIfNeeded(autoFullScreenFlag, generation);
      return true;
    } else {
      if (_isPlaybackOwnedByPip && videoPlayerServiceHandler != null) {
        videoPlayerServiceHandler?.extendTransition();
      } else {
        videoPlayerServiceHandler?.endTransition(playing: false);
      }
      if (isRestoringFromPip) {
        // 播放器仍在正常播放，只是元数据刷新失败；不能因此把已有的
        // 播放器区域销毁。消费掉恢复标志，后续操作回到常规流程。
        isRestoringFromPip = false;
        return true;
      }
      _autoPlay.value = false;
      videoState.value = false;
      if (plPlayerController.isFullScreen.value) {
        plPlayerController.triggerFullScreen(status: false);
      }
      result.toast();
      return false;
    }
  }

  late final List<PostSegmentModel> postList = <PostSegmentModel>[];
  void onBlock(BuildContext context) {
    if (postList.isEmpty) {
      postList.add(
        PostSegmentModel(
          segment: Pair(
            first: 0,
            second: plPlayerController.positionInMilliseconds / 1000,
          ),
          category: SegmentType.sponsor,
          actionType: ActionType.skip,
        ),
      );
    }
    if (plPlayerController.isFullScreen.value || showVideoSheet) {
      final child = PostPanel(
        enableSlide: false,
        videoDetailController: this,
        plPlayerController: plPlayerController,
      );
      PageUtils.showVideoBottomSheet(
        context,
        child: plPlayerController.darkVideoPage
            ? Theme(data: ThemeUtils.darkTheme, child: child)
            : child,
      );
    } else {
      childKey.currentState?.showBottomSheet(
        constraints: const BoxConstraints(),
        (context) => PostPanel(
          videoDetailController: this,
          plPlayerController: plPlayerController,
        ),
      );
    }
  }

  late final showVP = true.obs;
  late final viewPointList = <ViewPointSegment>[].obs;

  final RxList<Subtitle> subtitles = RxList<Subtitle>();
  final Map<int, SubtitleData> vttSubtitles = {};
  late final vttSubtitlesIndex = (-1).obs;

  /// 读取/转换本地字幕文件，并把结果写入 [cacheIndex] 槽位。
  ///
  /// 槽位由调用方按"字幕在列表中的真实下标"给出：加载列表里已有的
  /// LocalSubtitle 用 `index - 1`，导入一条新字幕用 `subtitles.length`。
  /// 早期实现一律写 `subtitles.length`，导致已缓存的字幕落在错误槽位、
  /// 每次重选都重新读盘和转换。
  Future<SubtitleData?> loadFileSubtitle({
    required String path,
    required String fileName,
    required int cacheIndex,
  }) async {
    SubtitleData? data;
    if (SubtitleUtils.isJson(fileName)) {
      final file = File(path);
      final stream = file.openRead().transform(utf8.decoder);
      final buffer = StringBuffer();
      await for (final chunk in stream) {
        if (isClosed) return null;
        buffer.write(chunk);
      }
      if (isClosed) return null;
      String sub = buffer.toString();
      sub = await compute<List, String>(
        SubtitleUtils.json2Vtt,
        jsonDecode(sub)['body'],
      );
      if (isClosed) return null;
      data = (isData: true, id: sub);
    } else {
      data = (isData: false, id: path);
    }
    vttSubtitles[cacheIndex] = data;
    return data;
  }

  // 设定字幕轨道
  Future<void> setSubtitle(int index) async {
    if (index <= 0) {
      await plPlayerController.videoPlayerController?.setSubtitleTrack(.no());
      vttSubtitlesIndex.value = index;
      return;
    }

    var subtitle = vttSubtitles[index - 1];
    if (subtitle == null) {
      final rawSub = subtitles[index - 1];
      if (rawSub is LocalSubtitle) {
        subtitle = await loadFileSubtitle(
          path: rawSub.path,
          fileName: PathUtils.subtitleExt,
          cacheIndex: index - 1,
        );
      } else {
        final result = await VideoHttp.getSubtitles(
          subtitles[index - 1].subtitleUrl!,
        );
        if (!isClosed && result != null) {
          subtitle = (isData: true, id: result);
          vttSubtitles[index - 1] = subtitle;
        } else {
          return;
        }
      }
    }
    if (subtitle == null) return;
    await _setSub(index, subtitle);
  }

  Future<void> _setSub(int index, SubtitleData subtitle) async {
    final sub = subtitles[index - 1];

    String subUri = subtitle.id;
    if (subtitle.isData) {
      subUri = 'memory://$subUri';
    }
    await plPlayerController.videoPlayerController?.setSubtitleTrack(
      SubtitleTrack(subUri, sub.lanDoc, sub.lan, uri: true),
    );
    vttSubtitlesIndex.value = index;
  }

  // interactive video
  int? graphVersion;
  EdgeInfoData? steinEdgeInfo;
  late final RxBool showSteinEdgeInfo = false.obs;

  Future<void> getSteinEdgeInfo([int? edgeId]) async {
    steinEdgeInfo = null;
    try {
      final res = await Request().get(
        '/x/stein/edgeinfo_v2',
        queryParameters: {
          'bvid': bvid,
          'graph_version': graphVersion,
          'edge_id': ?edgeId,
        },
      );
      if (res.data['code'] == 0) {
        steinEdgeInfo = EdgeInfoData.fromJson(res.data['data']);
      } else {
        if (kDebugMode) {
          debugPrint('getSteinEdgeInfo error: ${res.data['message']}');
        }
      }
    } catch (e) {
      if (kDebugMode) debugPrint('getSteinEdgeInfo: $e');
    }
  }

  late bool continuePlayingPart = Pref.continuePlayingPart;

  Future<void> _queryPlayInfo() async {
    vttSubtitles.clear();
    vttSubtitlesIndex.value = 0;
    if (plPlayerController.showViewPoints) {
      viewPointList.clear();
    }
    final res = await VideoHttp.playInfo(
      bvid: bvid,
      cid: cid.value,
      seasonId: seasonId,
      epId: epId,
    );
    if (res case Success(:final response)) {
      // interactive video
      if (isUgc && graphVersion == null) {
        try {
          if (ugcIntroCtr.videoDetail.value.rights?.isSteinGate == 1) {
            graphVersion = response.interaction?.graphVersion;
            getSteinEdgeInfo();
          }
        } catch (e) {
          if (kDebugMode) debugPrint('handle stein: $e');
        }
      }

      if (isUgc && continuePlayingPart) {
        continuePlayingPart = false;
        final lastCid = response.lastPlayCid;
        if (lastCid != null && lastCid != 0 && lastCid != cid.value) {
          try {
            final pages = ugcIntroCtr.videoDetail.value.pages;
            if (pages != null && pages.length > 1) {
              final index = pages.indexWhere((item) => item.cid == lastCid);
              if (index != -1) {
                onAddItem(index);
              }
            }
          } catch (_) {}
        }
      }

      if (plPlayerController.showViewPoints &&
          response.viewPoints?.firstOrNull?.type == 2) {
        try {
          final duration = (data.timeLength! / 1000);
          viewPointList.value = response.viewPoints!
              .map((e) => e.toSegment(duration))
              .toList();
        } catch (_) {}
      }

      if (response.subtitle?.subtitles case final sub? when (sub.isNotEmpty)) {
        _setSubtitle(sub);
      } else if (!Accounts.main.isLogin) {
        final res = await DmGrpc.dmView(aid, cid.value);
        if (res case Success(:final response)) {
          if (DmGrpc.dmViewToSubtitle(response) case final sub?
              when (sub.isNotEmpty)) {
            _setSubtitle(sub);
          }
        } else {
          res.toast();
        }
      }
    }
  }

  Future<void> _setSubtitle(List<Subtitle> sub) async {
    subtitles.value = sub;
    final idx = switch (Pref.subtitlePreferenceV2) {
      .off => 0,
      .on => 1,
      .withoutAi => sub.first.lan.startsWith('ai') ? 0 : 1,
      .auto =>
        !sub.first.lan.startsWith('ai') ||
                (PlatformUtils.isMobile &&
                    (await FlutterVolumeController.getVolume() ?? 0.0) <= 0.0)
            ? 1
            : 0,
    };
    await setSubtitle(idx);
  }

  void updateMediaListHistory(int aid) {
    if (args['sortField'] != null) {
      VideoHttp.medialistHistory(
        desc: _mediaDesc ? 1 : 0,
        oid: aid,
        upperMid: args['mediaId'],
      );
    }
  }

  /// 用 controller 当前实际承载的视频身份刷新路由参数 [args]。
  ///
  /// 小窗期间的后台自动连播（`nextPlay` → `onChangeEpisode`）只改写
  /// bvid/aid/cid/epId/seasonId 等字段，从不回写 args；而"小窗展开回大窗"
  /// 会带着 args 重建页面。若不同步，重建出的页面会退回进入小窗时（通常
  /// 就是创建播放列表时）打开的那个视频，列表索引也会一起错位。
  void syncArgsWithPlayingVideo() {
    PipOverlayService.syncPlayingVideoToArgs(
      args,
      videoType: videoType,
      bvid: bvid,
      aid: aid,
      cid: cid.value,
      epId: epId,
      seasonId: seasonId,
      isVertical: isVertical.value,
      cover: cover.value,
      fileEntry: isFileSource ? entry : null,
      // 本地播放的标题取自 entry，不同步会让恢复页停留在上一个视频的标题
      fileTitle: isFileSource ? entry.showTitle : null,
    );
  }

  void makeHeartBeat() {
    if (plPlayerController.enableHeart &&
        !plPlayerController.playerStatus.isCompleted &&
        playedTime != null) {
      try {
        plPlayerController.makeHeartBeat(
          data.timeLength != null
              ? (data.timeLength! - playedTime!.inMilliseconds).abs() <= 1000
                    ? -1
                    : playedTime!.inSeconds
              : playedTime!.inSeconds,
          type: HeartBeatType.completed,
          isManual: true,
          aid: aid,
          bvid: bvid,
          cid: cid.value,
          epid: isUgc ? null : epId,
          seasonId: isUgc ? null : seasonId,
          pgcType: isUgc ? null : pgcType,
          videoType: videoType,
        );
      } catch (_) {}
    }
  }

  @override
  void onClose() {
    if (isEnteringPip) {
      // 正在进入小窗，保留资源：controller 仍持有该视频，
      // 回调必须一并保留，否则小窗期间地址过期无人接管。
      return;
    }
    plPlayerController.onMediaSourceExpired = null;
    plPlayerController.renewWindowsSource = null;
    cid.close();
    if (isFileSource) {
      cacheLocalProgress();
    }
    introScrollCtr?.dispose();
    introScrollCtr = null;
    tabCtr.dispose();
    _nestedScrollController?.dispose();
    subtitles.clear();
    vttSubtitles.clear();
    _toolbarAnimCtr?.dispose();
    _toolbarAnimCtr = null;
    onShowSettingSheet = null;
    super.onClose();
  }

  void onReset({bool isStein = false}) {
    if (isFileSource) {
      cacheLocalProgress();
    }

    playedTime = null;
    defaultST = null;
    _videoTrack = _audioTrack = null;
    videoUrl = null;
    audioUrl = null;

    // 画质/音质属于"上一个视频"的状态：切集窗口内若不清除，画质按钮会
    // 显示旧视频的画质，且 updatePlayer 的 currentVideoQa==null 守卫会
    // 失效（此时 data 也还是旧的）。置空后 UI 与 updatePlayer 都能正确
    // 感知"新视频数据未就绪"。
    // 注意：firstVideo 不在此清除 —— 它只在紧随赋值之后被 _setVideoHeight
    // 读取（363/1108/1163），不存在陈旧读取窗口；置空反而会让
    // header_control:1089 等 5 处调用点被迫加空判。
    currentVideoQa.value = null;
    currentAudioQa = null;

    // danmaku
    savedDanmaku = null;

    // subtitle
    subtitles.clear();
    vttSubtitlesIndex.value = -1;
    vttSubtitles.clear();

    // sponsor block
    // 仅"小窗恢复"这一条路径需要保留片段（播放器与媒体都在续用）。
    // 其余情况（含小窗播放中在后台连播到下一集）都必须清理，
    // 否则上一集的跳过片段会污染新视频。
    // 此前用 isInPipMode 判断过宽：只要在小窗里切集就不清理了。
    if (blockConfig.enableBlock && !isRestoringFromPip) {
      resetBlock();
    }

    // view point
    if (plPlayerController.showViewPoints) {
      viewPointList.clear();
    }

    // volume
    volume = null;

    if (!isFileSource) {
      // language
      languages.value = null;
      currLang.value = null;

      // dm trend
      if (plPlayerController.showDmChart) {
        dmTrend.value = null;
      }

      // interactive video
      if (!isStein) {
        graphVersion = null;
      }
      steinEdgeInfo = null;
      showSteinEdgeInfo.value = false;
    }
  }

  late final Rx<LoadingState<List<double>>?> dmTrend =
      Rx<LoadingState<List<double>>?>(null);
  late final RxBool showDmTrendChart = true.obs;

  Future<void> _getDmTrend() async {
    dmTrend.value = LoadingState<List<double>>.loading();
    try {
      final res = await Request().get(
        'https://bvc.bilivideo.com/pbp/data',
        queryParameters: {
          'aid': aid,
          'bvid': bvid,
          'cid': cid.value,
          'r': 'loader',
        },
        options: Options(
          headers: {
            'user-agent': BrowserUa.pc,
            'origin': 'https://www.bilibili.com',
            'referer': 'https://www.bilibili.com/video/$bvid',
          },
        ),
      );
      dynamic json;
      try {
        json = (res.data['modules'] as List).first['params']['data'];
      } catch (_) {
        json = res.data;
      }
      final data = PbpData.fromJson(json);
      final stepSec = data.stepSec ?? 0;
      if (stepSec != 0 && data.events?.eDefault?.isNotEmpty == true) {
        dmTrend.value = Success(data.events!.eDefault!);
        return;
      }
      dmTrend.value = const Error(null);
    } catch (e) {
      dmTrend.value = const Error(null);
      if (kDebugMode) debugPrint('_getDmTrend: $e');
    }
  }

  void showNoteList(BuildContext context) {
    String? title;
    try {
      title = ugcIntroCtr.videoDetail.value.title;
    } catch (_) {}
    if (plPlayerController.isFullScreen.value || showVideoSheet) {
      final child = NoteListPage(
        oid: aid,
        enableSlide: false,
        heroTag: heroTag,
        isStein: graphVersion != null,
        title: title,
      );
      PageUtils.showVideoBottomSheet(
        context,
        child: plPlayerController.darkVideoPage
            ? Theme(data: ThemeUtils.darkTheme, child: child)
            : child,
      );
    } else {
      childKey.currentState?.showBottomSheet(
        constraints: const BoxConstraints(),
        (context) => NoteListPage(
          oid: aid,
          heroTag: heroTag,
          isStein: graphVersion != null,
          title: title,
        ),
      );
    }
  }

  @pragma('vm:notify-debugger-on-exception')
  bool onSkipSegment() {
    try {
      if (plPlayerController.enableBlock) {
        if (listData.lastOrNull case final SegmentModel item) {
          onSkip(item);
          onRemoveItem(listData.indexOf(item), item);
          return true;
        }
      }
    } catch (e, s) {
      Utils.reportError(e, s);
    }
    return false;
  }

  void toAudioPage() {
    int? id;
    int? extraId;
    PlaylistSource from = .UP_ARCHIVE;
    if (isPlayAll) {
      id = args['mediaId'];
      extraId = sourceType.extraId;
      from = sourceType.playlistSource!;
    } else if (isUgc) {
      try {
        id = ugcIntroCtr.videoDetail.value.ugcSeason?.id;
        if (id != null) {
          extraId = 8;
          from = .MEDIA_LIST;
        }
      } catch (_) {}
    }
    AudioPage.toAudioPage(
      itemType: 1,
      id: id,
      oid: aid,
      subId: [cid.value],
      from: from,
      heroTag: _autoPlay.value ? heroTag : null,
      start: playedTime,
      audioUrl: audioUrl,
      grpc: false,
      extraId: extraId,
      offline: isFileSource,
      playlist: isFileSource
          ? List<BiliDownloadEntryInfo>.from(localIntroCtr.list)
          : null,
      index: isFileSource ? localIntroCtr.index.rawValue : null,
    );
  }

  Future<void> onDownload(BuildContext context) async {
    VideoDetailData? videoDetail;
    List<ugc.BaseEpisodeItem>? episodes;
    PgcInfoModel? pgcItem;
    if (isUgc) {
      try {
        videoDetail = ugcIntroCtr.videoDetail.value;
        if (videoDetail.ugcSeason?.sections case final sections?) {
          episodes = <ugc.BaseEpisodeItem>[];
          for (final i in sections) {
            if (i.episodes case final e?) {
              episodes.addAll(e);
            }
          }
        } else {
          episodes = videoDetail.pages;
        }
      } catch (e, s) {
        if (kDebugMode) {
          debugPrint('download ugc: $e\n\n$s');
        }
      }
    } else {
      try {
        pgcItem = pgcIntroCtr.pgcItem;
        episodes = pgcItem.episodes;
      } catch (e, s) {
        if (kDebugMode) {
          debugPrint('download pgc: $e\n\n$s');
        }
      }
    }
    if (episodes != null && episodes.isNotEmpty) {
      final downloadService = Get.find<DownloadService>();
      await downloadService.waitForInitialization;
      if (!context.mounted) {
        return;
      }
      final Set<int> cidSet = downloadService.downloadList
          .followedBy(downloadService.waitDownloadQueue)
          .map((e) => e.cid)
          .toSet();
      final targetCid = isUgc && videoDetail?.hasSeason == true
          ? ugcIntroCtr.seasonCid ?? cid.value
          : cid.value;
      final index = episodes.indexWhere((e) => e.cid == targetCid);

      showModalBottomSheet(
        context: context,
        useSafeArea: true,
        isScrollControlled: true,
        constraints: const BoxConstraints(),
        builder: (context) {
          final maxChildSize =
              PlatformUtils.isMobile && !MediaQuery.isPortraitOf(context)
              ? 1.0
              : 0.7;
          final child = DraggableScrollableSheet(
            snap: true,
            expand: false,
            minChildSize: 0,
            snapSizes: [maxChildSize],
            maxChildSize: maxChildSize,
            initialChildSize: maxChildSize,
            builder: (context, scrollController) => DownloadPanel(
              index: index,
              videoDetail: videoDetail,
              pgcItem: pgcItem,
              episodes: episodes!,
              scrollController: scrollController,
              videoDetailController: this,
              heroTag: heroTag,
              ugcIntroController: isUgc ? ugcIntroCtr : null,
              cidSet: cidSet,
            ),
          );
          return ModalBottomSheetLayout.width(child: child);
        },
      );
    }
  }

  void editPlayUrl() {
    String videoUrl = this.videoUrl ?? '';
    String audioUrl = this.audioUrl ?? '';
    Widget textField({
      required String label,
      required String initialValue,
      required ValueChanged<String> onChanged,
    }) => TextFormField(
      minLines: 1,
      maxLines: 3,
      onChanged: onChanged,
      initialValue: initialValue,
      decoration: InputDecoration(
        label: Text(label),
        border: const OutlineInputBorder(),
      ),
    );
    showDialog(
      context: Get.context!,
      builder: (context) => AlertDialog(
        constraints: Style.dialogFixedConstraints,
        title: const Text('播放地址'),
        content: Column(
          spacing: 20,
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            textField(
              label: 'Video Url',
              initialValue: videoUrl,
              onChanged: (value) => videoUrl = value,
            ),
            textField(
              label: 'Audio Url',
              initialValue: audioUrl,
              onChanged: (value) => audioUrl = value,
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () {
              Get.back();
              _videoTrack = _audioTrack = null;
              this.videoUrl = videoUrl;
              this.audioUrl = audioUrl;
              playerInit();
            },
            child: const Text('确定'),
          ),
        ],
      ),
    );
  }

  @pragma('vm:notify-debugger-on-exception')
  Future<void> onCast() async {
    SmartDialog.showLoading();
    final res = await VideoHttp.tvPlayUrl(
      cid: cid.value,
      objectId: epId ?? aid,
      playurlType: epId != null ? 2 : 1,
      qn: currentVideoQa.value?.code,
    );
    SmartDialog.dismiss();
    if (res case Success(:final response)) {
      final first = response.durl?.firstOrNull;
      if (first == null || first.playUrls.isEmpty) {
        SmartDialog.showToast('不支持投屏');
        return;
      }
      final url = VideoUtils.getCdnUrl(first.playUrls);

      String? title;
      try {
        if (isUgc) {
          title = Get.find<UgcIntroController>(
            tag: heroTag,
          ).videoDetail.value.title;
        } else {
          title = Get.find<PgcIntroController>(
            tag: heroTag,
          ).videoDetail.value.title;
        }
      } catch (_) {}
      if (kDebugMode) {
        debugPrint(title);
      }
      Get.toNamed(
        '/dlna',
        parameters: {
          'url': url,
          'title': ?title,
        },
      );
    } else {
      res.toast();
    }
  }
}
