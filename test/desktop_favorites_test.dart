import 'dart:async';

import 'package:PiliPlus/http/loading_state.dart';
import 'package:PiliPlus/models_new/fav/fav_detail/data.dart';
import 'package:PiliPlus/models_new/fav/fav_detail/media.dart';
import 'package:PiliPlus/models_new/fav/fav_folder/list.dart';
import 'package:PiliPlus/pages/fav/video/controller.dart';
import 'package:PiliPlus/pages/fav/video/desktop/collection.dart';
import 'package:PiliPlus/pages/fav/video/desktop/view.dart';
import 'package:PiliPlus/pages/fav/video/desktop/widgets.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

class _FailedOrder extends Error {
  const _FailedOrder() : super('排序失败');
  @override
  Future<void> toast() async {}
}

void main() {
  FavDetailItemModel row(int id) =>
      FavDetailItemModel(id: id, type: 2, title: '视频$id', duration: 12);
  test(
    'range spans pages and removal refills boundary without duplicates',
    () async {
      final data = FavoriteCollection(1);
      final source = List.generate(60, row);
      Future<LoadingState<FavDetailData>> read(
        int id,
        int page,
        String q,
        bool all,
        Object? order,
      ) async => Success(
        FavDetailData(
          medias: source.skip((page - 1) * 20).take(20).toList(),
          hasMore: page * 20 < source.length,
        ),
      );
      await data.load(read);
      data.select(18);
      await data.load(read);
      data.select(22, range: true);
      expect(data.selected.length, 5);
      source.removeRange(18, 23);
      data.remove(data.selected);
      expect(data.page, 2);
      await data.load(read);
      await data.load(read);
      expect(data.items, source);
    },
  );
  test('a stale page cannot restore removed items', () async {
    final data = FavoriteCollection(1);
    final result = Completer<LoadingState<FavDetailData>>();
    final load = data.load((_, _, _, _, _) => result.future);
    data.remove({'1:2'});
    result.complete(Success(FavDetailData(medias: [row(1)])));
    await load;
    expect(data.items, isEmpty);
    expect(data.page, 1);
    expect(data.loading, isFalse);
  });
  test('保存期间禁止重复排序，失败后还原原始顺序', () async {
    final result = Completer<LoadingState<void>>();
    final calls = <String>[];
    final ctrl = FavController(
      saveOrder: ({required sort}) {
        calls.add(sort);
        return result.future;
      },
    );
    addTearDown(ctrl.onClose);
    final folders = List.generate(
      4,
      (i) => FavFolderInfo(id: i + 1, title: '夹$i'),
    );
    ctrl.loadingState.value = Success(folders);
    final saving = ctrl.reorderFolders(1, 3);
    expect(ctrl.savingOrder.value, isTrue);
    expect(ctrl.loadingState.value.data!.map((item) => item.id), [1, 3, 4, 2]);
    await ctrl.reorderFolders(2, 1);
    expect(calls, ['1,3,4,2']);
    result.complete(const _FailedOrder());
    await saving;
    expect(ctrl.savingOrder.value, isFalse);
    expect(ctrl.loadingState.value.data, same(folders));
  });

  testWidgets('拖动收藏夹保存完整顺序，默认夹固定，筛选时禁用拖动', (tester) async {
    final saved = <String>[];
    final ctrl = FavController(
      saveOrder: ({required sort}) async {
        saved.add(sort);
        return const Success(null);
      },
    );
    final folders = List.generate(
      4,
      (i) => FavFolderInfo(id: i + 1, title: '收藏$i'),
    );
    ctrl.loadingState.value = Success(folders);
    final filter = TextEditingController();
    final focus = FocusNode();
    addTearDown(filter.dispose);
    addTearDown(focus.dispose);
    addTearDown(ctrl.onClose);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: FolderSidebar(
            folders: folders,
            current: 2,
            controller: ctrl.scrollController,
            filter: filter,
            focus: focus,
            onSelect: (_) {},
            onDrop: (_, _) {},
            onReorder: ctrl.reorderFolders,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final handles = find.byIcon(Icons.drag_indicator);
    expect(handles, findsNWidgets(3));
    final gesture = await tester.startGesture(
      tester.getCenter(handles.last),
      kind: PointerDeviceKind.mouse,
    );
    await gesture.moveBy(const Offset(0, -25));
    await tester.pump();
    await gesture.moveTo(tester.getCenter(find.text('收藏0')));
    await tester.pump(const Duration(milliseconds: 350));
    await gesture.up();
    await tester.pumpAndSettle();
    expect(saved, ['1,4,2,3']);
    await ctrl.reorderFolders(0, 2);
    expect(saved, hasLength(1));
    filter.text = '收藏';
    await tester.pumpAndSettle();
    expect(handles, findsNothing);
  });

  testWidgets(
    'desktop switch, selection, scroll restoration and inline search',
    (tester) async {
      final sidebar = ScrollController();
      addTearDown(sidebar.dispose);
      final calls = <String>[];
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: DesktopFavorites(
              folders: [
                FavFolderInfo(id: 1, title: '音乐'),
                FavFolderInfo(id: 2, title: '游戏'),
              ],
              sidebar: sidebar,
              refreshFolders: () async {},
              read: (id, page, q, global, order) async {
                calls.add('$id/$q');
                return Success(
                  FavDetailData(
                    medias: List.generate(40, (i) => row(i + id * 100)),
                    hasMore: false,
                  ),
                );
              },
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('视频100'), findsOneWidget);
      expect(find.byTooltip('列表视图'), findsNothing);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.tap(find.text('视频100'));
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pumpAndSettle();
      await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
      await tester.tap(find.text('视频102'));
      await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
      await tester.pumpAndSettle();
      expect(find.text('已选 3 项'), findsOneWidget);
      await tester.tap(find.text('视频100'), buttons: kSecondaryMouseButton);
      await tester.pumpAndSettle();
      expect(find.text('移动到（3 项）'), findsOneWidget);
      await tester.tapAt(const Offset(1, 1));
      await tester.pumpAndSettle();
      final drag = await tester.startGesture(
        tester.getCenter(find.text('视频100')),
        kind: PointerDeviceKind.mouse,
      );
      await drag.moveBy(const Offset(-30, 0));
      await tester.pump();
      await drag.moveTo(tester.getCenter(find.text('游戏')));
      await tester.pump();
      expect(find.text('移动到此'), findsOneWidget);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.pump();
      expect(find.text('复制到此'), findsOneWidget);
      await drag.cancel();
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pumpAndSettle();
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyA);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pumpAndSettle();
      expect(find.text('已选 40 项'), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.delete);
      await tester.pumpAndSettle();
      expect(find.text('确认移除'), findsOneWidget);
      await tester.tap(find.text('返回'));
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.text('已选 40 项'), findsNothing);
      tester
          .widget<CustomScrollView>(
            find.ancestor(
              of: find.byType(FavoriteTile).first,
              matching: find.byType(CustomScrollView),
            ),
          )
          .controller!
          .jumpTo(600);
      await tester.pumpAndSettle();
      await tester.tap(find.text('游戏'));
      await tester.pumpAndSettle();
      expect(find.text('视频200'), findsOneWidget);
      await tester.tap(find.text('音乐'));
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<CustomScrollView>(
              find.ancestor(
                of: find.byType(FavoriteTile).first,
                matching: find.byType(CustomScrollView),
              ),
            )
            .controller!
            .offset,
        600,
      );
      await tester.enterText(find.byType(TextField).last, 'abc');
      await tester.pump(const Duration(milliseconds: 310));
      await tester.pumpAndSettle();
      expect(calls, ['1/', '2/', '1/abc']);
      expect(find.byType(FavoriteTile), findsWidgets);
      await tester.tap(find.byTooltip('切换为全部收藏夹'));
      await tester.pumpAndSettle();
      expect(find.text('全部收藏夹'), findsOneWidget);
      expect(find.byTooltip('批量管理'), findsNothing);
      await tester.binding.setSurfaceSize(const Size(460, 520));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpAndSettle();
      expect(find.byTooltip('切换收藏夹'), findsOneWidget);
    },
  );
}
