import 'package:flutter/material.dart';
import 'package:pilipala/http/black.dart';
import 'package:get/get.dart';
import 'package:hive/hive.dart';
import 'package:pilipala/http/user.dart';
import 'package:pilipala/models/user/fav_folder.dart';
import 'package:pilipala/models/user/info.dart';
import 'package:pilipala/utils/storage.dart';

class FavController extends GetxController {
  final ScrollController scrollController = ScrollController();
  Rx<FavFolderData> favFolderData = FavFolderData().obs;
  RxList<FavFolderItemData> favFolderList = <FavFolderItemData>[].obs;
  Box userInfoCache = GStrorage.userInfo;
  UserInfoData? userInfo;
  int currentPage = 1;
  int pageSize = 60;
  RxBool hasMore = true.obs;
  late int mid;
  late int ownerMid;
  RxBool isOwner = false.obs;
  Future? _pending;
  final loadError = ''.obs;
  final loading = false.obs;

  @override
  void onInit() {
    mid = int.parse(Get.parameters['mid'] ?? '-1');
    userInfo = userInfoCache.get('userInfoCache');
    ownerMid = userInfo != null ? userInfo!.mid! : -1;
    isOwner.value = mid == -1 || mid == ownerMid;
    super.onInit();
  }

  Future<dynamic> queryFavFolder({type = 'init'}) {
    return _pending ??=
        _requestFavFolder(type).whenComplete(() => _pending = null);
  }

  Future<dynamic> _requestFavFolder(String type) async {
    userInfo = userInfoCache.get('userInfoCache');
    ownerMid = userInfo?.mid ?? -1;
    isOwner.value = mid == -1 || mid == ownerMid;
    if (userInfo == null) {
      return {'status': false, 'msg': '账号未登录', 'code': -101};
    }
    if (!hasMore.value && type != 'init') {
      return {'status': true, 'data': favFolderData.value};
    }
    final page = type == 'init' ? 1 : currentPage;
    final account = BlackHttp.account;
    loading.value = true;
    loadError.value = '';
    try {
      var res = await UserHttp.userfavFolder(
        pn: page,
        ps: pageSize,
        mid: isOwner.value ? ownerMid : mid,
      );
      if (isClosed || account != BlackHttp.account) {
        return {'status': false, 'msg': '账号或页面已变化'};
      }
      if (res['status']) {
        if (type == 'init') {
          favFolderData.value = res['data'];
          favFolderList.value = res['data'].list ?? [];
        } else {
          if ((res['data'].list ?? []).isNotEmpty) {
            favFolderList.addAll(res['data'].list ?? []);
            favFolderData.update((val) {});
          }
        }
        hasMore.value = res['data'].hasMore ?? false;
        currentPage = page + 1;
      } else {
        loadError.value = res['msg']?.toString() ?? '收藏夹加载失败';
      }
      return res;
    } catch (error) {
      debugPrint('Favorites load failed: ${error.runtimeType}');
      if (!isClosed && account == BlackHttp.account) {
        loadError.value = '收藏夹加载失败，请重试';
      }
      return {'status': false, 'msg': '收藏夹加载失败，请重试'};
    } finally {
      loading.value = false;
    }
  }

  Future onLoad() async {
    if (loading.value || loadError.value.isNotEmpty || currentPage == 1) return;
    return queryFavFolder(type: 'onload');
  }

  removeFavFolder({required int mediaIds}) async {
    for (var i in favFolderList) {
      if (i.id == mediaIds) {
        favFolderList.remove(i);
        break;
      }
    }
  }
}
