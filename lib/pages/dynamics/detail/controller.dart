import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:hive/hive.dart';
import 'package:pilipala/http/html.dart';
import 'package:pilipala/http/black.dart';
import 'package:pilipala/http/reply.dart';
import 'package:pilipala/models/common/reply_sort_type.dart';
import 'package:pilipala/models/video/reply/item.dart';
import 'package:pilipala/utils/feed_back.dart';
import 'package:pilipala/utils/storage.dart';

class DynamicDetailController extends GetxController {
  DynamicDetailController(this.oid, this.type);
  int? oid;
  int? type;
  dynamic item;
  int? floor;
  int currentPage = 0;
  bool isLoadingMore = false;
  RxString noMore = ''.obs;
  RxList<ReplyItemModel> replyList = <ReplyItemModel>[].obs;
  RxInt acount = 0.obs;
  final ScrollController scrollController = ScrollController();

  ReplySortType _sortType = ReplySortType.time;
  RxString sortTypeTitle = ReplySortType.time.titles.obs;
  RxString sortTypeLabel = ReplySortType.time.labels.obs;
  Box setting = GStrorage.setting;
  RxInt replyReqCode = 200.obs;
  Future? _pendingReplies;
  final RxString loadMoreError = ''.obs;
  final RxBool loadingNextPage = false.obs;
  bool _hasMore = true;
  bool _refreshFailed = false;

  bool get canLoadMore =>
      currentPage > 0 &&
      _hasMore &&
      !_refreshFailed &&
      !isLoadingMore &&
      loadMoreError.value.isEmpty;

  Future retryLoadMore() => queryReplyList(reqType: 'onLoad', retry: true);

  @override
  void onInit() {
    super.onInit();
    final arguments = Get.arguments is Map ? Get.arguments as Map : null;
    item = arguments?['item'];
    floor = arguments?['floor'];
    if (floor == 1) {
      acount.value = int.tryParse(
            item?.modules?.moduleStat?.comment?.count?.toString() ?? '0',
          ) ??
          0;
    }
    int deaultReplySortIndex =
        setting.get(SettingBoxKey.replySortType, defaultValue: 0);
    if (deaultReplySortIndex == 2) {
      setting.put(SettingBoxKey.replySortType, 0);
      deaultReplySortIndex = 0;
    }
    _sortType = ReplySortType.values[deaultReplySortIndex];
    sortTypeTitle.value = _sortType.titles;
    sortTypeLabel.value = _sortType.labels;
  }

  Future queryReplyList({reqType = 'init', bool retry = false}) {
    if (_pendingReplies != null) return _pendingReplies!;
    if (reqType == 'onLoad' &&
        (currentPage == 0 ||
            !_hasMore ||
            _refreshFailed ||
            (!retry && loadMoreError.value.isNotEmpty))) {
      return Future.value({'status': false, 'msg': '当前不可自动加载下一页'});
    }
    return _pendingReplies ??= _requestReplies(reqType: reqType)
        .whenComplete(() => _pendingReplies = null);
  }

  Future _requestReplies({required String reqType}) async {
    if ((oid ?? 0) <= 0 || type == null) {
      isLoadingMore = false;
      return <String, dynamic>{
        'status': false,
        'code': -1,
        'msg': '该动态没有可用的评论标识',
      };
    }
    final account = BlackHttp.account;
    final nextPage = reqType == 'init' ? 1 : currentPage + 1;
    isLoadingMore = true;
    if (reqType == 'onLoad') {
      loadMoreError.value = '';
      loadingNextPage.value = true;
    }
    try {
      var res = await ReplyHttp.replyList(
        oid: oid!,
        pageNum: nextPage,
        type: type!,
        sort: _sortType.index,
      );
      if (isClosed || account != BlackHttp.account) {
        return {'status': false, 'msg': '页面或账号已变化，请重新打开详情'};
      }
      if (res['status']) {
        List<ReplyItemModel> replies = res['data'].replies;
        final hasMore = replies.length >= 20;
        acount.value = res['data'].page.acount;
        if (replies.isNotEmpty) {
          noMore.value = '上拉加载更多';
          if (replies.length < 20) {
            noMore.value = '没有更多了';
          }
        } else {
          noMore.value = reqType == 'init' ? '还没有评论' : '没有更多了';
        }
        if (reqType == 'init') {
          // 添加置顶回复
          if (res['data'].upper.top != null) {
            bool flag = res['data']
                .topReplies
                .any((reply) => reply.rpid == res['data'].upper.top.rpid);
            if (!flag) {
              replies.insert(0, res['data'].upper.top);
            }
          }
          replies.insertAll(0, res['data'].topReplies);
          replyList.value = replies;
        } else {
          final ids =
              replyList.map((reply) => reply.rpid).whereType<int>().toSet();
          replyList.addAll(replies
              .where((reply) => reply.rpid == null || ids.add(reply.rpid!)));
        }
        currentPage = nextPage;
        _hasMore = hasMore;
        _refreshFailed = false;
        loadMoreError.value = '';
      } else if (reqType == 'onLoad') {
        loadMoreError.value = res['msg']?.toString() ?? '评论分页加载失败，请重试';
      } else {
        _refreshFailed = true;
        loadMoreError.value = '';
      }
      replyReqCode.value = (res['code'] as num?)?.toInt() ?? -1;
      return res;
    } catch (error) {
      debugPrint('Dynamic replies failed: ${error.runtimeType}');
      if (!isClosed && account == BlackHttp.account) {
        if (reqType == 'onLoad') {
          loadMoreError.value = '评论数据处理失败，请重试';
        } else {
          _refreshFailed = true;
          loadMoreError.value = '';
        }
      }
      return {
        'status': false,
        'code': -1,
        'failure_kind': 'processing',
        'msg': '评论数据处理失败，请重试'
      };
    } finally {
      isLoadingMore = false;
      loadingNextPage.value = false;
    }
  }

  // 排序搜索评论
  queryBySort() {
    if (_pendingReplies != null) return _pendingReplies;
    feedBack();
    switch (_sortType) {
      case ReplySortType.time:
        _sortType = ReplySortType.like;
        break;
      case ReplySortType.like:
        _sortType = ReplySortType.time;
        break;
    }
    sortTypeTitle.value = _sortType.titles;
    sortTypeLabel.value = _sortType.labels;
    return queryReplyList(reqType: 'init');
  }

  // 根据jumpUrl获取动态html
  reqHtmlByOpusId(int id) async {
    var res = await HtmlHttp.reqHtml(id, 'opus');
    oid = res['commentId'];
  }
}
