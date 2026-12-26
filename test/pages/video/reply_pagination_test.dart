import 'package:PiliPlus/grpc/bilibili/main/community/reply/v1.pb.dart';
import 'package:PiliPlus/http/loading_state.dart';
import 'package:PiliPlus/pages/common/dyn/common_dyn_controller.dart';
import 'package:PiliPlus/pages/video/reply/controller.dart';
import 'package:PiliPlus/pages/video/reply_reply/controller.dart';
import 'package:fixnum/fixnum.dart';
import 'package:flutter_test/flutter_test.dart';

ReplyInfo _reply(int id) => ReplyInfo(
  id: Int64(id),
  content: Content(message: 'same'),
);

MainListReply _page(List<int> ids, String offset) {
  final page = MainListReply(replies: ids.map(_reply));
  page.ensureSubjectControl().count = Int64(100);
  page.ensurePaginationReply().nextOffset = offset;
  return page;
}

class _Video extends VideoReplyController {
  _Video() : super(heroTag: 'test');

  late MainListReply result;
  int requests = 0;

  @override
  Future<LoadingState<MainListReply>> customGetData() async {
    requests++;
    return Success(result);
  }

  @override
  Future<LoadingState<FoldListResp>> fetchFoldList() async =>
      Success(FoldListResp(replies: [2, 3, 3, 4].map(_reply)));

  List<ReplyInfo> get items => loadingState.value.data!;
}

class _Dynamic extends CommonDynController {
  @override
  int get oid => 1;
  @override
  int get replyType => 17;
  @override
  int get sourceId => oid;

  @override
  Future<LoadingState<MainListReply>> customGetData() async =>
      Success(_page(nextOffset == null ? [1, 1, 2] : [2, 3], 'a'));
}

class _Thread extends VideoReplyReplyController {
  _Thread({super.dialog})
    : super(
        hasRoot: true,
        id: dialog == null ? 2 : null,
        oid: 1,
        rpid: 9,
        replyType: 1,
      );

  int? jumpedTo;
  @override
  void jumpToItem(int index) => jumpedTo = index;

  @override
  Future<LoadingState> customGetData() async {
    final replies = (nextOffset == null ? [1, 1, 2] : [2, 3, 3]).map(_reply);
    if (dialog != null) {
      final result = DialogListReply(replies: replies);
      result.ensurePaginationReply().nextOffset = 'a';
      return Success(result);
    }
    final result = DetailListReply(
      root: ReplyInfo(count: Int64(10), replies: replies),
    );
    result.ensurePaginationReply().nextOffset = 'a';
    return Success(result);
  }
}

List<int> _ids(List<ReplyInfo> replies) =>
    replies.map((item) => item.id.toInt()).toList();

void main() {
  test(
    'pinned reply wins and equal text with different IDs survives',
    () async {
      final top = _reply(2)..replies.addAll([5, 5, 6].map(_reply));
      final c = _Video()..result = (_page([1, 2, 1, 3], 'a')..upTop = top);
      await c.queryData();
      expect(_ids(c.items), [2, 1, 3]);
      expect(c.items.first, same(top));
      expect(_ids(c.items.first.replies), [5, 6]);
    },
  );

  test('repeated page stops pagination without appending duplicates', () async {
    final c = _Video()..result = _page([1, 2], 'a');
    await c.queryData();
    c.result = _page([1, 2], 'a');
    await c.onLoadMore();
    await c.onLoadMore();
    expect(c.requests, 2);
    expect(c.isEnd, isTrue);
    expect(_ids(c.items), [1, 2]);
  });

  test(
    'advancing cursor survives duplicate page and keeps new final rows',
    () async {
      final c = _Video()..result = _page([1, 2], 'a');
      await c.queryData();
      final original = c.items.last;
      c.result = _page([2, 1], 'b');
      await c.onLoadMore();
      expect(c.isEnd, isFalse);
      expect(c.nextOffset, 'b');
      c.result = _page([2, 3, 3, 4], 'b');
      await c.onLoadMore();
      expect(c.isEnd, isTrue);
      expect(_ids(c.items), [1, 2, 3, 4]);
      expect(c.items[1], same(original));
    },
  );

  test('refresh replaces old objects and keeps unidentified rows', () async {
    final c = _Video()..result = _page([1, 2], '');
    await c.queryData();
    final old = c.items.last;
    c.result = _page([2, 2, 0, 0], 'a');
    await c.onRefresh();
    expect(_ids(c.items), [2, 0, 0]);
    expect(c.items.first, isNot(same(old)));
    expect(c.isEnd, isFalse);
  });

  test('fold count includes only newly appended replies', () async {
    final c = _Video()..result = _page([1, 2], 'a');
    await c.queryData();
    c.foldCard = FoldCard();
    await c.loadFoldList(toast: false);
    expect(_ids(c.items), [1, 2, 3, 4]);
    expect(c.count.value, 102);
    expect(c.foldCard, isNull);
  });

  test('dynamic replies remove overlaps across pages', () async {
    final c = _Dynamic();
    await c.queryData();
    await c.onLoadMore();
    expect(_ids(c.loadingState.value.data!), [1, 2, 3]);
  });

  for (final dialog in [null, 7]) {
    test(
      'thread pages deduplicate before locating replies (dialog=$dialog)',
      () async {
        final c = _Thread(dialog: dialog);
        await c.queryData();
        if (dialog == null) expect(c.jumpedTo, 1);
        await c.onLoadMore();
        expect(_ids(c.loadingState.value.data!), [1, 2, 3]);
      },
    );
  }
}
