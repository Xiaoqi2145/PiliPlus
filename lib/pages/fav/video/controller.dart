import 'package:PiliPlus/http/fav.dart';
import 'package:PiliPlus/http/loading_state.dart';
import 'package:PiliPlus/models_new/fav/fav_folder/data.dart';
import 'package:PiliPlus/models_new/fav/fav_folder/list.dart';
import 'package:PiliPlus/pages/common/common_list_controller.dart';
import 'package:PiliPlus/utils/accounts.dart';
import 'package:PiliPlus/utils/platform_utils.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';

class FavController extends CommonListController<FavFolderData, FavFolderInfo> {
  FavController({this.saveOrder = FavHttp.sortFavFolder});
  final Future<LoadingState<void>> Function({required String sort}) saveOrder;
  final savingOrder = false.obs;

  Future<void> reorderFolders(int from, int to) async {
    final before = loadingState.value.dataOrNull;
    if (before == null ||
        savingOrder.value ||
        isLoading ||
        from <= 0 ||
        from >= before.length ||
        to >= before.length) {
      return;
    }
    // 默认收藏夹始终在首位。
    if (to < 1) to = 1;
    if (from == to) return;
    final next = List.of(before);
    next.insert(to, next.removeAt(from));
    savingOrder.value = true;
    loadingState.value = Success(next);
    var saved = false;
    try {
      final result = await saveOrder(
        sort: next.map((folder) => folder.id).join(','),
      );
      saved = result.isSuccess;
      if (!saved) result.toast();
    } catch (_) {
      SmartDialog.showToast('收藏夹排序保存失败');
    } finally {
      if (!saved && identical(loadingState.value.dataOrNull, next)) {
        loadingState.value = Success(before);
      }
      savingOrder.value = false;
    }
  }

  late final account = Accounts.main;

  @override
  void onInit() {
    super.onInit();
    queryData();
  }

  @override
  Future<void> queryData([bool isRefresh = true]) {
    if (!account.isLogin) {
      loadingState.value = const Error('账号未登录');
      return Future.syncValue(null);
    }
    return super.queryData(isRefresh);
  }

  @override
  List<FavFolderInfo>? getDataList(FavFolderData response) {
    if (PlatformUtils.isDesktop || response.hasMore == false) {
      isEnd = true;
    }
    return response.list;
  }

  @override
  Future<LoadingState<FavFolderData>> customGetData() => PlatformUtils.isDesktop
      ? FavHttp.allFavFolders(account.mid)
      : FavHttp.userfavFolder(
          pn: page,
          ps: 20,
          mid: account.mid,
        );
}
