import 'dart:async';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:hive/hive.dart';
import 'package:pilipala/http/user.dart';
import 'package:pilipala/models/user/fav_folder.dart';
import 'package:pilipala/utils/storage.dart';

class MediaController extends GetxController {
  MediaController({Future<dynamic> Function(int)? folderLoader})
      : _folderLoader = folderLoader ??
            ((mid) => UserHttp.userfavFolder(pn: 1, ps: 5, mid: mid));
  final Future<dynamic> Function(int) _folderLoader;
  Rx<FavFolderData> favFolderData = FavFolderData().obs;
  Box userInfoCache = GStrorage.userInfo;
  RxBool userLogin = false.obs;
  List list = [
    {
      'icon': Icons.file_download_outlined,
      'title': '离线缓存',
      'onTap': () => Get.toNamed('/offlineMedia'),
    },
    {
      'icon': Icons.history,
      'title': '历史记录',
      'onTap': () => Get.toNamed('/history'),
    },
    {
      'icon': Icons.queue_music,
      'title': '播放列表',
      'onTap': () => Get.toNamed('/playlists'),
    },
    {
      'icon': Icons.star_border,
      'title': '我的收藏',
      'onTap': () => Get.toNamed('/fav'),
    },
    {
      'icon': Icons.watch_later_outlined,
      'title': '稍后再看',
      'onTap': () => Get.toNamed('/later'),
    },
    {
      'icon': Icons.subscriptions_outlined,
      'title': '我的订阅',
      'onTap': () => Get.toNamed('/subscription'),
    },
  ];
  dynamic userInfo;
  int? mid;
  final ScrollController scrollController = ScrollController();
  StreamSubscription<BoxEvent>? _accountSubscription;
  int _session = 0;
  int _request = 0;

  void _syncAccount() {
    final cached = userInfoCache.get('userInfoCache');
    if (cached?.mid != userInfo?.mid) {
      _session++;
      _request++;
      favFolderData.value = FavFolderData(count: 0, list: []);
    }
    userInfo = cached;
    mid = cached?.mid;
    userLogin.value = mid != null && mid! > 0;
  }

  @override
  void onInit() {
    super.onInit();
    _syncAccount();
    _accountSubscription =
        userInfoCache.watch(key: 'userInfoCache').listen((_) => _syncAccount());
  }

  @override
  void onClose() {
    _request++;
    _accountSubscription?.cancel();
    scrollController.dispose();
    super.onClose();
  }

  Future<dynamic> queryFavFolder() async {
    _syncAccount();
    if (!userLogin.value) {
      return {'status': false, 'data': [], 'msg': '未登录'};
    }
    final account = GStrorage.userInfo.get('userInfoCache')?.mid;
    final session = _session;
    final request = ++_request;
    try {
      var res = await _folderLoader(account);
      if (isClosed ||
          session != _session ||
          request != _request ||
          account != GStrorage.userInfo.get('userInfoCache')?.mid) {
        return {'status': false, 'msg': '账号已变化，请刷新'};
      }
      if (res['status'] == true && res['data'] is FavFolderData) {
        favFolderData.value = res['data'];
      }
      return res;
    } catch (_) {
      if (isClosed ||
          session != _session ||
          request != _request ||
          account != GStrorage.userInfo.get('userInfoCache')?.mid) {
        return {'status': false, 'stale': true};
      }
      return {'status': false, 'msg': '收藏夹加载失败，请重试'};
    }
  }
}
