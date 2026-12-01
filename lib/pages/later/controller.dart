import 'dart:async';
import 'package:flutter/material.dart';
import '../../utils/list_removal.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';
import 'package:hive/hive.dart';
import 'package:pilipala/http/user.dart';
import 'package:pilipala/models/model_hot_video_item.dart';
import 'package:pilipala/models/user/info.dart';
import 'package:pilipala/utils/storage.dart';
import 'package:pilipala/utils/utils.dart';

class LaterController extends GetxController {
  final ScrollController scrollController = ScrollController();
  RxList<HotVideoItemModel> laterList = <HotVideoItemModel>[].obs;
  int count = 0;
  RxBool isLoading = false.obs;
  Box userInfoCache = GStrorage.userInfo;
  UserInfoData? userInfo;
  StreamSubscription<ListRemoval>? _removals;
  int _revision = 0;

  @override
  void onInit() {
    super.onInit();
    userInfo = userInfoCache.get('userInfoCache');
    _removals = ListRemovalBus.events.listen(_applyRemoval);
  }

  void _applyRemoval(ListRemoval event) {
    if (isClosed ||
        event.account != userInfo?.mid ||
        event.target != RemovalTarget.watchLater) {
      return;
    }
    _revision++;
    if (event.clear) {
      laterList.clear();
    } else if (event.key != null) {
      laterList.removeWhere((item) => item.aid.toString() == event.key);
    } else {
      // “移除已看”没有返回删除 ID，保持旧内容直到服务器返回完整新列表。
      _reloadAfterRemoval();
      return;
    }
    count = laterList.length;
  }

  Future<void> _reloadAfterRemoval() async {
    final result = await queryLaterList();
    if (!isClosed && result['status'] != true) {
      SmartDialog.showToast('删除已成功，列表同步失败，请重新进入后重试');
    }
  }

  Future queryLaterList() async {
    if (userInfo == null) {
      return {'status': false, 'msg': '账号未登录', 'code': -101};
    }
    isLoading.value = true;
    final revision = _revision;
    try {
      var res = await UserHttp.seeYouLater();
      if (isClosed ||
          revision != _revision ||
          userInfo?.mid != userInfoCache.get('userInfoCache')?.mid) {
        return res;
      }
      if (res['status']) {
        count = res['data']['count'];
        laterList.value = res['data']['list'];
      }
      return res;
    } catch (_) {
      return {'status': false, 'msg': '稍后再看加载失败，请重试'};
    } finally {
      if (!isClosed) isLoading.value = false;
    }
  }

  @override
  void onClose() {
    _removals?.cancel();
    scrollController.dispose();
    super.onClose();
  }

  Future toViewDel({int? aid}) async {
    SmartDialog.show(
      useSystem: true,
      animationType: SmartAnimationType.centerFade_otherSlide,
      builder: (BuildContext context) {
        return AlertDialog(
          title: const Text('提示'),
          content: Text(
              aid != null ? '即将移除该视频，确定是否移除' : '即将删除所有已观看视频，此操作不可恢复。确定是否删除？'),
          actions: [
            TextButton(
              onPressed: SmartDialog.dismiss,
              child: Text(
                '取消',
                style: TextStyle(color: Theme.of(context).colorScheme.outline),
              ),
            ),
            TextButton(
              onPressed: () async {
                var res = await UserHttp.toViewDel(aid: aid);
                SmartDialog.dismiss();
                SmartDialog.showToast(res['msg']);
              },
              child: Text(aid != null ? '确认移除' : '确认删除'),
            )
          ],
        );
      },
    );
  }

  // 一键清空
  Future toViewClear() async {
    SmartDialog.show(
      useSystem: true,
      animationType: SmartAnimationType.centerFade_otherSlide,
      builder: (BuildContext context) {
        return AlertDialog(
          title: const Text('清空确认'),
          content: const Text('确定要清空你的稍后再看列表吗？'),
          actions: [
            TextButton(
              onPressed: SmartDialog.dismiss,
              child: Text(
                '取消',
                style: TextStyle(color: Theme.of(context).colorScheme.outline),
              ),
            ),
            TextButton(
              onPressed: () async {
                var res = await UserHttp.toViewClear();
                SmartDialog.dismiss();
                SmartDialog.showToast(res['msg']);
              },
              child: const Text('确认'),
            )
          ],
        );
      },
    );
  }

  // 稍后再看播放全部
  Future toViewPlayAll() async {
    final HotVideoItemModel firstItem = laterList.first;
    final String heroTag = Utils.makeHeroTag(firstItem.bvid);
    Get.toNamed(
      '/video?bvid=${firstItem.bvid}&cid=${firstItem.cid}',
      arguments: {
        'videoItem': firstItem,
        'heroTag': heroTag,
        'sourceType': 'watchLater',
        'count': laterList.length,
      },
    );
  }
}
