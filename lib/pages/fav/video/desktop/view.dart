import 'dart:async';
import 'dart:math' as math;

import 'package:PiliPlus/grpc/bilibili/app/listener/v1.pbenum.dart'
    show PlaylistSource;
import 'package:PiliPlus/http/fav.dart';
import 'package:PiliPlus/models/common/fav_order_type.dart';
import 'package:PiliPlus/models/common/video/source_type.dart';
import 'package:PiliPlus/models_new/fav/fav_detail/media.dart';
import 'package:PiliPlus/models_new/fav/fav_folder/list.dart';
import 'package:PiliPlus/pages/audio/view.dart';
import 'package:PiliPlus/pages/fav/video/desktop/collection.dart';
import 'package:PiliPlus/pages/fav/video/desktop/sorter.dart';
import 'package:PiliPlus/pages/fav/video/desktop/widgets.dart';
import 'package:PiliPlus/utils/accounts.dart';
import 'package:PiliPlus/utils/page_utils.dart';
import 'package:PiliPlus/utils/storage_pref.dart';
import 'package:PiliPlus/utils/utils.dart';
import 'package:flutter/services.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart' show Get, GetNavigation;
import 'package:material_ui/material_ui.dart';

enum _Action {
  play('播放'),
  link('复制链接'),
  copy('复制到'),
  move('移动到'),
  remove('取消收藏');

  const _Action(this.label);
  final String label;
}

class DesktopFavorites extends StatefulWidget {
  const DesktopFavorites({
    super.key,
    required this.folders,
    this.initialId,
    this.onReorder,
    required this.sidebar,
    required this.refreshFolders,
    this.read,
  });
  final List<FavFolderInfo> folders;
  final int? initialId;
  final ReorderCallback? onReorder;
  final ScrollController sidebar;
  final Future<void> Function() refreshFolders;
  final ReadFavorites? read;

  @override
  State<DesktopFavorites> createState() => _DesktopFavoritesState();
}

class _DesktopFavoritesState extends State<DesktopFavorites> {
  final _cache = <int, FavoriteCollection>{};
  final _search = TextEditingController();
  final _filter = TextEditingController();
  final _focus = FocusNode();
  final _searchFocus = FocusNode();
  final _filterFocus = FocusNode();
  late FavoriteCollection _data;
  late ScrollController _scroll;
  Timer? _timer;
  bool _sorting = false,
      _collapsed = false,
      _manage = false,
      _busy = false,
      _all = false;
  double _width = 240;
  FavFolderInfo get _folder =>
      widget.folders.firstWhere((e) => e.id == _data.folder);
  bool get _ctrl =>
      HardwareKeyboard.instance.isControlPressed ||
      HardwareKeyboard.instance.isMetaPressed;
  bool get _selecting => _manage || _data.selected.isNotEmpty;
  bool get _editing => _searchFocus.hasFocus || _filterFocus.hasFocus;

  @override
  void initState() {
    super.initState();
    _open(
      widget.folders
          .firstWhere(
            (e) => e.id == widget.initialId,
            orElse: () => widget.folders.first,
          )
          .id,
      initial: true,
    );
  }

  @override
  void didUpdateWidget(DesktopFavorites oldWidget) {
    super.didUpdateWidget(oldWidget);
    final ids = widget.folders.map((e) => e.id).toSet();
    _cache.removeWhere((id, _) => !ids.contains(id));
    if (!ids.contains(_data.folder)) _open(widget.folders.first.id);
  }

  @override
  void dispose() {
    _timer?.cancel();
    _scroll.dispose();
    _focus.dispose();
    _filterFocus.dispose();
    _searchFocus.dispose();
    _filter.dispose();
    _search.dispose();
    super.dispose();
  }

  void _open(int id, {bool initial = false, FavoriteCollection? query}) {
    _timer?.cancel();
    _sorting = false;
    if (!initial) {
      _data.clearSelection();
      if (_scroll.hasClients) _data.offset = _scroll.offset;
      _scroll.dispose();
    }
    _manage = false;
    _data = query ?? _cache.putIfAbsent(id, () => FavoriteCollection(id));
    _all = _data.global;
    if (_search.text != _data.keyword) _search.text = _data.keyword;
    _scroll = ScrollController(
      initialScrollOffset: _data.offset,
      keepScrollOffset: false,
    )..addListener(_nearEnd);
    if (_data.page == 1 && _data.error == null) unawaited(_load());
  }

  void _nearEnd() {
    if (_sorting) return;
    if ((_data.items.isEmpty ||
            (_scroll.hasClients &&
                _scroll.position.hasContentDimensions &&
                _scroll.position.extentAfter < 360)) &&
        !_busy &&
        _data.error == null) {
      unawaited(_load());
    }
  }

  void _fillViewport() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _nearEnd();
    });
  }

  ReadFavorites get _read =>
      widget.read ??
      (folder, page, keyword, global, order) => FavHttp.userFavFolderDetail(
        mediaId: folder,
        pn: page,
        ps: FavoriteCollection.pageSize,
        keyword: keyword,
        type: global ? 1 : 0,
        order: order,
      );

  Future<void> _load() async {
    final data = _data;
    if (data.loading || data.end) return;
    await data.load(_read);
    if (mounted && data == _data) {
      setState(() {});
      _fillViewport();
    }
  }

  void _query({
    FavOrderType? order,
    bool manual = false,
    bool refresh = false,
  }) {
    final id = _data.folder;
    final keyword = _search.text.trim();
    final global = keyword.isNotEmpty && _all;
    final sort = manual ? null : order ?? _data.order;
    if (!refresh &&
        keyword == _data.keyword &&
        global == _data.global &&
        sort == _data.order) {
      return;
    }
    if (refresh || sort != _data.order) _cache.remove(id);
    final next = FavoriteCollection(
      id,
      keyword: keyword,
      global: global,
      order: sort,
    );
    setState(
      () => _open(
        id,
        query: keyword.isEmpty ? _cache.putIfAbsent(id, () => next) : next,
      ),
    );
  }

  void _play(FavDetailItemModel item, {bool playlist = false}) {
    if (item.attr == 1 || item.attr == 9) {
      SmartDialog.showToast('视频已失效');
    } else if (item.type == 12) {
      AudioPage.toAudioPage(
        oid: item.id!,
        itemType: 3,
        from: PlaylistSource.AUDIO_CARD,
      );
    } else if (item.type == 24 && item.ogv != null) {
      PageUtils.viewPgc(seasonId: item.ogv!.seasonId, epId: item.id);
    } else if (item.ugc?.firstCid != null) {
      PageUtils.toVideoPage(
        bvid: item.bvid,
        cid: item.ugc!.firstCid!,
        cover: item.cover,
        title: item.title,
        extraArguments: !_data.global && (playlist || Pref.enablePlayAll)
            ? {
                'sourceType': SourceType.fav,
                'mediaId': _folder.id,
                'oid': item.id,
                'isContinuePlaying': true,
                'favTitle': _folder.title,
                'count': _folder.mediaCount,
                'desc': true,
                'isOwner': true,
              }
            : null,
      );
    } else {
      SmartDialog.showToast('暂时无法播放该内容');
    }
  }

  Future<void> _details() async {
    final folder = _folder;
    await Get.toNamed(
      '/favDetail',
      arguments: folder,
      parameters: {
        'mediaId': folder.id.toString(),
        'heroTag': Utils.makeHeroTag(folder.id),
      },
    );
    if (!mounted) return;
    await widget.refreshFolders();
    if (mounted && _data.folder == folder.id) _query(refresh: true);
  }

  Future<void> _apply(_Action action, Set<String> keys, [int? target]) async {
    if (_busy || keys.isEmpty || _data.global) return;
    final data = _data;
    final source = _folder;
    final copy = action == _Action.copy;
    if (action == _Action.remove) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('取消收藏'),
          content: Text('从「${source.title}」移除 ${keys.length} 项？'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('返回'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('确认移除'),
            ),
          ],
        ),
      );
      if (confirmed != true) return;
    } else {
      target ??= await chooseFolder(
        context,
        widget.folders,
        source.id,
        action.label,
      );
      if (target == null || target == source.id) return;
    }
    if (!mounted || data != _data || _busy) return;
    _timer?.cancel();
    setState(() => _busy = true);
    final pending = keys.toList();
    final done = <String>{};
    String? error;
    try {
      for (var i = 0; i < pending.length; i += 20) {
        final batch = pending.skip(i).take(20).toList();
        final resources = batch.join(',');
        final result = action == _Action.remove
            ? await FavHttp.favVideo(
                resources: resources,
                delIds: source.id.toString(),
              )
            : await FavHttp.copyOrMoveFav(
                isCopy: copy,
                isFav: true,
                srcMediaId: source.id,
                tarMediaId: target,
                mid: copy ? Accounts.main.mid : null,
                resources: resources,
              );
        if (!result.isSuccess) {
          error = result.toString();
          break;
        }
        done.addAll(batch);
      }
    } catch (e) {
      error = '请求失败，请重试';
    }
    if (!mounted) return;
    setState(() {
      _busy = false;
      if (done.isNotEmpty) {
        _cache.remove(target);
        if (!copy) {
          data.remove(done);
          if (_cache[source.id] != data) _cache[source.id]?.remove(done);
        }
      }
      data.clearSelection();
      data.selected.addAll(keys.difference(done));
      _manage = data.selected.isNotEmpty;
    });
    SmartDialog.showToast(
      error == null
          ? '已完成 ${done.length} 项'
          : '已完成 ${done.length} 项，剩余项已选中。$error',
    );
    if (done.isNotEmpty) unawaited(widget.refreshFolders());
    _fillViewport();
  }

  Future<void> _menu(FavDetailItemModel item, Offset point) async {
    final data = _data;
    final keys = _keys(item);
    final overlay =
        Overlay.of(context).context.findRenderObject()! as RenderBox;
    final action = await showMenu<_Action>(
      context: context,
      position: RelativeRect.fromSize(
        overlay.globalToLocal(point) & Size.zero,
        overlay.size,
      ),
      items: [
        for (final action in _Action.values)
          if (action == _Action.play ||
              (action == _Action.link
                  ? item.bvid != null
                  : !data.global && item.selectable))
            PopupMenuItem(
              value: action,
              child: Text(
                action.index >= 2 && keys.length > 1
                    ? '${action.label}（${keys.length} 项）'
                    : action.label,
              ),
            ),
      ],
    );
    if (!mounted || data != _data || action == null) return;
    if (action == _Action.play) {
      _play(item);
    } else if (action == _Action.link) {
      await Clipboard.setData(
        ClipboardData(text: 'https://www.bilibili.com/video/${item.bvid}'),
      );
      SmartDialog.showToast('已复制链接');
    } else {
      await _apply(action, keys);
    }
  }

  Set<String> _keys(FavDetailItemModel item) =>
      _data.selected.contains(item.resource)
      ? {..._data.selected}
      : {item.resource};

  void _selectAll() => setState(() {
    _manage = true;
    _data.selected.addAll(
      _data.items.where((e) => e.selectable).map((e) => e.resource),
    );
  });

  void _exit() => setState(() {
    _manage = false;
    _data.clearSelection();
  });

  KeyEventResult _key(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent || _busy || _sorting) {
      return KeyEventResult.ignored;
    }
    final key = event.logicalKey;
    if (_ctrl && key == LogicalKeyboardKey.keyF) {
      _searchFocus.requestFocus();
      _search.selection = TextSelection(
        baseOffset: 0,
        extentOffset: _search.text.length,
      );
    } else if (key == LogicalKeyboardKey.escape && _editing) {
      _focus.requestFocus();
    } else if (_editing || _data.global) {
      return KeyEventResult.ignored;
    } else if (_ctrl && key == LogicalKeyboardKey.keyA) {
      _selectAll();
    } else if (key == LogicalKeyboardKey.escape && _selecting) {
      _exit();
    } else if (key == LogicalKeyboardKey.delete && _data.selected.isNotEmpty) {
      unawaited(_apply(_Action.remove, {..._data.selected}));
    } else {
      return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) => Focus(
    focusNode: _focus,
    autofocus: true,
    onKeyEvent: _key,
    child: AbsorbPointer(
      absorbing: _busy,
      child: LayoutBuilder(
        builder: (context, box) {
          final wide = box.maxWidth >= 760;
          final width = math.min(_width, box.maxWidth - 480);
          final show = wide && !_collapsed;
          return Row(
            children: [
              if (show) ...[
                SizedBox(
                  width: width,
                  child: AbsorbPointer(
                    absorbing: _sorting,
                    child: FolderSidebar(
                      folders: widget.folders,
                      onReorder: _busy ? null : widget.onReorder,
                      current: _folder.id,
                      controller: widget.sidebar,
                      filter: _filter,
                      focus: _filterFocus,
                      onSelect: (id) {
                        _focus.requestFocus();
                        if (id != _folder.id) setState(() => _open(id));
                      },
                      onDrop: (id, drag) {
                        if (drag.source == _data.folder) {
                          unawaited(
                            _apply(
                              _ctrl ? _Action.copy : _Action.move,
                              drag.keys,
                              id,
                            ),
                          );
                        }
                      },
                    ),
                  ),
                ),
                MouseRegion(
                  cursor: SystemMouseCursors.resizeColumn,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onHorizontalDragUpdate: (event) => setState(
                      () => _width = (width + event.delta.dx).clamp(
                        185,
                        math.min(380, box.maxWidth - 480),
                      ),
                    ),
                    child: const VerticalDivider(width: 9),
                  ),
                ),
              ],
              Expanded(
                key: const ValueKey('favorite-content'),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  child: _sorting
                      ? FavoriteSorter(
                          folder: _folder,
                          read: _read,
                          write: (sort) =>
                              FavHttp.sortFav(mediaId: _folder.id, sort: sort),
                          initialOffset: _data.order == null ? _data.offset : 0,
                          onClose: (verified, attempted) {
                            _focus.requestFocus();
                            setState(() {
                              if (verified != null) {
                                _cache[verified.folder] = verified;
                                _open(verified.folder, query: verified);
                              } else if (attempted) {
                                _cache.remove(_data.folder);
                                _open(_data.folder);
                              } else {
                                _open(_data.folder, query: _data);
                              }
                            });
                          },
                        )
                      : Column(
                          children: [
                            _header(wide),
                            _tools(
                              box.maxWidth - (show ? width + 9 : 0) >= 640,
                            ),
                            if (_selecting) _batch(),
                            if (_busy) const LinearProgressIndicator(),
                            Expanded(
                              child:
                                  NotificationListener<
                                    ScrollMetricsNotification
                                  >(
                                    onNotification: (notification) {
                                      if (notification.depth == 0) {
                                        _fillViewport();
                                      }
                                      return false;
                                    },
                                    child: _contents(),
                                  ),
                            ),
                          ],
                        ),
                ),
              ),
            ],
          );
        },
      ),
    ),
  );

  Widget _header(bool wide) => Row(
    children: [
      IconButton(
        tooltip: wide ? (_collapsed ? '展开侧栏' : '收起侧栏') : '切换收藏夹',
        icon: Icon(wide ? Icons.view_sidebar_outlined : Icons.folder_open),
        onPressed: () async {
          if (wide) {
            setState(() => _collapsed = !_collapsed);
          } else {
            final id = await chooseFolder(
              context,
              widget.folders,
              null,
              '切换收藏夹',
            );
            if (mounted && id != null) setState(() => _open(id));
          }
        },
      ),
      Expanded(
        child: Text(
          _data.global ? '全部收藏夹' : '${_folder.title} · ${_folder.mediaCount}',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: Theme.of(context).textTheme.titleMedium,
        ),
      ),
      if (_data.keyword.isEmpty)
        IconButton.filledTonal(
          tooltip: '播放全部',
          icon: const Icon(Icons.playlist_play),
          onPressed: () {
            final first = _data.items
                .where(
                  (e) => e.ugc?.firstCid != null && e.attr != 1 && e.attr != 9,
                )
                .firstOrNull;
            if (first != null) _play(first, playlist: true);
          },
        ),
      IconButton(
        tooltip: '刷新',
        icon: const Icon(Icons.refresh),
        onPressed: () {
          _query(refresh: true);
          unawaited(widget.refreshFolders());
        },
      ),
      IconButton(
        tooltip: '收藏夹详情与设置',
        icon: const Icon(Icons.more_horiz),
        onPressed: _details,
      ),
    ],
  );

  Widget _tools(bool roomy) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 6),
    child: Row(
      children: [
        Expanded(
          child: TextField(
            controller: _search,
            focusNode: _searchFocus,
            onChanged: (_) {
              _timer?.cancel();
              _timer = Timer(const Duration(milliseconds: 300), _query);
              setState(() {});
            },
            onSubmitted: (_) => _query(),
            decoration: InputDecoration(
              isDense: true,
              filled: true,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(22),
                borderSide: BorderSide.none,
              ),
              hintText: _all ? '搜索全部收藏夹' : '搜索当前收藏夹',
              prefixIcon: IconButton(
                tooltip: _all ? '切换为当前收藏夹' : '切换为全部收藏夹',
                icon: Icon(_all ? Icons.travel_explore : Icons.search),
                onPressed: () {
                  setState(() => _all = !_all);
                  _query();
                  _searchFocus.requestFocus();
                },
              ),
              suffixIcon: _search.text.isEmpty
                  ? null
                  : IconButton(
                      icon: const Icon(Icons.close),
                      onPressed: () {
                        _search.clear();
                        _query();
                        setState(() {});
                      },
                    ),
            ),
          ),
        ),
        PopupMenuButton<String>(
          tooltip: _data.order?.label ?? '手动顺序',
          initialValue: _data.order?.name ?? 'manual',
          icon: roomy ? null : const Icon(Icons.sort),
          onSelected: (order) => order == 'manual'
              ? _query(manual: true)
              : _query(order: FavOrderType.values.byName(order)),
          itemBuilder: (_) => [
            const PopupMenuItem(value: 'manual', child: Text('手动顺序')),
            for (final order in FavOrderType.values)
              PopupMenuItem(value: order.name, child: Text(order.label)),
          ],
          child: roomy
              ? Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.sort, size: 19),
                      const SizedBox(width: 6),
                      Text(_data.order?.label ?? '手动顺序'),
                      const Icon(Icons.arrow_drop_down),
                    ],
                  ),
                )
              : null,
        ),
        if (!_selecting && _search.text.isEmpty)
          IconButton(
            tooltip: '拖拽排序',
            icon: const Icon(Icons.low_priority),
            onPressed: () {
              _timer?.cancel();
              _focus.unfocus();
              if (_scroll.hasClients) _data.offset = _scroll.offset;
              setState(() => _sorting = true);
            },
          ),
        if (!_data.global && roomy)
          FilledButton.tonalIcon(
            onPressed: () =>
                _selecting ? _exit() : setState(() => _manage = true),
            icon: const Icon(Icons.checklist),
            label: Text(_selecting ? '退出管理' : '批量管理'),
          )
        else if (!_data.global)
          IconButton(
            tooltip: _selecting ? '退出管理' : '批量管理',
            isSelected: _selecting,
            icon: const Icon(Icons.checklist),
            onPressed: () =>
                _selecting ? _exit() : setState(() => _manage = true),
          ),
      ],
    ),
  );

  Widget _batch() => SingleChildScrollView(
    scrollDirection: Axis.horizontal,
    child: Row(
      children: [
        Text('已选 ${_data.selected.length} 项'),
        TextButton(onPressed: _selectAll, child: const Text('全选已加载')),
        for (final action in [_Action.copy, _Action.move, _Action.remove])
          TextButton(
            onPressed: _data.selected.isEmpty
                ? null
                : () => _apply(action, {..._data.selected}),
            child: Text(action.label),
          ),
        TextButton(onPressed: _exit, child: const Text('完成')),
      ],
    ),
  );

  Widget _contents() {
    final data = _data;
    Widget status() => data.error != null
        ? TextButton(
            onPressed: () => setState(() {
              unawaited(_load());
            }),
            child: Text('${data.error} · 重试'),
          )
        : data.end
        ? Text(data.keyword.isEmpty ? '暂无收藏' : '没有匹配的内容')
        : data.loading
        ? const CircularProgressIndicator()
        : TextButton(onPressed: _load, child: const Text('加载更多'));
    if (data.items.isEmpty) return Center(child: status());
    return LayoutBuilder(
      builder: (context, box) {
        return CustomScrollView(
          key: ObjectKey(data),
          controller: _scroll,
          slivers: [
            SliverGrid.builder(
              gridDelegate: favoriteGrid(box.maxWidth),
              itemCount: data.items.length,
              itemBuilder: (context, i) {
                final item = data.items[i];
                return FavoriteTile(
                  item: item,
                  selecting: _selecting,
                  selected: data.selected.contains(item.resource),
                  drag: data.global || !item.selectable
                      ? null
                      : FavoriteDrag(data.folder, _keys(item)),
                  onMenu: (point) => _menu(item, point),
                  onTap: () {
                    _focus.requestFocus();
                    final shift = HardwareKeyboard.instance.isShiftPressed;
                    if (!data.global && (_selecting || _ctrl || shift)) {
                      setState(() => data.select(i, range: shift));
                    } else {
                      _play(item);
                    }
                  },
                );
              },
            ),
            if (!data.end)
              SliverToBoxAdapter(
                child: SizedBox(height: 64, child: Center(child: status())),
              ),
            const SliverToBoxAdapter(child: SizedBox(height: 20)),
          ],
        );
      },
    );
  }
}
