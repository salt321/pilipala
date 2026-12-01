import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:hive/hive.dart';
import 'package:pilipala/http/live.dart';
import 'package:pilipala/http/black.dart';
import 'package:pilipala/models/live/follow.dart';
import 'package:pilipala/models/live/item.dart';
import 'package:pilipala/utils/storage.dart';

class LiveController extends GetxController {
  final ScrollController scrollController = ScrollController();
  int count = 12;
  int _currentPage = 1;
  RxInt crossAxisCount = 2.obs;
  RxList<LiveItemModel> liveList = <LiveItemModel>[].obs;
  RxList<LiveFollowingItemModel> liveFollowingList =
      <LiveFollowingItemModel>[].obs;
  bool flag = false;
  Future? _pending;
  Future? _pendingFollowing;
  final loadError = ''.obs;
  final loading = false.obs;
  bool _hasMore = true;
  bool get canLoadMore =>
      _currentPage > 1 && _hasMore && !loading.value && loadError.value.isEmpty;
  final publicFallback = false.obs;
  OverlayEntry? popupDialog;
  Box setting = GStrorage.setting;

  @override
  void onInit() {
    super.onInit();
    crossAxisCount.value =
        setting.get(SettingBoxKey.customRows, defaultValue: 2);
  }

  // 获取推荐
  Future queryLiveList(type) {
    return _pending ??=
        _requestLiveList(type).whenComplete(() => _pending = null);
  }

  Future _requestLiveList(type) async {
    final page = type == 'init' ? 1 : _currentPage;
    final account = BlackHttp.account;
    loading.value = true;
    loadError.value = '';
    try {
      var res = await LiveHttp.liveList(
        pn: page,
        publicOnly: type != 'init' && publicFallback.value,
      );
      if (isClosed || account != BlackHttp.account) {
        return {'status': false, 'msg': '账号或页面已变化，请重新打开'};
      }
      if (res['status']) {
        publicFallback.value = res['publicFallback'] == true;
        if (type == 'init') {
          liveList.value = res['data'];
        } else if (type == 'onLoad') {
          liveList.addAll(res['data']);
        }
        _currentPage = page + 1;
        _hasMore = (res['data'] as List).isNotEmpty;
      } else {
        loadError.value = res['msg']?.toString() ?? '直播加载失败，请重试';
      }
      return res;
    } catch (error) {
      debugPrint('Live list failed: ${error.runtimeType}');
      if (!isClosed && account == BlackHttp.account) {
        loadError.value = '直播加载失败，请重试';
      }
      return {'status': false, 'msg': '直播加载失败，请重试'};
    } finally {
      loading.value = false;
    }
  }

  // 下拉刷新
  Future onRefresh() async {
    await Future.wait([queryLiveList('init'), fetchLiveFollowing()]);
  }

  // 上拉加载
  Future onLoad() async {
    if (!canLoadMore) return;
    return await queryLiveList('onLoad');
  }

  // 返回顶部并刷新
  void animateToTop() async {
    if (scrollController.offset >=
        MediaQuery.of(Get.context!).size.height * 5) {
      scrollController.jumpTo(0);
    } else {
      await scrollController.animateTo(0,
          duration: const Duration(milliseconds: 500), curve: Curves.easeInOut);
    }
  }

  //
  Future fetchLiveFollowing() {
    return _pendingFollowing ??=
        _requestFollowing().whenComplete(() => _pendingFollowing = null);
  }

  Future _requestFollowing() async {
    final account = BlackHttp.account;
    try {
      var res = await LiveHttp.liveFollowing(pn: 1, ps: 20);
      if (isClosed || account != BlackHttp.account) {
        return {'status': false, 'msg': '账号或页面已变化'};
      }
      if (res['status']) {
        liveFollowingList.value =
            (res['data'].list as List<LiveFollowingItemModel>)
                .where((LiveFollowingItemModel item) => item.liveStatus == 1)
                .toList();
      }
      return res;
    } catch (_) {
      return {'status': false, 'msg': '关注直播加载失败，请重试'};
    }
  }
}
