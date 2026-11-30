import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:hive/hive.dart';
import 'package:pilipala/http/live.dart';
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
  bool _loading = false;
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
  Future queryLiveList(type) async {
    if (_loading) return {'status': false, 'msg': '直播列表正在加载'};
    _loading = true;
    if (type == 'init') _currentPage = 1;
    try {
      var res = await LiveHttp.liveList(
        pn: _currentPage,
        publicOnly: type != 'init' && publicFallback.value,
      );
      if (res['status']) {
        publicFallback.value = res['publicFallback'] == true;
        if (type == 'init') {
          liveList.value = res['data'];
        } else if (type == 'onLoad') {
          liveList.addAll(res['data']);
        }
        _currentPage += 1;
      }
      return res;
    } finally {
      _loading = false;
    }
  }

  // 下拉刷新
  Future onRefresh() async {
    await Future.wait([queryLiveList('init'), fetchLiveFollowing()]);
  }

  // 上拉加载
  Future onLoad() async {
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
  Future fetchLiveFollowing() async {
    try {
      var res = await LiveHttp.liveFollowing(pn: 1, ps: 20);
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
