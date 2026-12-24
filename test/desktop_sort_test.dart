import 'package:PiliPlus/http/loading_state.dart';
import 'package:PiliPlus/models_new/fav/fav_detail/data.dart';
import 'package:PiliPlus/models_new/fav/fav_detail/media.dart';
import 'package:PiliPlus/models_new/fav/fav_folder/list.dart';
import 'package:PiliPlus/pages/fav/video/desktop/collection.dart';
import 'package:PiliPlus/pages/fav/video/desktop/manual_order.dart';
import 'package:PiliPlus/pages/fav/video/desktop/sorter.dart';
import 'package:PiliPlus/pages/fav/video/desktop/view.dart';
import 'package:PiliPlus/pages/fav/video/desktop/widgets.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  late List<FavDetailItemModel> rows;
  setUp(
    () => rows = List.generate(
      41,
      (i) => FavDetailItemModel(
        id: i + 1,
        type: 2,
        title: '卡片${i + 1}',
        duration: 12,
      ),
    ),
  );
  Future<LoadingState<FavDetailData>> read(
    int id,
    int page,
    String keyword,
    bool global,
    Object? order,
  ) async {
    expect(order, isNull);
    return Success(
      FavDetailData(
        medias: rows.skip((page - 1) * 20).take(20).toList(),
        hasMore: page * 20 < rows.length,
      ),
    );
  }

  Future<FavoriteCollection> fetch() =>
      ManualOrder.readAll(1, read, active: () => true, progress: (_) {});
  test('move and undo keep predecessor operations in sync', () async {
    final draft = ManualOrder(await fetch())
      ..move(0, 40)
      ..move(2, 1)
      ..undo()
      ..move(39, 0);
    expect(draft.items.first.id, 41);
    expect(draft.items.last.id, 1);
    final verified = await draft.save(
      write: (ops) async {
        expect(ops, '41:2:1:2,0:0:41:2');
        rows = [...draft.items];
        return const Success(null);
      },
      readBack: fetch,
    );
    expect(verified.items, draft.items);
    expect(verified.end, isTrue);
  });
  test(
    'last page mismatch keeps draft and delayed success is not posted twice',
    () async {
      final draft = ManualOrder(await fetch())..move(39, 40);
      var writes = 0;
      Future<LoadingState<void>> write(String ops) async {
        writes++;
        return const Success(null);
      }

      await expectLater(
        draft.save(write: write, readBack: fetch),
        throwsA(isA<OrderFailure>()),
      );
      expect(draft.changed, isTrue);
      rows = [...draft.items];
      await draft.save(write: write, readBack: fetch);
      expect(writes, 1);
    },
  );
  testWidgets('sidebar reserves thumb space and cancelling restores grid', (
    tester,
  ) async {
    final sidebar = ScrollController();
    addTearDown(sidebar.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: DesktopFavorites(
            folders: List.generate(
              25,
              (i) => FavFolderInfo(id: i + 1, title: '音乐$i', mediaCount: 41),
            ),
            sidebar: sidebar,
            refreshFolders: () async {},
            read: read,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final list = find.descendant(
      of: find.byType(FolderSidebar),
      matching: find.byType(ReorderableListView),
    );
    final selected = find
        .ancestor(of: find.text('音乐0'), matching: find.byType(InkWell))
        .first;
    expect(
      tester.getRect(list).right - tester.getRect(selected).right,
      greaterThanOrEqualTo(12),
    );
    await tester.tap(find.byTooltip('拖拽排序'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('卡片1'), buttons: kSecondaryMouseButton);
    await tester.pumpAndSettle();
    await tester.tap(find.text('置底'));
    await tester.pumpAndSettle();
    expect(
      tester.widgetList<FavoriteTile>(find.byType(FavoriteTile)).last.item.id,
      1,
    );
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('放弃草稿'));
    await tester.pumpAndSettle();
    expect(
      tester.widgetList<FavoriteTile>(find.byType(FavoriteTile)).first.item.id,
      1,
    );
    expect(find.byType(FavoriteSorter), findsNothing);
  });
  testWidgets(
    'grid drag, keyboard undo, positioning, edge scrolling and verified save',
    (tester) async {
      FavoriteCollection? saved;
      final operations = <String>[];
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: StatefulBuilder(
              builder: (context, update) => saved != null
                  ? const SizedBox.shrink()
                  : FavoriteSorter(
                      folder: FavFolderInfo(id: 1, title: '音乐', mediaCount: 41),
                      read: read,
                      initialOffset: 0,
                      write: (ops) async {
                        operations.add(ops);
                        rows.insert(0, rows.removeAt(1));
                        return const Success(null);
                      },
                      onClose: (value, _) => update(() => saved = value),
                    ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      List<int?> ids() => tester
          .widgetList<FavoriteTile>(find.byType(FavoriteTile))
          .map((e) => e.item.id)
          .toList();
      expect(ids().first, 1);
      final a = tester.getCenter(find.text('卡片1'));
      final b = tester.getCenter(find.text('卡片2'));
      await tester.dragFrom(a, b - a, kind: PointerDeviceKind.mouse);
      await tester.pumpAndSettle();
      expect(ids().first, 2);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyZ);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pumpAndSettle();
      expect(ids().first, 1);
      final drag = await tester.startGesture(a, kind: PointerDeviceKind.mouse);
      await drag.moveBy(const Offset(0, 30));
      await drag.moveTo(const Offset(100, 593));
      await tester.pump(const Duration(milliseconds: 320));
      final scroll = tester.widget<GridView>(find.byType(GridView)).controller!;
      expect(scroll.offset, greaterThan(0));
      await drag.cancel();
      await tester.pumpAndSettle();
      scroll.jumpTo(0);
      await tester.pumpAndSettle();
      await tester.tap(find.text('卡片2'), buttons: kSecondaryMouseButton);
      await tester.pumpAndSettle();
      await tester.tap(find.text('移动到指定位置'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), '1');
      await tester.pump();
      await tester.tap(find.text('移动'));
      await tester.pumpAndSettle();
      expect(ids().first, 2);
      await tester.tap(find.text('保存排序'));
      await tester.pumpAndSettle();
      expect(operations, ['0:0:2:2']);
      expect(saved?.items.first.id, 2);
    },
  );
}
