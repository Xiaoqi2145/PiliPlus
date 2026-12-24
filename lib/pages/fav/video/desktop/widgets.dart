import 'dart:math' as math;

import 'package:PiliPlus/common/widgets/image/network_img_layer.dart';
import 'package:PiliPlus/models_new/fav/fav_detail/media.dart';
import 'package:PiliPlus/models_new/fav/fav_folder/list.dart';
import 'package:PiliPlus/utils/bili_utils.dart';
import 'package:PiliPlus/utils/date_utils.dart';
import 'package:PiliPlus/utils/duration_utils.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

extension FolderCapacity on FavFolderInfo {
  bool get full => BiliUtils.isFavFolderFull(attr, mediaCount);
}

class FavoriteDrag {
  const FavoriteDrag(this.source, this.keys);
  final int source;
  final Set<String> keys;
}

Future<int?> chooseFolder(
  BuildContext context,
  List<FavFolderInfo> folders,
  int? exclude,
  String title,
) {
  var filter = '';
  return showDialog<int>(
    context: context,
    builder: (context) => StatefulBuilder(
      builder: (context, update) {
        final matches = folders
            .where(
              (e) => e.id != exclude && e.title.toLowerCase().contains(filter),
            )
            .toList();
        return AlertDialog(
          title: Text(title),
          content: SizedBox(
            width: 360,
            height: 380,
            child: Column(
              children: [
                TextField(
                  autofocus: true,
                  decoration: const InputDecoration(
                    prefixIcon: Icon(Icons.search),
                    hintText: '筛选收藏夹',
                  ),
                  onChanged: (s) =>
                      update(() => filter = s.trim().toLowerCase()),
                ),
                Expanded(
                  child: matches.isEmpty
                      ? const Center(child: Text('暂无可选收藏夹'))
                      : ListView.builder(
                          itemCount: matches.length,
                          itemBuilder: (_, i) => ListTile(
                            enabled: exclude == null || !matches[i].full,
                            leading: const Icon(Icons.folder_outlined),
                            title: Text(matches[i].title),
                            trailing: Text(
                              exclude != null && matches[i].full
                                  ? '已满'
                                  : matches[i].mediaCount.toString(),
                            ),
                            onTap: () => Navigator.pop(context, matches[i].id),
                          ),
                        ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('取消'),
            ),
          ],
        );
      },
    ),
  );
}

class FolderSidebar extends StatelessWidget {
  const FolderSidebar({
    super.key,
    required this.folders,
    required this.current,
    required this.controller,
    required this.filter,
    required this.focus,
    required this.onSelect,
    required this.onDrop,
    this.onReorder,
  });
  final List<FavFolderInfo> folders;
  final int current;
  final ReorderCallback? onReorder;
  final ScrollController controller;
  final TextEditingController filter;
  final FocusNode focus;
  final ValueChanged<int> onSelect;
  final void Function(int, FavoriteDrag) onDrop;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(10, 10, 6, 0),
      child: Column(
        children: [
          TextField(
            controller: filter,
            focusNode: focus,
            decoration: InputDecoration(
              isDense: true,
              filled: true,
              hintText: '筛选收藏夹',
              prefixIcon: const Icon(Icons.folder_outlined),
              suffixIcon: IconButton(
                onPressed: filter.clear,
                icon: const Icon(Icons.clear, size: 17),
              ),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(22),
                borderSide: BorderSide.none,
              ),
            ),
          ),
          const SizedBox(height: 10),
          Expanded(
            child: ValueListenableBuilder(
              valueListenable: filter,
              builder: (context, value, _) {
                final query = value.text.toLowerCase().trim();
                final rows = folders
                    .where((e) => e.title.toLowerCase().contains(query))
                    .toList();
                if (rows.isEmpty) return const Center(child: Text('没有匹配的收藏夹'));
                final reorder = query.isEmpty && rows.length > 2
                    ? onReorder
                    : null;
                return Scrollbar(
                  controller: controller,
                  thickness: 5,
                  child: ReorderableListView.builder(
                    scrollController: controller,
                    buildDefaultDragHandles: false,
                    onReorderItem: (from, to) => reorder?.call(from, to),
                    // Keep both the count and the selected row clear of the thumb.
                    padding: const EdgeInsets.only(right: 12),
                    itemCount: rows.length,
                    itemBuilder: (context, i) {
                      final folder = rows[i];
                      final active = current == folder.id;
                      return DragTarget<FavoriteDrag>(
                        key: ValueKey(folder.id),
                        onWillAcceptWithDetails: (details) =>
                            !folder.full && details.data.source != folder.id,
                        onAcceptWithDetails: (details) =>
                            onDrop(folder.id, details.data),
                        builder: (context, candidates, _) {
                          final hover = candidates.isNotEmpty;
                          return Material(
                            color: hover
                                ? colors.primaryContainer
                                : active
                                ? colors.secondaryContainer
                                : colors.surface,
                            borderRadius: BorderRadius.circular(12),
                            child: InkWell(
                              borderRadius: BorderRadius.circular(12),
                              onTap: () => onSelect(folder.id),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 13,
                                ),
                                child: Row(
                                  children: [
                                    if (i > 0 && reorder != null)
                                      ReorderableDragStartListener(
                                        index: i,
                                        child: MouseRegion(
                                          cursor: SystemMouseCursors.grab,
                                          child: Tooltip(
                                            message: '拖动排序',
                                            child: Icon(
                                              Icons.drag_indicator,
                                              size: 20,
                                              color: active
                                                  ? colors.primary
                                                  : colors.onSurfaceVariant,
                                            ),
                                          ),
                                        ),
                                      )
                                    else
                                      Icon(
                                        active
                                            ? Icons.folder
                                            : Icons.folder_outlined,
                                        size: 20,
                                        color: active || hover
                                            ? colors.primary
                                            : colors.onSurfaceVariant,
                                      ),
                                    const SizedBox(width: 9),
                                    Expanded(
                                      child: Text(
                                        folder.title,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                    const SizedBox(width: 4),
                                    if (hover)
                                      const _DropLabel()
                                    else
                                      Text(
                                        folder.full
                                            ? '已满 · ${folder.mediaCount}'
                                            : '${folder.mediaCount}',
                                        style: Theme.of(context)
                                            .textTheme
                                            .labelMedium,
                                      ),
                                  ],
                                ),
                              ),
                            ),
                          );
                        },
                      );
                    },
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _DropLabel extends StatefulWidget {
  const _DropLabel();
  @override
  State<_DropLabel> createState() => _DropLabelState();
}

class _DropLabelState extends State<_DropLabel> {
  bool _key(KeyEvent event) {
    setState(() {});
    return false;
  }

  @override
  void initState() {
    super.initState();
    HardwareKeyboard.instance.addHandler(_key);
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_key);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Text(
    HardwareKeyboard.instance.isControlPressed ||
            HardwareKeyboard.instance.isMetaPressed
        ? '复制到此'
        : '移动到此',
  );
}

SliverGridDelegateWithFixedCrossAxisCount favoriteGrid(double width) {
  final columns = math.max(1, (width / 220).floor());
  final tileWidth = (width - (columns - 1) * 12) / columns;
  return SliverGridDelegateWithFixedCrossAxisCount(
    crossAxisCount: columns,
    mainAxisSpacing: 8,
    crossAxisSpacing: 12,
    mainAxisExtent: (tileWidth - 16) * 9 / 16 + 94,
  );
}

class FavoriteTile extends StatelessWidget {
  const FavoriteTile({
    super.key,
    required this.item,
    required this.selected,
    required this.selecting,
    required this.onTap,
    required this.onMenu,
    required this.drag,
  });
  final FavDetailItemModel item;
  final bool selected, selecting;
  final VoidCallback onTap;
  final ValueChanged<Offset> onMenu;
  final FavoriteDrag? drag;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final cover = AspectRatio(
      aspectRatio: 16 / 9,
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (item.cover?.isNotEmpty == true)
            LayoutBuilder(
              builder: (_, box) => NetworkImgLayer(
                src: item.cover,
                width: box.maxWidth,
                height: box.maxHeight,
              ),
            )
          else
            ColoredBox(
              color: colors.surfaceContainerHighest,
              child: const Icon(Icons.video_library_outlined),
            ),
          Positioned(
            right: 5,
            bottom: 5,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: Colors.black54,
                borderRadius: BorderRadius.circular(4),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                child: Text(
                  item.attr == 1 || item.attr == 9
                      ? '已失效'
                      : DurationUtils.formatDuration(item.duration),
                  style: const TextStyle(color: Colors.white, fontSize: 12),
                ),
              ),
            ),
          ),
          if (selecting && drag != null)
            Positioned(
              left: 5,
              top: 5,
              child: Material(
                color: colors.surface,
                borderRadius: BorderRadius.circular(5),
                child: Icon(
                  selected ? Icons.check_box : Icons.check_box_outline_blank,
                  color: colors.primary,
                ),
              ),
            ),
        ],
      ),
    );
    final details = Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(
            item.title ?? '',
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontWeight: FontWeight.w500,
              fontSize: 14,
              height: 1.3,
            ),
          ),
          const SizedBox(height: 5),
          Text(
            [
              if (item.upper?.name != null) item.upper!.name!,
              if (item.favTime != null)
                DateFormatUtils.dateFormat(item.favTime),
            ].join('  ·  '),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.bodySmall?.copyWith(
              color: colors.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
    final child = Material(
      color: selected ? colors.secondaryContainer : colors.surface,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        onSecondaryTapUp: (d) => onMenu(d.globalPosition),
        child: Padding(
          padding: const EdgeInsets.all(8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [cover, details],
          ),
        ),
      ),
    );
    if (drag == null) return child;
    return Draggable<FavoriteDrag>(
      data: drag,
      maxSimultaneousDrags: 1,
      dragAnchorStrategy: pointerDragAnchorStrategy,
      feedback: Material(
        elevation: 6,
        color: colors.primaryContainer,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Text('${drag!.keys.length} 项 · 拖动移动，按住 Ctrl 复制'),
        ),
      ),
      childWhenDragging: Opacity(opacity: .45, child: child),
      child: child,
    );
  }
}
