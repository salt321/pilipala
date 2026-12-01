import 'package:flutter/material.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';
import 'package:pilipala/http/user.dart';
import 'package:pilipala/models/user/fav_detail.dart';

import '../../http/video.dart';

class FavSearchController extends GetxController {
  final ScrollController scrollController = ScrollController();
  Rx<TextEditingController> controller = TextEditingController().obs;
  final FocusNode searchFocusNode = FocusNode();
  RxString searchKeyWord = ''.obs; // 搜索词
  String hintText = '请输入已收藏视频名称'; // 默认
  RxBool loadingStatus = false.obs; // 加载状态
  RxString loadingText = '加载中...'.obs; // 加载提示
  bool hasMore = false;
  late int searchType;
  late int mediaId;

  int currentPage = 1; // 当前页
  int count = 0; // 总数
  VoidCallback? _onChanged;
  RxList<FavDetailItemData> favList = <FavDetailItemData>[].obs;

  @override
  void onInit() {
    super.onInit();
    searchType = int.parse(Get.parameters['searchType']!);
    mediaId = int.parse(Get.parameters['mediaId']!);
    final arguments = Get.arguments;
    final callback = arguments is Map ? arguments['onChanged'] : null;
    if (callback is VoidCallback) _onChanged = callback;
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
    if (isClosed || loadingStatus.value) return;
    currentPage = 1;
    searchFav();
  }

  // 搜索收藏夹视频
  Future searchFav({type = 'init'}) async {
    if (isClosed || loadingStatus.value) return;
    loadingStatus.value = true;
    try {
      var res = await UserHttp.userFavFolderDetail(
        pn: currentPage,
        ps: 20,
        mediaId: mediaId,
        keyword: searchKeyWord.value,
        type: searchType,
      );
      if (isClosed) return;
      if (res['status']) {
        if (currentPage == 1 && type == 'init') {
          favList.value = res['data'].medias;
        } else if (type == 'onLoad') {
          favList.addAll(res['data'].medias);
        }
        hasMore = res['data'].hasMore ?? false;
        currentPage += 1;
      } else {
        SmartDialog.showToast(res['msg'] ?? '收藏搜索失败，请重试');
      }
    } catch (_) {
      if (!isClosed) SmartDialog.showToast('收藏搜索失败，请重试');
    } finally {
      if (!isClosed) loadingStatus.value = false;
    }
  }

  onLoad() {
    if (!hasMore) return;
    searchFav(type: 'onLoad');
  }

  onCancelFav(int id) async {
    var result = await VideoHttp.favVideo(
        aid: id, addIds: '', delIds: mediaId.toString());
    if (isClosed) return;
    if (result['status']) {
      List dataList = favList;
      for (var i in dataList) {
        if (i.id == id) {
          dataList.remove(i);
          break;
        }
      }
      SmartDialog.showToast('取消收藏');
      _onChanged?.call();
    }
  }

  @override
  void onClose() {
    _onChanged = null;
    // 滚动控制器由 FavSearchPage 释放，避免重复 dispose。
    controller.value.dispose();
    searchFocusNode.dispose();
    super.onClose();
  }
}
