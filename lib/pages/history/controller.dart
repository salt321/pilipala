import 'dart:async';
import 'package:flutter/material.dart';
import '../../utils/list_removal.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';
import 'package:hive/hive.dart';
import 'package:pilipala/http/user.dart';
import 'package:pilipala/models/user/history.dart';
import 'package:pilipala/models/user/info.dart';
import 'package:pilipala/utils/storage.dart';

class HistoryController extends GetxController {
  final ScrollController scrollController = ScrollController();
  RxList<HisListItem> historyList = <HisListItem>[].obs;
  RxBool isLoadingMore = false.obs;
  RxBool pauseStatus = false.obs;
  Box localCache = GStrorage.localCache;
  RxBool isLoading = false.obs;
  RxBool enableMultiple = false.obs;
  RxInt checkedCount = 0.obs;
  Box userInfoCache = GStrorage.userInfo;
  UserInfoData? userInfo;
  StreamSubscription<ListRemoval>? _removals;
  int _revision = 0;

  @override
  void onInit() {
    super.onInit();
    historyStatus();
    userInfo = userInfoCache.get('userInfoCache');
    _removals = ListRemovalBus.events.listen(_applyRemoval);
  }

  void _applyRemoval(ListRemoval event) {
    if (isClosed ||
        event.account != userInfo?.mid ||
        event.target != RemovalTarget.history) {
      return;
    }
    _revision++;
    if (event.clear) {
      historyList.clear();
    } else {
      historyList.removeWhere((item) =>
          ListRemovalBus.historyKey(item.kid, item.history?.business) ==
          event.key);
    }
    checkedCount.value =
        historyList.where((item) => item.checked == true).length;
  }

  Future queryHistoryList({type = 'init'}) async {
    if (userInfo == null) {
      return {'status': false, 'msg': '账号未登录', 'code': -101};
    }
    int max = 0;
    if (isClosed ||
        isLoadingMore.value ||
        (type == 'onload' && historyList.isEmpty)) {
      return {'status': false, 'msg': '当前无法加载更多记录'};
    }
    int viewAt = 0;
    if (type == 'onload') {
      max = historyList.last.history!.oid!;
      viewAt = historyList.last.viewAt!;
    }
    isLoadingMore.value = true;
    final revision = _revision;
    try {
      var res = await UserHttp.historyList(max, viewAt);
      if (isClosed ||
          revision != _revision ||
          userInfo?.mid != userInfoCache.get('userInfoCache')?.mid) {
        return res;
      }
      if (res['status']) {
        if (type == 'onload') {
          historyList.addAll(res['data'].list);
        } else {
          historyList.value = res['data'].list;
        }
      }
      return res;
    } catch (_) {
      return {'status': false, 'msg': '历史记录加载失败，请重试'};
    } finally {
      if (!isClosed) isLoadingMore.value = false;
    }
  }

  Future onLoad() async {
    final result = await queryHistoryList(type: 'onload');
    if (!isClosed && result['status'] != true) {
      SmartDialog.showToast(result['msg']);
    }
  }

  Future onRefresh() async {
    final result = await queryHistoryList(type: 'onRefresh');
    if (!isClosed && result['status'] != true) {
      SmartDialog.showToast(result['msg']);
    }
  }

  @override
  void onClose() {
    _removals?.cancel();
    scrollController.dispose();
    super.onClose();
  }

  // 暂停观看历史
  Future onPauseHistory() async {
    SmartDialog.show(
      useSystem: true,
      animationType: SmartAnimationType.centerFade_otherSlide,
      builder: (BuildContext context) {
        return AlertDialog(
          title: const Text('提示'),
          content:
              Text(!pauseStatus.value ? '啊叻？你要暂停历史记录功能吗？' : '啊叻？要恢复历史记录功能吗？'),
          actions: [
            TextButton(
                onPressed: () => SmartDialog.dismiss(),
                child: const Text('取消')),
            TextButton(
              onPressed: () async {
                SmartDialog.showLoading(msg: '请求中');
                var res = await UserHttp.pauseHistory(!pauseStatus.value);
                SmartDialog.dismiss();
                if (res.data['code'] == 0) {
                  SmartDialog.showToast(
                      !pauseStatus.value ? '暂停观看历史' : '恢复观看历史');
                  pauseStatus.value = !pauseStatus.value;
                  localCache.put(LocalCacheKey.historyPause, pauseStatus.value);
                }
                SmartDialog.dismiss();
              },
              child: Text(!pauseStatus.value ? '确认暂停' : '确认恢复'),
            )
          ],
        );
      },
    );
  }

  // 观看历史暂停状态
  Future historyStatus() async {
    var res = await UserHttp.historyStatus();
    if (isClosed || userInfo?.mid != userInfoCache.get('userInfoCache')?.mid) {
      return;
    }
    if (res.data['code'] == 0) {
      pauseStatus.value = res.data['data'];
      localCache.put(LocalCacheKey.historyPause, res.data['data']);
    }
  }

  // 清空观看历史
  Future onClearHistory() async {
    SmartDialog.show(
      useSystem: true,
      animationType: SmartAnimationType.centerFade_otherSlide,
      builder: (BuildContext context) {
        return AlertDialog(
          title: const Text('提示'),
          content: const Text('啊叻？你要清空历史记录功能吗？'),
          actions: [
            TextButton(
                onPressed: () => SmartDialog.dismiss(),
                child: const Text('取消')),
            TextButton(
              onPressed: () async {
                SmartDialog.showLoading(msg: '请求中');
                var res = await UserHttp.clearHistory();
                SmartDialog.dismiss();
                if (res.data['code'] == 0) {
                  SmartDialog.showToast('清空观看历史');
                } else {
                  SmartDialog.showToast('清空失败，请重试');
                }
                SmartDialog.dismiss();
              },
              child: const Text('确认清空'),
            )
          ],
        );
      },
    );
  }

  // 删除某条历史记录
  Future delHistory(kid, business) async {
    final resKid = ListRemovalBus.historyKey(kid, business);
    var res = await UserHttp.delHistory(resKid);
    SmartDialog.showToast(res['msg']);
  }

  // 删除已看历史记录
  Future onDelHistory() async {
    /// TODO 优化
    List<HisListItem> result =
        historyList.where((e) => e.progress == -1).toList();
    for (HisListItem i in result) {
      if (isClosed || ListRemovalBus.account != userInfo?.mid) break;
      final res = await UserHttp.delHistory(
          ListRemovalBus.historyKey(i.kid, i.history?.business));
      if (res['status'] != true) {
        SmartDialog.showToast('部分记录删除失败，请重试');
        return;
      }
    }
    SmartDialog.showToast('操作完成');
  }

  // 删除选中的记录
  Future onDelCheckedHistory() async {
    SmartDialog.show(
      useSystem: true,
      animationType: SmartAnimationType.centerFade_otherSlide,
      builder: (BuildContext context) {
        return AlertDialog(
          title: const Text('提示'),
          content: const Text('确认删除所选历史记录吗？'),
          actions: [
            TextButton(
              onPressed: () => SmartDialog.dismiss(),
              child: Text(
                '取消',
                style: TextStyle(
                  color: Theme.of(context).colorScheme.outline,
                ),
              ),
            ),
            TextButton(
              onPressed: () async {
                /// TODO 优化
                await SmartDialog.dismiss();
                SmartDialog.showLoading(msg: '请求中');
                List<HisListItem> result =
                    historyList.where((e) => e.checked!).toList();
                for (HisListItem i in result) {
                  if (isClosed || ListRemovalBus.account != userInfo?.mid) {
                    break;
                  }
                  final res = await UserHttp.delHistory(
                      ListRemovalBus.historyKey(i.kid, i.history?.business));
                  if (res['status'] != true) {
                    SmartDialog.dismiss();
                    SmartDialog.showToast('部分记录删除失败，请重试');
                    return;
                  }
                }
                checkedCount.value = 0;
                SmartDialog.dismiss();
                enableMultiple.value = false;
              },
              child: const Text('确认'),
            )
          ],
        );
      },
    );
  }
}
