// ignore_for_file: avoid_print

import 'package:flutter/material.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';
import 'package:hive/hive.dart';
import 'package:pilipala/http/dynamics.dart';
import 'package:pilipala/http/follow.dart';
import 'package:pilipala/http/live.dart';
import 'package:pilipala/models/live/follow.dart';
import 'package:pilipala/models/follow/result.dart';
import 'package:pilipala/http/search.dart';
import 'package:pilipala/models/common/dynamics_type.dart';
import 'package:pilipala/models/dynamics/result.dart';
import 'package:pilipala/models/dynamics/up.dart';
import 'package:pilipala/models/live/item.dart';
import 'package:pilipala/utils/feed_back.dart';
import 'package:pilipala/utils/id_utils.dart';
import 'package:pilipala/utils/route_push.dart';
import 'package:pilipala/utils/storage.dart';

class DynamicsController extends GetxController {
  int page = 1;
  String? offset = '';
  RxList<DynamicItemModel> dynamicsList = <DynamicItemModel>[].obs;
  Rx<DynamicsType> dynamicsType = DynamicsType.values[0].obs;
  RxString dynamicsTypeLabel = '全部'.obs;
  final ScrollController scrollController = ScrollController();
  Rx<FollowUpModel> upData = FollowUpModel().obs;
  int _upRequestVersion = 0;
  final RxString headerError = ''.obs;
  // 默认获取全部动态
  RxInt mid = (-1).obs;
  Rx<UpItem> upInfo = UpItem().obs;
  List filterTypeList = [
    {
      'label': DynamicsType.all.labels,
      'value': DynamicsType.all,
      'enabled': true
    },
    {
      'label': DynamicsType.video.labels,
      'value': DynamicsType.video,
      'enabled': true
    },
    {
      'label': DynamicsType.pgc.labels,
      'value': DynamicsType.pgc,
      'enabled': true
    },
    {
      'label': DynamicsType.article.labels,
      'value': DynamicsType.article,
      'enabled': true
    },
  ];
  bool flag = false;
  RxInt initialValue = 0.obs;
  Box userInfoCache = GStrorage.userInfo;
  RxBool userLogin = false.obs;
  dynamic userInfo;
  RxBool isLoadingDynamic = false.obs;
  Box setting = GStrorage.setting;

  bool get hasReusableFeed =>
      userLogin.value &&
      userInfo?.mid != null &&
      userInfo.mid == userInfoCache.get('userInfoCache')?.mid &&
      dynamicsList.isNotEmpty;

  @override
  void onInit() {
    userInfo = userInfoCache.get('userInfoCache');
    userLogin.value = userInfo != null;
    super.onInit();
    initialValue.value =
        setting.get(SettingBoxKey.defaultDynamicType, defaultValue: 0);
    dynamicsType = DynamicsType.values[initialValue.value].obs;
  }

  Future queryFollowDynamic({type = 'init'}) async {
    if (isLoadingDynamic.value) return;
    if (!userLogin.value) {
      return {'status': false, 'msg': '账号未登录', 'code': -101};
    }
    if (type == 'init') {
      dynamicsList.clear();
    }
    // 下拉刷新数据渲染时会触发onLoad
    if (type == 'onLoad' && page == 1) {
      return;
    }
    isLoadingDynamic.value = true;
    dynamic res;
    var requestPage = type == 'init' ? 1 : page;
    var requestOffset = type == 'init' ? '' : offset;
    try {
      for (var attempt = 0; attempt < 20; attempt++) {
        res = await DynamicsHttp.followDynamic(
          page: requestPage,
          type: dynamicsType.value.values,
          offset: requestOffset,
          mid: mid.value,
        );
        if (res['status'] != true ||
            (res['data'].items ?? []).isNotEmpty ||
            res['data'].hasMore != true) break;
        final next = res['data'].offset;
        if (next == null || next == requestOffset) break;
        if (attempt == 19) {
          SmartDialog.showToast('连续多页内容已过滤，请继续加载');
          break;
        }
        requestOffset = next;
        requestPage++;
      }
    } catch (error) {
      return {
        'status': false,
        'data': [],
        'msg': '动态加载异常\n${error.runtimeType}: $error',
      };
    } finally {
      isLoadingDynamic.value = false;
    }
    if (res['status']) {
      final List<DynamicItemModel> items =
          List<DynamicItemModel>.from(res['data'].items ?? const []);
      if (type == 'onLoad' && items.isEmpty && res['data'].hasMore != true) {
        SmartDialog.showToast('没有更多了');
        return;
      }
      if (type == 'init') {
        dynamicsList.value = items;
      } else {
        dynamicsList.addAll(items);
      }
      offset = res['data'].offset;
      page = requestPage + 1;
    }
    return res;
  }

  onSelectType(value) async {
    dynamicsType.value = filterTypeList[value]['value'];
    dynamicsList.value = <DynamicItemModel>[];
    page = 1;
    initialValue.value = value;
    await queryFollowDynamic();
    scrollController.jumpTo(0);
  }

  pushDetail(item, floor, {action = 'all'}) async {
    feedBack();

    /// 点击评论action 直接查看评论
    if (action == 'comment') {
      Get.toNamed('/dynamicDetail',
          arguments: {'item': item, 'floor': floor, 'action': action});
      return false;
    }
    switch (item!.type) {
      /// 转发的动态
      case 'DYNAMIC_TYPE_FORWARD':
        Get.toNamed('/dynamicDetail',
            arguments: {'item': item, 'floor': floor});
        break;

      /// 图文动态查看
      case 'DYNAMIC_TYPE_DRAW':
        Get.toNamed('/dynamicDetail',
            arguments: {'item': item, 'floor': floor});
        break;
      case 'DYNAMIC_TYPE_AV':
        String bvid = item.modules.moduleDynamic.major.archive.bvid;
        String cover = item.modules.moduleDynamic.major.archive.cover;
        try {
          int cid = await SearchHttp.ab2c(bvid: bvid);
          Get.toNamed('/video?bvid=$bvid&cid=$cid',
              arguments: {'pic': cover, 'heroTag': bvid});
        } catch (err) {
          SmartDialog.showToast(err.toString());
        }
        break;

      /// 专栏文章查看
      case 'DYNAMIC_TYPE_ARTICLE':
        String title = item.modules.moduleDynamic.major.opus.title;
        String jumpUrl = item.modules.moduleDynamic.major.opus.jumpUrl;
        String url =
            jumpUrl.startsWith('//') ? jumpUrl.split('//').last : jumpUrl;
        if (jumpUrl.contains('opus') || jumpUrl.contains('read')) {
          RegExp digitRegExp = RegExp(r'\d+');
          Iterable<Match> matches = digitRegExp.allMatches(jumpUrl);
          String number = matches.first.group(0)!;
          if (jumpUrl.contains('read')) {
            Get.toNamed('/read', parameters: {
              'title': title,
              'id': number,
              'articleType': url.split('/')[1]
            });
          } else {
            Get.toNamed('/opus', parameters: {
              'title': title,
              'id': number,
              'articleType': 'opus'
            });
          }
        } else {
          Get.toNamed(
            '/webview',
            parameters: {
              'url': 'https:$url',
              'type': 'note',
              'pageTitle': title
            },
          );
        }

        break;
      case 'DYNAMIC_TYPE_PGC':
        print('番剧');
        SmartDialog.showToast('暂未支持的类型，请联系开发者');
        break;

      /// 纯文字动态查看
      case 'DYNAMIC_TYPE_WORD':
        print('纯文本');
        Get.toNamed('/dynamicDetail',
            arguments: {'item': item, 'floor': floor});
        break;
      case 'DYNAMIC_TYPE_LIVE_RCMD':
        DynamicLiveModel liveRcmd = item.modules.moduleDynamic.major.liveRcmd;
        ModuleAuthorModel author = item.modules.moduleAuthor;
        LiveItemModel liveItem = LiveItemModel.fromJson({
          'title': liveRcmd.title,
          'uname': author.name,
          'cover': liveRcmd.cover,
          'mid': author.mid,
          'face': author.face,
          'roomid': liveRcmd.roomId,
          'watched_show': liveRcmd.watchedShow,
        });
        Get.toNamed('/liveRoom?roomid=${liveItem.roomId}', arguments: {
          'liveItem': liveItem,
          'heroTag': liveItem.roomId.toString()
        });
        break;

      /// 合集查看
      case 'DYNAMIC_TYPE_UGC_SEASON':
        DynamicArchiveModel ugcSeason =
            item.modules.moduleDynamic.major.ugcSeason;
        int aid = ugcSeason.aid!;
        String bvid = IdUtils.av2bv(aid);
        String cover = ugcSeason.cover!;
        int cid = await SearchHttp.ab2c(bvid: bvid);
        Get.toNamed('/video?bvid=$bvid&cid=$cid',
            arguments: {'pic': cover, 'heroTag': bvid});
        break;

      /// 番剧查看
      case 'DYNAMIC_TYPE_PGC_UNION':
        print('DYNAMIC_TYPE_PGC_UNION 番剧');
        DynamicArchiveModel pgc = item.modules.moduleDynamic.major.pgc;
        if (pgc.epid != null) {
          RoutePush.bangumiPush(null, pgc.epid);
        }
        break;
    }
  }

  Future<Map<String, dynamic>> _loadHeaderPart(
      Future<dynamic> Function() loader) async {
    try {
      return Map<String, dynamic>.from(await loader() as Map);
    } catch (_) {
      return {'status': false, 'msg': '请求或数据解析失败'};
    }
  }

  Future queryFollowUp(
      {type = 'init',
      Future<dynamic> Function()? portalLoader,
      Future<dynamic> Function()? frequentLoader,
      Future<dynamic> Function()? liveLoader}) async {
    final requestVersion = ++_upRequestVersion;
    final account = GStrorage.userInfo.get('userInfoCache')?.mid;
    if (!userLogin.value || account == null) {
      headerError.value = '登录后查看最常访问与关注直播';
      upData.value = FollowUpModel();
      return {'status': false, 'msg': '账号未登录', 'code': -101};
    }
    // 独立请求，旧 portal 失败不能阻止排序和直播接口执行。
    final results = await Future.wait([
      _loadHeaderPart(portalLoader ?? DynamicsHttp.followUp),
      _loadHeaderPart(frequentLoader ??
          () => FollowHttp.followings(
              vmid: account, pn: 1, ps: 20, orderType: 'attention')),
      _loadHeaderPart(
          liveLoader ?? () => LiveHttp.liveFollowing(pn: 1, ps: 20)),
    ]);
    if (isClosed ||
        requestVersion != _upRequestVersion ||
        account != GStrorage.userInfo.get('userInfoCache')?.mid) {
      return {'status': false, 'msg': '账号或请求已变化，请刷新'};
    }
    final portal = results[0];
    final frequent = results[1];
    final live = results[2];
    final data = portal['status'] == true && portal['data'] is FollowUpModel
        ? portal['data'] as FollowUpModel
        : FollowUpModel();
    data.myInfo ??= MyInfo(mid: account);
    final errors = <String>[];
    if (frequent['status'] == true && frequent['data'] is FollowDataModel) {
      data.applyFrequentUsers(
          (frequent['data'] as FollowDataModel).list ?? <FollowItemModel>[]);
    } else {
      data.frequentFailed = true;
      errors.add('最常访问加载失败');
    }
    if (live['status'] == true && live['data'] is LiveFollowingModel) {
      data.liveList = [
        for (final user in (live['data'] as LiveFollowingModel).list ??
            <LiveFollowingItemModel>[])
          if (user.liveStatus == 1 && user.uid != null && user.roomId != null)
            LiveUserItem(
                mid: user.uid,
                roomId: user.roomId,
                uname: user.uname,
                face: user.face,
                title: user.title),
      ];
    } else {
      errors.add('关注直播加载失败');
    }
    if (portal['status'] != true && !data.frequentLoaded) {
      errors.add('关注头像加载失败');
    }
    headerError.value = errors.join('；');
    upData.value = data;
    return {'status': true, 'data': data};
  }

  onSelectUp(mid) async {
    dynamicsType.value = DynamicsType.values[0];
    dynamicsList.value = <DynamicItemModel>[];
    page = 1;
    queryFollowDynamic();
  }

  onRefresh() async {
    page = 1;
    await queryFollowUp();
    await queryFollowDynamic();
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

  // 重置搜索
  void resetSearch() {
    mid.value = -1;
    dynamicsType.value = DynamicsType.values[0];
    initialValue.value = 0;
    SmartDialog.showToast('还原默认加载');
    dynamicsList.value = <DynamicItemModel>[];
    queryFollowDynamic();
  }

  // 点击up主
  void onTapUp(data) {
    mid.value = data.mid;
    upInfo.value = data;
    onSelectUp(data.mid);
  }
}
