import 'package:PiliPlus/http/loading_state.dart';
import 'package:PiliPlus/http/member.dart';
import 'package:PiliPlus/models/common/member/archive_order_type_app.dart';
import 'package:PiliPlus/models/member/info.dart';
import 'package:PiliPlus/models_new/space/space_archive/data.dart';
import 'package:PiliPlus/models_new/space/space_archive/item.dart';
import 'package:PiliPlus/pages/common/common_list_controller.dart';
import 'package:PiliPlus/utils/accounts.dart';
import 'package:PiliPlus/utils/extension/scroll_controller_ext.dart';
import 'package:get/get.dart';

class HorizontalMemberPageController
    extends CommonListController<SpaceArchiveData, SpaceArchiveItem> {
  HorizontalMemberPageController({
    required this.mid,
    required this.currAid,
  });

  late int mid;

  final Rx<LoadingState<MemberInfoModel>> userState =
      LoadingState<MemberInfoModel>.loading().obs;
  final RxMap userStat = {}.obs;

  @override
  void onInit() {
    super.onInit();
    getUserInfo();
    queryData();
  }

  Future<void> getUserInfo() async {
    final res = await MemberHttp.memberInfo(mid: mid);
    userState.value = res;
    if (res.isSuccess) {
      getMemberStat();
      getMemberView();
    }
  }

  Future<void> getMemberStat() async {
    final res = await MemberHttp.memberStat(mid: mid);
    if (res case Success(:final response)) {
      userStat.addAll(response);
    }
  }

  Future<void> getMemberView() async {
    if (!Accounts.main.isLogin) {
      return;
    }
    final res = await MemberHttp.memberView(mid: mid);
    if (res case Success(:final response)) {
      userStat.addAll(response);
    }
  }

  @override
  bool customHandleResponse(bool isRefresh, Success response) {
    SpaceArchiveData data = response.response;
    count = data.count;
    if (isLoadPrevious) {
      hasPrev = data.item?.isNotEmpty == true && data.hasPrev == true;
    } else {
      hasNext = data.hasNext ?? false;
      if (isRefresh) hasPrev = data.hasPrev ?? true;
    }
    if (isLoadPrevious) {
      if (loadingState.value case Success(:final response)) {
        (data.item ??= <SpaceArchiveItem>[]).addAll(response!);
      }
    } else if (!isRefresh) {
      if (loadingState.value case Success(:final response)) {
        (data.item ??= <SpaceArchiveItem>[]).insertAll(0, response!);
      }
    }
    firstAid = data.item?.firstOrNull?.param;
    lastAid = data.item?.lastOrNull?.param;
    loadingState.value = Success(data.item);
    isLoadPrevious = false;
    page++;
    return true;
  }

  String? currAid;
  String? firstAid;
  String? lastAid;
  ArchiveOrderTypeApp order = .pubdate;
  int? count;
  bool isLoadPrevious = false;
  bool hasPrev = true;
  bool hasNext = true;

  Future<LoadingState<SpaceArchiveData>> _fetch(
    String? aid, {
    bool previous = false,
    bool include = false,
  }) => MemberHttp.spaceArchive(
    type: .video,
    mid: mid,
    aid: aid,
    order: order,
    sort: previous ? .asc : null,
    pn: null,
    next: null,
    seasonId: null,
    seriesId: null,
    includeCursor: include ? true : null,
  );

  @override
  Future<LoadingState<SpaceArchiveData>> customGetData() async {
    if (page != 1) {
      return _fetch(
        isLoadPrevious ? firstAid : lastAid,
        previous: isLoadPrevious,
      );
    }
    final res = await _fetch(currAid, include: true);
    final data = res.dataOrNull;
    final first = data?.item?.firstOrNull?.param;
    if (data != null &&
        first != null &&
        currAid != null &&
        data.hasPrev != false) {
      try {
        final prev = (await _fetch(first, previous: true)).dataOrNull;
        if (prev != null) {
          data.item!.insertAll(0, prev.item ?? const []);
          data.hasPrev = prev.hasPrev ?? false;
        }
      } catch (_) {
        // 保留当前页，允许下拉重试。
      }
    }
    return res;
  }

  Future<void> loadPrevious() async {
    if (isLoading || !hasPrev || firstAid == null) return;
    isLoadPrevious = true;
    try {
      // 翻页失败时保留现有列表，避免刷新错误页替换当前内容。
      await queryData(false);
    } finally {
      isLoadPrevious = false;
      isLoading = false;
    }
  }

  @override
  Future<void> onReload() {
    isLoadPrevious = false;
    firstAid = null;
    lastAid = null;
    hasNext = true;
    hasPrev = true;
    isEnd = false;
    page = 1;
    scrollController.jumpToTop();
    return super.onReload();
  }

  void queryBySort() {
    if (isLoading) return;
    order = order == .pubdate ? .click : .pubdate;
    onReload();
  }
}
