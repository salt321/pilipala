import 'dart:async';
import 'dart:developer' show log;
import 'dart:io';

import 'package:flutter/cupertino.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';
import 'package:hive/hive.dart';
import 'package:pilipala/http/black.dart';
import 'package:pilipala/http/video.dart';
import 'package:pilipala/models/home/rcmd/result.dart';
import 'package:pilipala/models/model_rec_video_item.dart';
import 'package:pilipala/utils/storage.dart';

import 'feed_cache.dart';

class RcmdController extends GetxController {
  final ScrollController scrollController = ScrollController();
  int _currentPage = 0;
  // RxList<RecVideoItemAppModel> appVideoList = <RecVideoItemAppModel>[].obs;
  // RxList<RecVideoItemModel> webVideoList = <RecVideoItemModel>[].obs;
  bool isLoadingMore = true;
  OverlayEntry? popupDialog;
  Box setting = GStrorage.setting;
  RxInt crossAxisCount = 2.obs;
  static const desktopColumnsKey = 'desktop.recommend.columns.v1';
  final RxInt desktopColumns = 4.obs;
  final RxBool savingDesktopColumns = false.obs;

  /// Keep the preference when a narrow window temporarily needs fewer cards.
  static int resolveDesktopColumns(int preferred, double width,
      {double textScale = 1, double spacing = 10}) {
    final minimumWidth = 220 * textScale.clamp(1.0, 3.0);
    final capacity = ((width + spacing) / (minimumWidth + spacing)).floor();
    return preferred.clamp(1, 8).clamp(1, capacity.clamp(1, 8));
  }

  Future<void> setDesktopColumns(int count) async {
    if (savingDesktopColumns.value) return;
    savingDesktopColumns.value = true;
    try {
      final value = count.clamp(1, 8);
      await setting.put(desktopColumnsKey, value);
      if (!isClosed) desktopColumns.value = value;
    } catch (_) {
      SmartDialog.showToast('每行视频数量保存失败，请重试');
    } finally {
      if (!isClosed) savingDesktopColumns.value = false;
    }
  }

  late bool enableSaveLastData;
  late String defaultRcmdType = 'web';
  late RxList<dynamic> videoList;

  @override
  void onInit() {
    super.onInit();
    final savedColumns = setting.get(desktopColumnsKey, defaultValue: 4);
    desktopColumns.value = savedColumns is int ? savedColumns.clamp(1, 8) : 4;
    crossAxisCount.value =
        setting.get(SettingBoxKey.customRows, defaultValue: 2);
    enableSaveLastData =
        setting.get(SettingBoxKey.enableSaveLastData, defaultValue: false);
    defaultRcmdType =
        setting.get(SettingBoxKey.defaultRcmdType, defaultValue: 'web');
    if (defaultRcmdType == 'web') {
      videoList = <RecVideoItemModel>[].obs;
    } else {
      videoList = <RecVideoItemAppModel>[].obs;
    }
  }

  int _generation = 0;
  bool _loading = false;
  bool showingCache = false;
  int? _owner;

  Future queryRcmdFeed(type,
      {Future<bool> Function(List<dynamic>)? prepareCovers}) async {
    final account = BlackHttp.account;
    if (_owner != account) {
      _owner = account;
      showingCache = false;
      videoList.clear();
      _currentPage = 0;
      type = 'init';
    }
    final paging = type == 'onLoad';
    if (paging && _loading) return;
    final generation = ++_generation;
    _loading = true;
    if (type == 'init' && videoList.isEmpty) {
      final cached = FeedCache.read(defaultRcmdType);
      if (cached.isNotEmpty) {
        showingCache = true;
        videoList.value = cached;
        _currentPage = 1;
      }
    }
    final page = paging ? _currentPage : 0;
    try {
      // Only the automatic refresh can wait. A cache miss, user refresh or
      // pagination must not depend on a frame that might need its response.
      if (Platform.isAndroid &&
          type == 'init' &&
          showingCache &&
          !WidgetsBinding.instance.firstFrameRasterized) {
        await WidgetsBinding.instance.waitUntilFirstFrameRasterized;
        if (isClosed ||
            generation != _generation ||
            account != BlackHttp.account) {
          if (!isClosed && generation == _generation) videoList.clear();
          return {'status': false, 'msg': '推荐请求已失效'};
        }
      }
      final Map<String, dynamic> res = defaultRcmdType == 'web'
          ? await VideoHttp.rcmdVideoList(freshIdx: page, ps: 20)
          : await VideoHttp.rcmdVideoListApp(
              loginStatus: defaultRcmdType != 'notLogin', freshIdx: page);
      if (isClosed ||
          generation != _generation ||
          account != BlackHttp.account) {
        if (!isClosed && generation == _generation) videoList.clear();
        return {'status': false, 'msg': '推荐请求已失效'};
      }
      if (res['status'] == true && (res['data'] as List).isNotEmpty) {
        final List items = res['data'];
        if (paging) {
          videoList.addAll(items);
        } else {
          unawaited(FeedCache.save(defaultRcmdType, account, items));
          if (type == 'init' &&
              showingCache &&
              prepareCovers != null &&
              videoList.isNotEmpty) {
            // Paging and explicit refresh can supersede the background swap.
            unawaited(
                _publishWhenReady(items, generation, account, prepareCovers));
            return res;
          }
          showingCache = false;
          if (type == 'onRefresh' && enableSaveLastData) {
            videoList.insertAll(0, items);
          } else {
            videoList.value = items;
          }
        }
        _currentPage = page + 1;
        if (items.length > 1 && videoList.length < 10) {
          _loading = false;
          unawaited(queryRcmdFeed('onLoad'));
        }
      } else if (res['status'] == true) {
        return {'status': false, 'msg': '暂无推荐视频，请刷新重试'};
      }
      return res;
    } catch (_) {
      return {'status': false, 'msg': '推荐加载失败，请刷新重试'};
    } finally {
      if (generation == _generation) {
        _loading = false;
        isLoadingMore = false;
      }
    }
  }

  Future<void> _publishWhenReady(List<dynamic> items, int generation,
      int account, Future<bool> Function(List<dynamic>) prepare) async {
    try {
      if (!await prepare(items) ||
          isClosed ||
          generation != _generation ||
          !showingCache ||
          account != BlackHttp.account) {
        return;
      }
      showingCache = false;
      videoList.value = items;
      _currentPage = 1;
      if (items.length > 1 && items.length < 10) {
        unawaited(queryRcmdFeed('onLoad'));
      }
    } catch (_) {
      log('Recommendation cover preparation failed; retaining current feed');
    }
  }

  // 下拉刷新
  Future onRefresh() async {
    isLoadingMore = true;
    return await queryRcmdFeed('onRefresh');
  }

  // 上拉加载
  Future onLoad() async {
    queryRcmdFeed('onLoad');
  }

  // 返回顶部
  void animateToTop() async {
    if (scrollController.offset >=
        MediaQuery.of(Get.context!).size.height * 5) {
      scrollController.jumpTo(0);
    } else {
      await scrollController.animateTo(0,
          duration: const Duration(milliseconds: 500), curve: Curves.easeInOut);
    }
  }

  void blockUserCb(mid) {
    videoList.removeWhere((e) => e.owner.mid == mid);
    videoList.refresh();
    SmartDialog.showToast('已移除相关视频');
  }
}
