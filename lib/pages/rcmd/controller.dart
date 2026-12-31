import 'package:PiliPlus/http/loading_state.dart';
import 'package:PiliPlus/http/video.dart';
import 'package:PiliPlus/models/common/rcmd_source.dart';
import 'package:PiliPlus/pages/common/common_controller.dart'
    show RefreshImplMixin;
import 'package:PiliPlus/pages/common/common_list_controller.dart';
import 'package:PiliPlus/utils/extension/scroll_controller_ext.dart';
import 'package:PiliPlus/utils/storage_pref.dart';

class RcmdController extends CommonListController with RefreshImplMixin {
  late bool enableSaveLastData = Pref.enableSaveLastData;

  /// 可在设置页切换后立即生效，无需重启
  late RcmdSource rcmdSource = Pref.rcmdSource;

  int? lastRefreshAt;
  late bool savedRcmdTip = Pref.savedRcmdTip;

  @override
  bool get isEnd => false;

  @override
  void onInit() {
    super.onInit();
    onRefresh();
  }

  @override
  Future<LoadingState> customGetData() {
    return switch (rcmdSource) {
      RcmdSource.app => VideoHttp.rcmdVideoListApp(freshIdx: page),
      // 桌面端：与官方 Windows 客户端一致，每次请求 30 条
      RcmdSource.desktop => VideoHttp.rcmdVideoList(
        freshIdx: page,
        ps: 30,
        desktop: true,
      ),
      RcmdSource.web => VideoHttp.rcmdVideoList(freshIdx: page, ps: 20),
    };
  }

  @override
  bool handleError(String? errMsg) {
    return enableSaveLastData;
  }

  @override
  void handleListResponse(List dataList) {
    if (enableSaveLastData && page == 0) {
      if (loadingState.value case Success(:final response)) {
        if (response != null && response.isNotEmpty) {
          if (savedRcmdTip) {
            lastRefreshAt = dataList.length;
          }
          if (response.length > 200) {
            dataList.addAll(response.take(50));
          } else {
            dataList.addAll(response);
          }
        }
      }
    }
  }

  Future<void>? _request;
  late RcmdSource _requestedSource;

  // A refresh must not reset the page while an append is in flight.
  // Coalesce pulls and discard old results when the source has changed.
  @override
  Future<void> onRefresh() async {
    if (_request case final pending?) {
      if (page == 0 && _requestedSource == rcmdSource) return pending;
      await pending;
      if (_request case final refresh?) return refresh;
    }
    if (isClosed) return;
    page = 0;
    isEnd = false;
    await queryData();
  }

  @override
  Future<void> queryData([bool isRefresh = true]) {
    if (_request case final pending?) return pending;
    _requestedSource = rcmdSource;
    return _request = super.queryData(isRefresh).whenComplete(() {
      _request = null;
      isLoading = false;
    });
  }

  @override
  bool customHandleResponse(bool isRefresh, Success response) =>
      isClosed || _requestedSource != rcmdSource;

  void toTopAndRefresh() {
    scrollController.jumpToTop();
    showRefresh();
  }
}
