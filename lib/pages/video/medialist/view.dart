import 'package:PiliPlus/common/widgets/badge.dart';
import 'package:PiliPlus/common/widgets/button/icon_button.dart';
import 'package:PiliPlus/common/widgets/dialog/dialog.dart';
import 'package:PiliPlus/common/widgets/flutter/refresh_indicator.dart';
import 'package:PiliPlus/common/widgets/image/image_save.dart';
import 'package:PiliPlus/common/widgets/image/network_img_layer.dart';
import 'package:PiliPlus/common/widgets/stat/stat.dart';
import 'package:PiliPlus/models/common/badge_type.dart';
import 'package:PiliPlus/models/common/stat_type.dart';
import 'package:PiliPlus/models_new/media_list/media_list.dart';
import 'package:PiliPlus/models_new/video/video_detail/episode.dart';
import 'package:PiliPlus/pages/common/slide/common_slide_page.dart';
import 'package:PiliPlus/utils/duration_utils.dart';
import 'package:PiliPlus/utils/platform_utils.dart';
import 'package:easy_debounce/easy_throttle.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';
import 'package:material_design_icons_flutter/material_design_icons_flutter.dart';
import 'package:material_ui/material_ui.dart';

class MediaListPanel extends CommonSlidePage {
  const MediaListPanel({
    super.key,
    required this.mediaList,
    required this.onChangeEpisode,
    this.panelTitle,
    required this.bvid,
    required this.loadMoreMedia,
    required this.count,
    required this.desc,
    required this.onReverse,
    required this.loadPrevious,
    this.onDelete,
  });

  final RxList<MediaListItemModel> mediaList;
  final ValueChanged<BaseEpisodeItem> onChangeEpisode;
  final String? panelTitle;
  final String bvid;
  final VoidCallback loadMoreMedia;
  final int? count;
  final bool desc;
  final VoidCallback onReverse;
  final RefreshCallback? loadPrevious;
  final void Function(MediaListItemModel item)? onDelete;

  @override
  State<MediaListPanel> createState() => _MediaListPanelState();
}

class _MediaListPanelState extends State<MediaListPanel>
    with SingleTickerProviderStateMixin, CommonSlideMixin {
  static const _itemExtent = 112.0;
  static const _topPadding = 7.0;
  ScrollController? _controller;

  Widget _buildViewport(BuildContext context, BoxConstraints constraints) {
    // 面板的可用高度随横竖屏和弹出方式而变，首次布局时再计算居中位置。
    if (_controller == null) {
      final index = widget.mediaList.indexWhere((e) => e.bvid == widget.bvid);
      final center = _topPadding + (index + 0.5) * _itemExtent;
      _controller = ScrollController(
        keepScrollOffset: false,
        initialScrollOffset: (center - constraints.maxHeight / 2).clamp(
          0.0,
          double.infinity,
        ),
      );
    }
    return enableSlide ? slideList() : buildList();
  }

  @override
  Widget buildPage() {
    return Material(
      color: theme.colorScheme.surface,
      child: Column(
        children: [
          Container(
            height: 45,
            decoration: BoxDecoration(
              border: Border(
                bottom: BorderSide(
                  color: theme.colorScheme.outline.withValues(alpha: 0.1),
                ),
              ),
            ),
            child: Row(
              children: [
                const SizedBox(width: 16),
                Expanded(
                  child: Text(
                    widget.panelTitle ?? '稍后再看',
                    style: const TextStyle(fontSize: 16),
                  ),
                ),
                iconButton(
                  iconSize: 20,
                  tooltip: widget.desc ? '顺序播放' : '倒序播放',
                  icon: widget.desc
                      ? const Icon(MdiIcons.sortAscending)
                      : const Icon(MdiIcons.sortDescending),
                  onPressed: () {
                    Get.back();
                    widget.onReverse();
                  },
                ),
                iconButton(
                  iconSize: 20,
                  tooltip: '关闭',
                  icon: const Icon(Icons.close),
                  onPressed: Get.back,
                ),
                const SizedBox(width: 14),
              ],
            ),
          ),
          Expanded(child: LayoutBuilder(builder: _buildViewport)),
        ],
      ),
    );
  }

  @override
  Widget buildList() {
    final theme = Theme.of(context);
    return widget.loadPrevious != null
        ? refreshIndicator(
            onRefresh: _loadPrevious,
            child: _buildList(theme),
          )
        : _buildList(theme);
  }

  /// 距底部不足该阈值时预取下一页。
  static const double _loadMoreThreshold = 400;

  void _loadMore() {
    final count = widget.count;
    if (count != null && widget.mediaList.length >= count) return;
    widget.loadMoreMedia();
  }

  bool _loadingPrevious = false;

  Future<void> _loadPrevious() async {
    final load = widget.loadPrevious;
    if (load == null || _loadingPrevious || widget.mediaList.isEmpty) return;
    _loadingPrevious = true;
    final first = widget.mediaList.first;
    try {
      await load();
      final controller = _controller;
      if (!mounted || controller == null || !controller.hasClients) return;
      final inserted = widget.mediaList.indexOf(first);
      if (inserted > 0) {
        controller.jumpTo(controller.offset + inserted * _itemExtent);
      }
    } finally {
      _loadingPrevious = false;
    }
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  bool _onScroll(ScrollNotification notification) {
    if (notification.depth != 0) return false;
    if (notification is ScrollEndNotification &&
        notification.metrics.extentBefore == 0 &&
        widget.loadPrevious != null) {
      _loadPrevious();
      return false;
    }
    if (notification.metrics.extentAfter < _loadMoreThreshold) {
      // 节流兜底：滚动通知很密集，避免在闩锁之外再堆积请求。
      // controller 侧的 _mediaRequest 是主守卫，这里是次级的。
      EasyThrottle.throttle(
        'mediaListLoadMore',
        const Duration(seconds: 1),
        _loadMore,
      );
    }
    return false;
  }

  Widget _buildList(ThemeData theme) {
    final showDelBtn = widget.onDelete != null && widget.mediaList.length > 1;
    // 加载触发放在滚动通知里，而不是 itemBuilder：
    // itemBuilder 会在构建/布局期间被反复调用，在那里发网络请求
    // 会产生大量重复请求（count 为空的列表源尤其明显）。
    return NotificationListener<ScrollNotification>(
      onNotification: _onScroll,
      child: CustomScrollView(
        controller: _controller,
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: [
          SliverPadding(
            padding: EdgeInsets.only(
              top: _topPadding,
              bottom: MediaQuery.viewPaddingOf(context).bottom + 100,
            ),
            sliver: Obx(
              () => SliverFixedExtentList.builder(
                itemExtent: _itemExtent,
                itemCount: widget.mediaList.length,
                itemBuilder: (context, index) {
                  final item = widget.mediaList[index];
                  final isCurr = item.bvid == widget.bvid;
                  return _buildItem(index, item, isCurr, showDelBtn);
                },
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildItem(
    int index,
    MediaListItemModel item,
    bool isCurr,
    bool showDelBtn,
  ) {
    void onLongPress() => imageSaveDialog(
      title: item.title,
      cover: item.cover,
      aid: item.aid,
      bvid: item.bvid,
    );
    return Padding(
      padding: const EdgeInsets.only(bottom: 2),
      child: SizedBox(
        height: 110,
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            onTap: () {
              if (item.type != 2) {
                SmartDialog.showToast('不支持播放该类型视频');
                return;
              }
              Get.back();
              widget.onChangeEpisode(item);
            },
            onLongPress: onLongPress,
            onSecondaryTap: PlatformUtils.isMobile ? null : onLongPress,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 5,
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Stack(
                        clipBehavior: Clip.none,
                        children: [
                          NetworkImgLayer(
                            src: item.cover,
                            width: 160,
                            height: 100,
                          ),
                          if (item.badge?.isNotEmpty == true)
                            PBadge(
                              text: item.badge,
                              right: 6.0,
                              top: 6.0,
                              type: switch (item.badge) {
                                '充电专属' => PBadgeType.error,
                                _ => PBadgeType.primary,
                              },
                            ),
                          PBadge(
                            text: DurationUtils.formatDuration(
                              item.duration,
                            ),
                            right: 6.0,
                            bottom: 6.0,
                            type: PBadgeType.gray,
                          ),
                        ],
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              item.title!,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontWeight: isCurr ? FontWeight.bold : null,
                                color: isCurr
                                    ? theme.colorScheme.primary
                                    : null,
                              ),
                            ),
                            if (item.type == 24 &&
                                item.intro?.isNotEmpty == true) ...[
                              const SizedBox(height: 3),
                              Text(
                                item.intro!,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 13,
                                  color: theme.colorScheme.outline,
                                ),
                              ),
                            ],
                            const Spacer(),
                            Text(
                              item.upper!.name!,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 12,
                                color: theme.colorScheme.outline,
                              ),
                            ),
                            if (item.type == 2) ...[
                              const SizedBox(height: 3),
                              Row(
                                spacing: 8,
                                children: [
                                  StatWidget(
                                    type: StatType.play,
                                    value: item.cntInfo!.play,
                                  ),
                                  StatWidget(
                                    type: StatType.danmaku,
                                    value: item.cntInfo!.danmaku,
                                  ),
                                ],
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                if (showDelBtn && !isCurr)
                  Positioned(
                    right: 12,
                    bottom: -6,
                    child: InkWell(
                      customBorder: const CircleBorder(),
                      onTap: () => showConfirmDialog(
                        context: context,
                        title: const Text('确定移除该视频？'),
                        onConfirm: () => widget.onDelete!(item),
                      ),
                      onLongPress: () => widget.onDelete!(item),
                      child: Padding(
                        padding: const EdgeInsets.all(9),
                        child: Icon(
                          Icons.clear,
                          size: 18,
                          color: theme.colorScheme.outline,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
