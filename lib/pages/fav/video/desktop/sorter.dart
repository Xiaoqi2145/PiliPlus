import 'dart:async';
import 'dart:math' as math;

import 'package:PiliPlus/models_new/fav/fav_folder/list.dart';
import 'package:PiliPlus/pages/fav/video/desktop/collection.dart';
import 'package:PiliPlus/pages/fav/video/desktop/manual_order.dart';
import 'package:PiliPlus/pages/fav/video/desktop/widgets.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

class FavoriteSorter extends StatefulWidget {
  const FavoriteSorter({
    super.key,
    required this.folder,
    required this.read,
    required this.write,
    required this.onClose,
    required this.initialOffset,
  });

  final FavFolderInfo folder;
  final ReadFavorites read;
  final WriteOrder write;
  final void Function(FavoriteCollection? verified, bool attempted) onClose;
  final double initialOffset;

  @override
  State<FavoriteSorter> createState() => _FavoriteSorterState();
}

class _FavoriteSorterState extends State<FavoriteSorter> {
  late final _scroll = ScrollController(
    initialScrollOffset: widget.initialOffset,
    keepScrollOffset: false,
  );
  ManualOrder? _draft;
  bool _saving = false;
  String? _error;
  String _status = '正在读取手动顺序';
  double _stride = 0;
  int _columns = 1;
  Timer? _edgeTimer;
  int? _target;
  Offset? _point;
  Size _size = Size.zero;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  @override
  void dispose() {
    _edgeTimer?.cancel();
    _scroll.dispose();
    super.dispose();
  }

  Future<FavoriteCollection> _read() => ManualOrder.readAll(
    widget.folder.id,
    widget.read,
    active: () => mounted,
    progress: (count) =>
        setState(() => _status = '${_saving ? "正在校验" : "已读取"} $count 项'),
  );

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      if (widget.folder.mediaCount > ManualOrder.limit) {
        throw const OrderFailure('超过 1000 项的收藏夹暂不支持排序');
      }
      final data = await _read();
      if (!mounted) return;
      if (data.items.length < 2) throw const OrderFailure('至少需要两项收藏才能排序');
      setState(() => _draft = ManualOrder(data));
    } on OrderFailure catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  Future<void> _save() async {
    final draft = _draft;
    if (draft == null || _saving || !draft.changed) return;
    setState(() {
      _saving = true;
      _error = null;
      _status = '正在保存排序';
    });
    try {
      final verified = await draft.save(write: widget.write, readBack: _read);
      if (!mounted) return;
      verified.offset = _scroll.offset;
      widget.onClose(verified, true);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = e is OrderFailure ? e.message : '保存或校验失败，草稿已保留';
      });
    }
  }

  Future<void> _cancel() async {
    if (_saving) return;
    if (_draft?.changed == true) {
      final discard = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('放弃排序草稿？'),
          content: Text(
            _draft!.attempted ? '已提交的更改可能已生效，退出后会重新读取收藏夹。' : '本次调整尚未保存。',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('继续编辑'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('放弃草稿'),
            ),
          ],
        ),
      );
      if (!mounted || discard != true) return;
    }
    widget.onClose(null, _draft?.attempted ?? false);
  }

  void _reveal(int index) {
    final top = index ~/ _columns * _stride;
    final bottom = top + _stride - _scroll.position.viewportDimension;
    if (top >= _scroll.offset && bottom <= _scroll.offset) return;
    unawaited(
      _scroll.animateTo(
        top.clamp(0, _scroll.position.maxScrollExtent),
        duration: const Duration(milliseconds: 180),
        curve: Curves.easeOut,
      ),
    );
  }

  void _undo() {
    if (_saving || _draft?.canUndo != true) return;
    setState(() => _reveal(_draft!.undo()));
  }

  void _move(int from, int to) {
    if (_saving || from == to) return;
    setState(() => _draft!.move(from, to));
    _reveal(to);
  }

  Future<void> _menu(int index, Offset point) async {
    final count = _draft!.items.length;
    final box = Overlay.of(context).context.findRenderObject()! as RenderBox;
    final to = await showMenu<int>(
      context: context,
      position: RelativeRect.fromSize(
        box.globalToLocal(point) & Size.zero,
        box.size,
      ),
      items: [
        PopupMenuItem(value: 0, enabled: index != 0, child: const Text('置顶')),
        PopupMenuItem(
          value: count - 1,
          enabled: index != count - 1,
          child: const Text('置底'),
        ),
        const PopupMenuItem(value: -1, child: Text('移动到指定位置')),
      ],
    );
    if (!mounted || to == null) return;
    if (to != -1) {
      _move(index, to);
      return;
    }
    int? position;
    final number = await showDialog<int>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, update) => AlertDialog(
          title: const Text('移动到指定位置'),
          content: TextField(
            autofocus: true,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            decoration: InputDecoration(hintText: '输入序号 1–$count'),
            onChanged: (value) => update(() {
              final n = int.tryParse(value) ?? 0;
              position = n >= 1 && n <= count ? n - 1 : null;
            }),
            onSubmitted: (_) {
              if (position != null) Navigator.pop(ctx, position);
            },
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('取消'),
            ),
            FilledButton(
              onPressed: position == null
                  ? null
                  : () => Navigator.pop(ctx, position),
              child: const Text('移动'),
            ),
          ],
        ),
      ),
    );
    if (mounted && number != null) _move(index, number);
  }

  // Keep the drop target on the viewport: the source tile can be recycled
  // when a drag scrolls across multiple screens.
  int _index(Offset point) {
    final col = (point.dx / ((_size.width + 12) / _columns)).floor().clamp(
      0,
      _columns - 1,
    );
    final row = ((_scroll.offset + point.dy) / _stride).floor();
    return (row * _columns + col).clamp(0, _draft!.items.length - 1);
  }

  void _track(Offset point) {
    _point = point;
    final index = _index(point);
    if (_target != index) setState(() => _target = index);
    final edge = math.min(54.0, _size.height / 4);
    final speed = point.dy < edge
        ? point.dy - edge
        : math.max(0.0, point.dy - _size.height + edge);
    if (speed == 0) {
      _edgeTimer?.cancel();
      _edgeTimer = null;
    } else {
      _edgeTimer ??= Timer.periodic(const Duration(milliseconds: 16), (timer) {
        final p = _point!;
        final dy = p.dy < edge ? p.dy - edge : p.dy - _size.height + edge;
        final next = (_scroll.offset + dy * .32).clamp(
          0.0,
          _scroll.position.maxScrollExtent,
        );
        if (next != _scroll.offset) {
          _scroll.jumpTo(next);
          final i = _index(p);
          if (i != _target) setState(() => _target = i);
        }
      });
    }
  }

  void _stop() {
    _edgeTimer?.cancel();
    _edgeTimer = null;
    _point = null;
    if (mounted) setState(() => _target = null);
  }

  Widget _grid(ManualOrder draft) => LayoutBuilder(
    builder: (context, box) {
      final layout = favoriteGrid(box.maxWidth);
      _columns = layout.crossAxisCount;
      _stride = layout.mainAxisExtent! + layout.mainAxisSpacing;
      _size = box.biggest;
      Offset local(Offset point) =>
          (context.findRenderObject()! as RenderBox).globalToLocal(point);
      return DragTarget<int>(
        onMove: (details) => _track(local(details.offset)),
        onLeave: (_) => _stop(),
        onAcceptWithDetails: (details) {
          _stop();
          _move(details.data, _index(local(details.offset)));
        },
        builder: (context, _, _) => GridView.builder(
          controller: _scroll,
          gridDelegate: layout,
          itemCount: draft.items.length,
          itemBuilder: (context, i) {
            final item = draft.items[i];
            final colors = Theme.of(context).colorScheme;
            final tile = Stack(
              fit: StackFit.expand,
              children: [
                FavoriteTile(
                  item: item,
                  selecting: false,
                  selected: _target == i,
                  drag: null,
                  onTap: () {},
                  onMenu: (point) => _menu(i, point),
                ),
                Positioned(
                  left: 12,
                  top: 12,
                  child: Material(
                    color: colors.primaryContainer,
                    borderRadius: BorderRadius.circular(8),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 3,
                      ),
                      child: Text(
                        '${i + 1}',
                        style: TextStyle(color: colors.onPrimaryContainer),
                      ),
                    ),
                  ),
                ),
                Positioned(
                  right: 12,
                  top: 12,
                  child: Material(
                    color: colors.surface,
                    shape: const CircleBorder(),
                    child: IconButton(
                      tooltip: '调整位置',
                      icon: const Icon(Icons.more_horiz),
                      onPressed: () {
                        final box = context.findRenderObject()! as RenderBox;
                        unawaited(
                          _menu(
                            i,
                            box.localToGlobal(Offset(box.size.width - 28, 48)),
                          ),
                        );
                      },
                    ),
                  ),
                ),
              ],
            );
            return Draggable<int>(
              key: ValueKey(item.resource),
              data: i,
              dragAnchorStrategy: pointerDragAnchorStrategy,
              feedback: Material(
                elevation: 6,
                color: colors.primaryContainer,
                borderRadius: BorderRadius.circular(12),
                child: SizedBox(
                  width: 210,
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Text(
                      '${i + 1}  ${item.title ?? ""}',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
              ),
              childWhenDragging: Opacity(opacity: .3, child: tile),
              child: MouseRegion(cursor: SystemMouseCursors.grab, child: tile),
            );
          },
        ),
      );
    },
  );

  @override
  Widget build(BuildContext context) {
    final draft = _draft;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (pop, _) {
        if (!pop) unawaited(_cancel());
      },
      child: CallbackShortcuts(
        bindings: {
          for (final meta in [false, true]) ...{
            SingleActivator(
              LogicalKeyboardKey.keyZ,
              control: !meta,
              meta: meta,
            ): _undo,
            SingleActivator(
              LogicalKeyboardKey.keyS,
              control: !meta,
              meta: meta,
            ): _save,
          },
          const SingleActivator(LogicalKeyboardKey.escape): _cancel,
        },
        child: Focus(
          autofocus: true,
          child: Column(
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      '${widget.folder.title} · 手动排序',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  ),
                  IconButton(
                    tooltip: '撤销',
                    onPressed: !_saving && draft?.canUndo == true
                        ? _undo
                        : null,
                    icon: const Icon(Icons.undo),
                  ),
                  TextButton(
                    onPressed: _saving ? null : _cancel,
                    child: const Text('取消'),
                  ),
                  FilledButton(
                    onPressed: !_saving && draft?.changed == true
                        ? _save
                        : null,
                    child: Text(
                      _error != null && draft != null ? '重试保存' : '保存排序',
                    ),
                  ),
                ],
              ),
              if (_saving || draft == null && _error == null)
                const LinearProgressIndicator(),
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Text(
                  _error ??
                      (_saving || draft == null
                          ? _status
                          : '拖动卡片调整顺序，右键可置顶、置底或指定位置'),
                  style: TextStyle(
                    color: _error != null
                        ? Theme.of(context).colorScheme.error
                        : null,
                  ),
                ),
              ),
              if (draft != null)
                Expanded(
                  child: AbsorbPointer(absorbing: _saving, child: _grid(draft)),
                )
              else if (_error != null)
                TextButton(onPressed: _load, child: const Text('重新读取')),
            ],
          ),
        ),
      ),
    );
  }
}
