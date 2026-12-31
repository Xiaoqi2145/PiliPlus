import 'dart:async';

import 'package:PiliPlus/http/loading_state.dart';
import 'package:PiliPlus/models/common/rcmd_source.dart';
import 'package:PiliPlus/pages/rcmd/controller.dart';
import 'package:PiliPlus/pages/rcmd/viewport.dart';
import 'package:PiliPlus/utils/grid.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

class _Feed extends RcmdController {
  _Feed() {
    rcmdSource = RcmdSource.web;
    enableSaveLastData = true;
    savedRcmdTip = true;
  }

  final requests = <(int, Completer<LoadingState>)>[];

  @override
  Future<LoadingState> customGetData() {
    final request = Completer<LoadingState>();
    requests.add((page, request));
    return request.future;
  }

  void respond(List<int> items) => requests.last.$2.complete(Success(items));
}

void main() {
  test('refresh during append preserves page and last-read marker', () async {
    final feed = _Feed();
    addTearDown(feed.onClose);
    final initial = feed.onRefresh();
    feed.respond([1, 2]);
    await initial;
    final more = feed.onLoadMore();
    final duplicate = feed.onLoadMore();
    final refresh = feed.onRefresh();
    final secondPull = feed.onRefresh();
    expect(feed.page, 1);
    expect(feed.requests.length, 2);
    feed.respond([3, 4]);
    await Future.wait([more, duplicate]);
    expect(feed.requests.map((e) => e.$1), [0, 1, 0]);
    feed.respond([5]);
    await Future.wait([refresh, secondPull]);
    expect(feed.page, 1);
    expect(feed.lastRefreshAt, 1);
    expect(feed.loadingState.value.data, [5, 1, 2, 3, 4]);
  });

  test('changing source while loading cannot append stale cards', () async {
    final feed = _Feed();
    addTearDown(feed.onClose);
    final initial = feed.onRefresh();
    feed.rcmdSource = RcmdSource.desktop;
    final reload = feed.onReload();
    feed.respond([1, 2]);
    await initial;
    await Future<void>.delayed(Duration.zero);
    expect(feed.requests.map((e) => e.$1), [0, 0]);
    feed.respond([3]);
    await reload;
    expect(feed.loadingState.value.data, [3]);
  });

  late ScrollController scroll;
  late List<int> items;
  late int calls;
  late SliverGridDelegateWithExtentAndRatio grid;
  setUp(() {
    scroll = ScrollController();
    items = List.generate(40, (index) => index);
    calls = 0;
    grid = SliverGridDelegateWithExtentAndRatio(
      maxCrossAxisExtent: 240,
      mainAxisExtent: 90,
      mainAxisSpacing: 8,
      crossAxisSpacing: 8,
      childAspectRatio: 1.6,
    );
  });
  tearDown(() => scroll.dispose());

  Widget build({
    bool landscape = true,
    bool visible = true,
    bool marker = false,
  }) => Directionality(
    textDirection: TextDirection.ltr,
    child: TickerMode(
      enabled: visible,
      child: RcmdViewport(
        controller: scroll,
        grid: grid,
        items: items,
        onLoadMore: landscape
            ? () async {
                calls++;
              }
            : null,
        sliver: SliverGrid.builder(
          gridDelegate: grid,
          itemCount: items.length + (marker ? 1 : 0),
          itemBuilder: (_, index) => SizedBox(key: ValueKey(index)),
        ),
      ),
    ),
  );

  testWidgets('landscape builds two rows ahead and pages before the last row', (
    tester,
  ) async {
    await tester.pumpWidget(build());
    final stride = grid.layoutForWidth(800).mainAxisStride;
    expect(grid.layoutForWidth(800).crossAxisCount, 4);
    expect(
      tester
          .widget<CustomScrollView>(find.byType(CustomScrollView))
          .scrollCacheExtent,
      ScrollCacheExtent.pixels(stride * 2),
    );
    expect(calls, 0);
    scroll.jumpTo(scroll.position.maxScrollExtent - 100 - stride * 3.8);
    await tester.pump();
    expect(calls, 1);
    expect(scroll.position.extentAfter, greaterThan(stride * 2));
    expect(find.byKey(const ValueKey(39), skipOffstage: false), findsNothing);
    scroll.jumpTo(scroll.position.maxScrollExtent);
    await tester.pumpWidget(build());
    expect(calls, 1);
    items.addAll(List.filled(20, 0));
    await tester.pumpWidget(build());
    expect(calls, 1);
    scroll.jumpTo(scroll.position.maxScrollExtent);
    await tester.pump();
    expect(calls, 2);
  });

  testWidgets('short filtered pages fill at most twice without scrolling', (
    tester,
  ) async {
    items = [1];
    await tester.pumpWidget(build(marker: true));
    expect(calls, 1);
    items.add(2);
    await tester.pumpWidget(build(marker: true));
    expect(calls, 2);
    items.add(3);
    await tester.pumpWidget(build(marker: true));
    expect(calls, 2);
    items = [4];
    await tester.pumpWidget(build());
    expect(calls, 3);
  });

  testWidgets('portrait, hidden tab and empty feed skip automatic pagination', (
    tester,
  ) async {
    items = [1, 2];
    await tester.pumpWidget(build(landscape: false));
    expect(
      tester
          .widget<CustomScrollView>(find.byType(CustomScrollView))
          .scrollCacheExtent,
      isNull,
    );
    await tester.pumpWidget(build(visible: false));
    expect(calls, 0);
    await tester.pumpWidget(build());
    expect(calls, 1);
    items = [];
    await tester.pumpWidget(build());
    expect(calls, 1);
  });

  testWidgets('dense grids reduce cache to one row after resize', (
    tester,
  ) async {
    await tester.pumpWidget(build());
    await tester.binding.setSurfaceSize(const Size(2400, 600));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pump();
    final layout = grid.layoutForWidth(2400);
    expect(layout.crossAxisCount, 10);
    expect(
      tester
          .widget<CustomScrollView>(find.byType(CustomScrollView))
          .scrollCacheExtent,
      ScrollCacheExtent.pixels(layout.mainAxisStride),
    );
    expect(calls, 1);
  });
}
