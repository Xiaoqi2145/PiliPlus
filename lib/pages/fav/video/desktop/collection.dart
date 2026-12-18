import 'package:PiliPlus/http/loading_state.dart';
import 'package:PiliPlus/models/common/fav_order_type.dart';
import 'package:PiliPlus/models_new/fav/fav_detail/data.dart';
import 'package:PiliPlus/models_new/fav/fav_detail/media.dart';

extension FavoriteKey on FavDetailItemModel {
  String get resource => '$id:$type';
  bool get selectable => id != null && type != null;
}

typedef ReadFavorites = Future<LoadingState<FavDetailData>> Function(
  int folder,
  int page,
  String keyword,
  bool global,
  FavOrderType order,
);

// Each folder owns its own paging cursor. Replacing a query replaces this
// object, so a late response cannot append to a different search.
class FavoriteCollection {
  static const pageSize = 20;
  FavoriteCollection(
    this.folder, {
    this.keyword = '',
    this.global = false,
    this.order = FavOrderType.mtime,
  });

  final int folder;
  final String keyword;
  final bool global;
  final FavOrderType order;
  final items = <FavDetailItemModel>[];
  final _known = <String>{};
  final selected = <String>{};
  int? anchor;
  int page = 1;
  int _revision = 0;
  bool loading = false;
  bool end = false;
  String? error;
  double offset = 0;

  Future<void> load(ReadFavorites read) async {
    if (loading || end) return;
    loading = true;
    final revision = _revision;
    error = null;
    try {
      final result = await read(folder, page, keyword, global, order);
      if (revision != _revision) return;
      if (result case Success(:final response)) {
        final rows = response.medias ?? const <FavDetailItemModel>[];
        items.addAll(rows.where((e) => _known.add(e.resource)));
        end = rows.isEmpty || response.hasMore == false;
        page++;
      } else {
        error = result.toString();
      }
    } catch (_) {
      if (revision == _revision) error = '加载失败';
    } finally {
      loading = false;
    }
  }

  void select(int index, {bool range = false}) {
    if (global || !items[index].selectable) return;
    final start = anchor;
    if (range && start != null) {
      final from = start < index ? start : index;
      final to = start < index ? index : start;
      selected.addAll(
        items
            .getRange(from, to + 1)
            .where((e) => e.selectable)
            .map((e) => e.resource),
      );
    } else {
      anchor = index;
      final key = items[index].resource;
      if (!selected.add(key)) selected.remove(key);
    }
  }

  void clearSelection() {
    selected.clear();
    anchor = null;
  }

  void remove(Set<String> keys) {
    _revision++;
    items.removeWhere((e) => keys.contains(e.resource));
    _known.removeAll(keys);
    anchor = null;
    // Deletions shift subsequent server pages. Re-read the boundary page
    // and discard duplicates instead of skipping the displaced items.
    if (!end) page = items.length ~/ pageSize + 1;
  }
}
