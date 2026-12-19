import 'package:PiliPlus/http/loading_state.dart';
import 'package:PiliPlus/models_new/fav/fav_detail/media.dart';
import 'package:PiliPlus/pages/fav/video/desktop/collection.dart';
import 'package:flutter/foundation.dart';

typedef WriteOrder = Future<LoadingState<void>> Function(String operations);

class OrderFailure implements Exception {
  const OrderFailure(this.message);
  final String message;
}

class ManualOrder {
  ManualOrder(FavoriteCollection source)
    : folder = source.folder,
      _original = source.items.map((e) => e.resource).toList(),
      items = [...source.items];

  static const limit = 1000;
  final int folder;
  final List<String> _original;
  final List<FavDetailItemModel> items;
  final _history = <({int from, int to, String operation})>[];
  bool attempted = false;
  bool get canUndo => _history.isNotEmpty;
  bool get changed => canUndo && !listEquals(_original, _keys);
  List<String> get _keys => items.map((e) => e.resource).toList();

  void move(int from, int to) {
    if (from == to) return;
    final item = items.removeAt(from);
    items.insert(to, item);
    // The API takes predecessor id/type followed by the moved id/type.
    final previous = to == 0 ? '0:0' : items[to - 1].resource;
    _history.add((from: from, to: to, operation: '$previous:${item.resource}'));
  }

  int undo() {
    final step = _history.removeLast();
    items.insert(step.from, items.removeAt(step.to));
    return step.from;
  }

  static Future<FavoriteCollection> readAll(
    int id,
    ReadFavorites read, {
    required bool Function() active,
    required ValueChanged<int> progress,
  }) async {
    final data = FavoriteCollection(id);
    while (!data.end) {
      if (!active()) throw const OrderFailure('已取消');
      final before = data.items.length;
      await data.load(read);
      if (data.error != null) throw OrderFailure(data.error!);
      if (data.items.length > limit ||
          (!data.end && data.items.length >= limit)) {
        throw const OrderFailure('超过 1000 项的收藏夹暂不支持排序');
      }
      if (!data.end && data.items.length == before) {
        throw const OrderFailure('分页内容重复，请刷新后重试');
      }
      if (active()) progress(data.items.length);
    }
    if (data.items.any((e) => !e.selectable)) {
      throw const OrderFailure('部分收藏缺少资源编号，暂时无法排序');
    }
    return data;
  }

  Future<FavoriteCollection> save({
    required WriteOrder write,
    required Future<FavoriteCollection> Function() readBack,
  }) async {
    final expected = _keys;
    List<String> keys(FavoriteCollection data) =>
        data.items.map((e) => e.resource).toList();
    // A previous write may have succeeded even if its response was lost.
    if (attempted) {
      final current = await readBack();
      if (listEquals(keys(current), expected)) return current;
      if (!listEquals(keys(current), _original)) {
        throw const OrderFailure('服务端顺序发生变化，请退出排序并重新加载');
      }
    }
    attempted = true;
    final result = await write(_history.map((e) => e.operation).join(','));
    if (!result.isSuccess) throw OrderFailure(result.toString());
    final verified = await readBack();
    if (!listEquals(keys(verified), expected)) {
      throw const OrderFailure('服务端顺序与草稿不一致，稍后重试将先重新校验');
    }
    return verified;
  }
}
