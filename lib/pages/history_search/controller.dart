import 'dart:async';
import 'package:flutter/material.dart';
import '../../utils/list_removal.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';
import 'package:pilipala/http/user.dart';
import 'package:pilipala/models/user/history.dart';

class HistorySearchController extends GetxController {
  final ScrollController scrollController = ScrollController();
  Rx<TextEditingController> controller = TextEditingController().obs;
  final FocusNode searchFocusNode = FocusNode();
  RxString searchKeyWord = ''.obs;
  String hintText = '搜索';
  RxBool loadingStatus = false.obs;
  RxString loadingText = '加载中...'.obs;
  late int mid;
  RxString uname = ''.obs;
  int pn = 1;
  int count = 0;
  RxList<HisListItem> historyList = <HisListItem>[].obs;
  RxBool enableMultiple = false.obs;
  StreamSubscription<ListRemoval>? _removals;
  late final int _account;
  int _revision = 0;

  @override
  void onInit() {
    super.onInit();
    _account = ListRemovalBus.account;
    _removals = ListRemovalBus.events.listen(_applyRemoval);
  }

  void _applyRemoval(ListRemoval event) {
    if (isClosed ||
        event.account != _account ||
        event.target != RemovalTarget.history) {
      return;
    }
    _revision++;
    final before = historyList.length;
    if (event.clear) {
      historyList.clear();
      count = 0;
    } else {
      historyList.removeWhere((item) =>
          ListRemovalBus.historyKey(item.kid, item.history?.business) ==
          event.key);
      count = (count - (before - historyList.length)).clamp(0, count);
    }
  }

  @override
  void onClose() {
    _removals?.cancel();
    controller.value.dispose();
    searchFocusNode.dispose();
    // 滚动控制器仍由 HistorySearchPage 释放。
    super.onClose();
  }

  // 清空搜索
  void onClear() {
    if (searchKeyWord.value.isNotEmpty && controller.value.text != '') {
      controller.value.clear();
      searchKeyWord.value = '';
    } else {
      Get.back();
    }
  }

  void onChange(value) {
    searchKeyWord.value = value;
  }

  //  提交搜索内容
  void submit() {
    if (!loadingStatus.value) {
      pn = 1;
      searchHistories();
    }
  }

  // 搜索视频
  Future searchHistories({type = 'init'}) async {
    if (isClosed || loadingStatus.value) return;
    if (type == 'onLoad' && loadingText.value == '没有更多了') {
      return;
    }
    loadingStatus.value = true;
    final revision = _revision;
    try {
      var res = await UserHttp.searchHistory(
        pn: pn,
        keyword: controller.value.text,
      );
      if (isClosed) return res;
      if (revision != _revision || _account != ListRemovalBus.account) {
        loadingStatus.value = false;
        return res;
      }
      if (res['status']) {
        if (type == 'init' && pn == 1) {
          historyList.value = res['data'].list;
        } else {
          historyList.addAll(res['data'].list);
        }
        count = res['data'].page['total'];
        if (historyList.length == count) {
          loadingText.value = '没有更多了';
        } else {
          loadingText.value = '加载中...';
        }
        pn += 1;
      } else {
        SmartDialog.showToast(res['msg'] ?? '历史搜索失败，请重试');
      }
      return res;
    } catch (_) {
      if (!isClosed) SmartDialog.showToast('历史搜索失败，请重试');
    } finally {
      if (!isClosed) loadingStatus.value = false;
    }
  }

  onLoad() {
    searchHistories(type: 'onLoad');
  }

  Future delHistory(kid, business) async {
    final resKid = ListRemovalBus.historyKey(kid, business);
    var res = await UserHttp.delHistory(resKid);
    SmartDialog.showToast(res['msg']);
    // loadingStatus.value = fasle;
  }
}
