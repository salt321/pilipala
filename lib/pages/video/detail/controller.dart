import 'dart:async';
import 'dart:io';
import 'package:floating/floating.dart';
import 'package:flutter/material.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';
import 'package:hive/hive.dart';
import 'package:ns_danmaku/ns_danmaku.dart';
import 'package:pilipala/http/constants.dart';
import 'package:pilipala/http/user.dart';
import 'package:pilipala/http/search.dart';
import 'package:pilipala/http/video.dart';
import 'package:pilipala/models/common/reply_type.dart';
import 'package:pilipala/models/common/search_type.dart';
import 'package:pilipala/models/offline_media.dart';
import 'package:pilipala/models/offline_playlist.dart';
import 'package:pilipala/models/offline_playback_queue.dart';
import 'package:pilipala/models/video/later.dart';
import 'package:pilipala/models/video/play/quality.dart';
import 'package:pilipala/models/video/play/url.dart';
import 'package:pilipala/models/video/reply/item.dart';
import 'package:pilipala/pages/video/detail/reply_reply/index.dart';
import 'package:pilipala/plugin/pl_player/index.dart';
import 'package:pilipala/utils/storage.dart';
import 'package:pilipala/services/playlist_progress.dart';
import 'package:pilipala/services/playback_session.dart';
import 'package:pilipala/services/shutdown_timer_service.dart';
import 'package:pilipala/pages/bangumi/introduction/controller.dart';
import 'package:pilipala/common/widgets/offline_download_options.dart';
import 'package:pilipala/services/offline_cache_service.dart';
import 'package:pilipala/services/offline_playlist_service.dart';
import 'package:pilipala/utils/utils.dart';
import 'package:pilipala/utils/video_utils.dart';
import 'package:screen_brightness/screen_brightness.dart';

import '../../../models/video/subTitile/content.dart';
import '../../../http/danmaku.dart';
import '../../../plugin/pl_player/models/bottom_control_type.dart';
import '../../../plugin/pl_player/models/play_repeat.dart';
import '../../../utils/id_utils.dart';
import 'introduction/controller.dart';
import 'reply/controller.dart';
import 'widgets/header_control.dart';
import 'widgets/watch_later_list.dart';

class VideoDetailController extends GetxController
    with GetSingleTickerProviderStateMixin {
  final Map routeArguments = Map.of(Get.arguments as Map);
  final Map<String, String> routeParameters = {
    for (final entry in Get.parameters.entries)
      if (entry.value != null) entry.key: entry.value!,
  };
  bool pageAttached = true;

  void attachPlaybackSession() {
    pageAttached = true;
    if (!identical(PlPlayerController.activePlayer, plPlayerController)) {
      plPlayerController = PlPlayerController();
      headerControl = HeaderControl(
        controller: plPlayerController,
        videoDetailCtr: this,
        floating: floating,
        bvid: bvid,
        videoType: videoType,
      );
    }
    PlaybackSession.instance.attach(PlaybackLease(
      id: heroTag,
      player: plPlayerController,
      title: () => isOffline
          ? offlineCurrentItem.value?.title ?? '播放列表'
          : Get.find<VideoIntroController>(tag: heroTag)
                  .videoDetail
                  .value
                  .title ??
              '视频播放',
      resume: () {
        if (pageAttached) {
          // Reuse the route underneath a creator/profile page, not a duplicate.
          Get.until((route) =>
              route.settings.arguments is Map &&
              (route.settings.arguments as Map)['heroTag'] == heroTag);
        } else {
          Get.toNamed('/video',
              parameters: {
                ...routeParameters,
                'bvid': bvid,
                'cid': cid.value.toString(),
              },
              arguments: routeArguments);
        }
      },
      release: releasePlaybackSession,
      completed: handlePlaybackCompleted,
      skip: skipPlayback,
      canSkip: canSkipPlayback,
    ));
  }

  void releasePlaybackSession() {
    if (pageAttached) return;
    Get.delete<VideoIntroController>(tag: heroTag, force: true);
    if (Get.isRegistered<BangumiIntroController>(tag: heroTag)) {
      Get.delete<BangumiIntroController>(tag: heroTag, force: true);
    }
    Get.delete<VideoDetailController>(tag: heroTag, force: true);
  }

  bool canSkipPlayback(int offset) {
    if (isClosed || queueBusy.value) return false;
    if (isOffline) {
      queueRevision.value;
      if (_offlineSwitching || offlineItems.length < 2) return false;
      return (offset < 0
              ? offlineQueue.peekPrevious()
              : offlineQueue.peekNext()) !=
          null;
    }
    int count;
    int current;
    if (lockMediaPlaylist.value) {
      count = mediaList.length;
      current = activePlaylistIndex.value;
    } else if (videoType == SearchType.media_bangumi) {
      final episodes = Get.find<BangumiIntroController>(tag: heroTag)
              .bangumiDetail
              .value
              .episodes ??
          [];
      count = episodes.length;
      current = episodes.indexWhere((item) => item.cid == cid.value);
    } else {
      final detail =
          Get.find<VideoIntroController>(tag: heroTag).videoDetail.value;
      if (detail.ugcSeason != null) {
        final episodes = detail.ugcSeason!.sections
                ?.expand((section) => section.episodes ?? [])
                .toList() ??
            [];
        count = episodes.length;
        current = episodes.indexWhere((item) => item.cid == cid.value);
      } else {
        final pages = detail.pages ?? [];
        count = pages.length;
        current = pages.indexWhere((item) => item.cid == cid.value);
      }
    }
    if (count < 2) return false;
    final target = current < 0 ? 0 : current + offset;
    return (target >= 0 && target < count) ||
        plPlayerController.playRepeat == PlayRepeat.listCycle;
  }

  Future<void> skipPlayback(int offset) async {
    if (!canSkipPlayback(offset)) return;
    if (isOffline) {
      await playOfflineAdjacent(offset);
    } else if (lockMediaPlaylist.value || videoType == SearchType.video) {
      await Get.find<VideoIntroController>(tag: heroTag).playAdjacent(offset);
    } else if (videoType == SearchType.media_bangumi) {
      await Get.find<BangumiIntroController>(tag: heroTag).playAdjacent(offset);
    }
  }

  Future<void> handlePlaybackCompleted() async {
    ShutdownTimerService().handleWaitingFinished();
    if (setting.get(SettingBoxKey.enableAutoExit, defaultValue: false)) {
      await plPlayerController.triggerFullScreen(status: false);
    }
    if (isOffline) {
      await playOfflineAdjacent(1, automatic: true);
    } else if (shouldAutoAdvance) {
      if (lockMediaPlaylist.value || videoType == SearchType.video) {
        await Get.find<VideoIntroController>(tag: heroTag).nextPlay();
      } else if (videoType == SearchType.media_bangumi) {
        await Get.find<BangumiIntroController>(tag: heroTag).nextPlay();
      }
    }
    if (!isOffline && plPlayerController.playRepeat == PlayRepeat.singleCycle) {
      await plPlayerController.seekTo(Duration.zero);
      plPlayerController.play();
    }
  }

  /// 路由传参
  String bvid = Get.parameters['bvid']!;
  RxInt cid = int.parse(Get.parameters['cid']!).obs;
  RxInt danmakuCid = 0.obs;
  String heroTag = Get.arguments['heroTag'];
  // 视频详情
  Map videoItem = {};
  // 视频类型 默认投稿视频
  SearchType videoType = Get.arguments['videoType'] ?? SearchType.video;
  // 页面来源 稍后再看 收藏夹
  RxString sourceType = 'normal'.obs;
  final Rxn<OfflineMediaItem> offlineCurrentItem = Rxn<OfflineMediaItem>();
  final List<OfflineMediaItem> offlineItems = [];
  int offlineCurrentIndex = 0;
  String? offlinePlaylistId;
  final queueExpanded = true.obs;
  late OfflinePlaybackQueue offlineQueue;
  bool _offlineSwitching = false;
  final RxInt queueRevision = 0.obs;
  final RxBool queueBusy = false.obs;

  Future<void> setPlaylistMode(OfflinePlayMode mode) async {
    if (!isOffline ||
        queueBusy.value ||
        _offlineSwitching ||
        offlineQueue.mode == mode) {
      return;
    }
    final wasPlaying = plPlayerController.playerStatus.playing;
    queueBusy.value = true;
    try {
      if (offlinePlaylistId != null) {
        await OfflinePlaylistService.instance
            .update(id: offlinePlaylistId!, playMode: mode);
      }
      if (isClosed) return;
      offlineQueue.changeMode(mode);
      queueRevision.value++;
    } catch (_) {
      SmartDialog.showToast('播放顺序保存失败，已保留原设置，请重试');
    } finally {
      if (!isClosed) {
        queueBusy.value = false;
        // Completion while persistence held the queue lock was deferred.
        if (wasPlaying &&
            plPlayerController.playerStatus.completed &&
            PlaybackSession.instance.owns(heroTag)) {
          unawaited(handlePlaybackCompleted().catchError((Object _) {
            SmartDialog.showToast('自动续播失败，请重试下一首');
          }));
        }
      }
    }
  }

  void reshufflePlaylist() {
    if (!isOffline || isClosed) {
      SmartDialog.showToast('当前播放队列不可用，请重新打开播放列表');
      return;
    }
    if (queueBusy.value || _offlineSwitching) {
      SmartDialog.showToast('正在切换或更新队列，请稍后重试');
      return;
    }
    if (offlineQueue.mode != OfflinePlayMode.shuffle) {
      SmartDialog.showToast('请先切换到随机播放模式');
      return;
    }
    if (offlineQueue.reshuffleUpcoming()) {
      queueRevision.value++;
      SmartDialog.showToast('已重新随机排列待播视频');
    } else {
      SmartDialog.showToast('可重新排列的待播视频不足两个');
    }
  }

  int? _queuePageCursor;
  int? _queueLoadedCount;
  bool _queueExhausted = false;

  bool get hasMoreQueueItems {
    final count = routeArguments['count'];
    return sourceType.value == 'fav' &&
        !_queueExhausted &&
        count is int &&
        (_queueLoadedCount ?? mediaList.length) < count;
  }

  void _rememberQueuePage() {
    if (_queueLoadedCount == null && mediaList.isNotEmpty) {
      _queueLoadedCount = mediaList.length;
      _queuePageCursor = mediaList.last.id;
    }
  }

  Future<void> loadMoreQueue() async {
    if (queueBusy.value || !hasMoreQueueItems) return;
    _rememberQueuePage();
    queueBusy.value = true;
    try {
      final result = await UserHttp.getMediaList(
          type: 3,
          bizId: routeArguments['mediaId'],
          ps: 20,
          oid: _queuePageCursor);
      if (isClosed) return;
      if (result['status'] != true) throw StateError('Queue page unavailable');
      final page = (result['data'] as List).cast<MediaVideoItemModel>();
      if (page.isEmpty) {
        _queueExhausted = true;
      } else {
        _queuePageCursor = page.last.id;
        _queueLoadedCount = (_queueLoadedCount ?? 0) + page.length;
        final known = mediaList.map((item) => item.bvid).toSet();
        mediaList.addAll(page.where((item) => known.add(item.bvid)));
      }
      queueRevision.value++;
    } catch (_) {
      SmartDialog.showToast('队列加载失败，已保留现有内容，请重试');
    } finally {
      queueBusy.value = false;
    }
  }

  int get queueLength => isOffline ? offlineItems.length : mediaList.length;
  int get queueCurrentIndex =>
      isOffline ? offlineCurrentIndex : activePlaylistIndex.value;

  int _displayOrderRevision = -1;
  ({List<int> indices, int currentPosition})? _displayOrder;

  ({List<int> indices, int currentPosition}) get queueDisplayOrder {
    if (!isOffline) {
      return (
        indices: List.generate(queueLength, (i) => i),
        currentPosition: queueCurrentIndex
      );
    }
    final revision = queueRevision.value;
    // Progress and source-status rebuilds must not copy a large queue again.
    if (_displayOrder == null || _displayOrderRevision != revision) {
      _displayOrder = offlineQueue.playOrder;
      _displayOrderRevision = revision;
    }
    return _displayOrder!;
  }

  void editQueue(List<int> oldIndexes) {
    if (_offlineSwitching || queueBusy.value) return;
    if (!isOffline) _rememberQueuePage();
    final current = queueCurrentIndex;
    if (!oldIndexes.contains(current) ||
        oldIndexes.toSet().length != oldIndexes.length ||
        oldIndexes.any((i) => i < 0 || i >= queueLength)) {
      SmartDialog.showToast('队列变更无效，不能移除正在播放的视频');
      return;
    }
    if (isOffline) {
      offlineQueue.remap(oldIndexes);
      final reordered = oldIndexes.map((i) => offlineItems[i]).toList();
      offlineItems
        ..clear()
        ..addAll(reordered);
      offlineCurrentIndex = oldIndexes.indexOf(current);
    } else {
      mediaList.assignAll(oldIndexes.map((i) => mediaList[i]).toList());
    }
    activePlaylistIndex.value = oldIndexes.indexOf(current);
    queueRevision.value++;
  }

  Future<void> reorderPlaybackQueue(List<int> order, int revision,
      {required int currentPosition, required bool save}) async {
    if (!isOffline ||
        _offlineSwitching ||
        queueBusy.value ||
        revision != queueRevision.value) {
      SmartDialog.showToast('播放队列已变化，请重新调整');
      return;
    }
    final before = queueDisplayOrder;
    final occurrences = <int, int>{};
    for (final index in before.indices) {
      occurrences[index] = (occurrences[index] ?? 0) + 1;
    }
    for (final index in order) {
      occurrences[index] = (occurrences[index] ?? 0) - 1;
    }
    if (order.length != before.indices.length ||
        occurrences.values.any((count) => count != 0) ||
        currentPosition < 0 ||
        currentPosition >= order.length ||
        order[currentPosition] != offlineQueue.current ||
        order.any((i) => i < 0 || i >= offlineItems.length)) {
      SmartDialog.showToast('队列变更无效，请重新调整');
      return;
    }
    queueBusy.value = true;
    final wasPlaying = plPlayerController.playerStatus.playing;
    try {
      // Shuffle order is always session-only, even if another caller requests saving.
      if (save &&
          offlineQueue.mode != OfflinePlayMode.shuffle &&
          offlinePlaylistId != null) {
        final service = OfflinePlaylistService.instance;
        final lists = await service.listPlaylists();
        if (isClosed) return;
        final list = lists.firstWhere((list) => list.id == offlinePlaylistId);
        final existing = list.cacheKeys.toSet();
        final keys = <String>{
          for (final index in order)
            if (existing.contains(offlineItems[index].cacheKey))
              offlineItems[index].cacheKey,
          ...list.cacheKeys,
        };
        await service.update(id: list.id, cacheKeys: keys);
        if (isClosed) return;
      }
      offlineQueue.setPlayOrder(order, currentPosition);
      queueRevision.value++;
    } catch (_) {
      SmartDialog.showToast('顺序更新失败，请重试');
    } finally {
      if (!isClosed) {
        queueBusy.value = false;
        if (wasPlaying &&
            plPlayerController.playerStatus.completed &&
            PlaybackSession.instance.owns(heroTag)) {
          unawaited(handlePlaybackCompleted().catchError((Object _) {
            SmartDialog.showToast('自动续播失败，请重试下一首');
          }));
        }
      }
    }
  }

  void queuePlayNext(int index) {
    if (_offlineSwitching ||
        queueBusy.value ||
        index < 0 ||
        index >= queueLength ||
        index == queueCurrentIndex) {
      return;
    }
    final current = queueCurrentIndex;
    final order = List<int>.generate(queueLength, (i) => i)..remove(index);
    order.insert(order.indexOf(current) + 1, index);
    editQueue(order);
    if (isOffline) {
      offlineQueue.playNext(offlineCurrentIndex + 1);
      queueRevision.value++;
    } else {
      lockMediaPlaylist.value = true;
    }
  }

  Future<void> playQueueItem(int index) async {
    if (index == queueCurrentIndex) return;
    if (_offlineSwitching ||
        queueBusy.value ||
        index < 0 ||
        index >= queueLength) {
      return;
    }
    if (isOffline) {
      await _switchOfflineItem(index, () => offlineQueue.select(index));
      return;
    }
    queueBusy.value = true;
    try {
      final item = mediaList[index];
      final nextCid = await SearchHttp.ab2c(aid: item.id, bvid: item.bvid!);
      if (isClosed) return;
      if (nextCid <= 0) throw StateError('Video part unavailable');
      await changeMediaList(
          item.bvid!, nextCid, item.id, item.cover ?? '', index);
    } catch (_) {
      SmartDialog.showToast('无法切换队列视频，请检查网络或视频权限后重试');
    } finally {
      queueBusy.value = false;
    }
  }

  bool get isOffline => sourceType.value == 'offline';

  Future<void> removeOfflineQueueItem(int index,
      {required bool deleteCache}) async {
    if (!isOffline ||
        queueBusy.value ||
        _offlineSwitching ||
        index < 0 ||
        index >= offlineItems.length) {
      return;
    }
    final item = offlineItems[index];
    var saved = false;
    queueBusy.value = true;
    try {
      if (index == offlineCurrentIndex) {
        if (offlineItems.length > 1) {
          final candidate = offlineQueue.peekNext() ??
              offlineQueue.peekPrevious() ??
              (index == 0 ? 1 : 0);
          final next = candidate == index ? (index == 0 ? 1 : 0) : candidate;
          if (!await _switchOfflineItem(
              next, () => offlineQueue.select(next))) {
            return;
          }
          queueBusy.value = true;
        } else {
          await plPlayerController.videoPlayerController?.stop();
        }
      }
      if (isClosed) return;
      if (offlinePlaylistId != null) {
        await OfflinePlaylistService.instance
            .removeItem(offlinePlaylistId!, item.cacheKey);
      }
      saved = true;
      if (offlineItems.length == 1) {
        offlineCurrentItem.value = null;
        offlineItems.clear();
        if (PlaybackSession.instance.owns(heroTag)) {
          await PlaybackSession.instance.close();
        }
        Get.back();
      } else {
        final indexes = List.generate(offlineItems.length, (i) => i)
          ..remove(index);
        offlineQueue.remap(indexes);
        offlineItems.removeAt(index);
        offlineCurrentIndex = offlineQueue.current;
        activePlaylistIndex.value = offlineCurrentIndex;
        queueRevision.value++;
      }
      if (deleteCache) await OfflineCacheService.instance.delete(item.cacheKey);
    } catch (_) {
      SmartDialog.showToast(
          saved ? '项目已移除，但缓存删除失败，请在离线缓存中重试' : '移除未保存，项目仍保留，请重试');
    } finally {
      if (!isClosed) queueBusy.value = false;
    }
  }

  // Queue origin and actual media source are independent: mixed queues stream
  // items whose cache files are missing.
  final RxBool playingLocalFile = false.obs;

  Future<void> cacheCurrentQueueVideo() async {
    final item = offlineCurrentItem.value;
    if (item == null || playingLocalFile.value || !offlineSourceReady.value) {
      return;
    }
    final context = Get.context;
    if (context == null) return;
    await showOfflineDownloadOptions(context, item,
        preferredQuality: currentVideoQa.code);
  }

  /// tabs相关配置
  late TabController tabCtr;
  RxList<String> tabs = <String>['简介', '评论'].obs;

  // 请求返回的视频信息
  late PlayUrlModel data;
  // 请求状态
  RxBool isLoading = false.obs;

  /// 播放器配置 画质 音质 解码格式
  late VideoQuality currentVideoQa;
  AudioQuality? currentAudioQa;
  VideoDecodeFormats? currentDecodeFormats;
  // 是否开始自动播放 存在多p的情况下，第二p需要为true
  RxBool autoPlay = true.obs;
  // 视频资源是否有效
  RxBool isEffective = true.obs;
  // 封面图的展示
  RxBool isShowCover = true.obs;
  // 硬解
  RxBool enableHA = false.obs;

  /// 本地存储
  Box userInfoCache = GStrorage.userInfo;
  Box localCache = GStrorage.localCache;
  Box setting = GStrorage.setting;

  RxInt oid = 0.obs;
  // 评论id 请求楼中楼评论使用
  int fRpid = 0;

  ReplyItemModel? firstFloor;
  final scaffoldKey = GlobalKey<ScaffoldState>();
  RxString bgCover = ''.obs;
  RxString cover = ''.obs;
  PlPlayerController plPlayerController = PlPlayerController();

  late VideoItem firstVideo;
  late AudioItem firstAudio;
  late String videoUrl;
  late String audioUrl;
  late Duration defaultST;
  // 亮度
  double? brightness;
  // 默认记录历史记录
  bool enableHeart = true;
  dynamic userInfo;
  late bool isFirstTime = true;
  Floating? floating;
  late PreferredSizeWidget headerControl;

  late bool enableCDN;
  late int? cacheVideoQa;
  late String cacheDecode;
  late int defaultAudioQa;

  PersistentBottomSheetController? replyReplyBottomSheetCtr;
  RxList<SubTitileContentModel> subtitleContents =
      <SubTitileContentModel>[].obs;
  late bool enableRelatedVideo;
  List subtitles = [];
  RxList<BottomControlType> bottomList = [
    BottomControlType.pre,
    BottomControlType.playOrPause,
    BottomControlType.next,
    BottomControlType.time,
    BottomControlType.space,
    BottomControlType.fit,
    BottomControlType.fullscreen,
  ].obs;
  RxDouble sheetHeight = 0.0.obs;
  RxString archiveSourceType = 'dash'.obs;
  RxBool offlineSourceReady = false.obs;
  ScrollController? replyScrollController;
  RxList<MediaVideoItemModel> mediaList = <MediaVideoItemModel>[].obs;
  RxBool isWatchLaterVisible = false.obs;
  RxBool lockMediaPlaylist = false.obs;
  late final RxBool resumePlaylistProgress;
  bool _sessionProgress = false;
  RxString activePlaylistBvid = ''.obs;
  RxInt activePlaylistIndex = 0.obs;
  RxString watchLaterTitle = ''.obs;

  bool get shouldAutoAdvance =>
      plPlayerController.playRepeat != PlayRepeat.singleCycle &&
      (lockMediaPlaylist.value ||
          plPlayerController.playRepeat != PlayRepeat.pause);

  @override
  void onInit() {
    super.onInit();
    PlaylistProgress.initialize();
    final Map argMap = routeArguments;
    _sessionProgress = argMap['playlistResumeProgress'] is bool;
    resumePlaylistProgress = _sessionProgress
        ? (argMap['playlistResumeProgress'] as bool).obs
        : PlaylistProgress.enabled;
    userInfo = userInfoCache.get('userInfoCache');
    if (argMap.containsKey('videoItem')) {
      var args = argMap['videoItem'];
      updateCover(args.pic);
    } else if (argMap.containsKey('pic')) {
      updateCover(argMap['pic']);
    }

    tabCtr = TabController(length: 2, vsync: this);
    autoPlay.value =
        setting.get(SettingBoxKey.autoPlayEnable, defaultValue: true);
    enableHA.value = setting.get(SettingBoxKey.enableHA, defaultValue: false);
    enableRelatedVideo =
        setting.get(SettingBoxKey.enableRelatedVideo, defaultValue: true);
    if (userInfo == null ||
        localCache.get(LocalCacheKey.historyPause) == true) {
      enableHeart = false;
    }
    danmakuCid.value = cid.value;

    ///
    if (Platform.isAndroid) {
      floating = Floating();
    }

    // CDN优化
    enableCDN = setting.get(SettingBoxKey.enableCDN, defaultValue: true);
    // 预设的画质
    cacheVideoQa = setting.get(SettingBoxKey.defaultVideoQa);
    // 预设的解码格式
    cacheDecode = setting.get(SettingBoxKey.defaultDecode,
        defaultValue: VideoDecodeFormats.values.last.code);
    defaultAudioQa = setting.get(SettingBoxKey.defaultAudioQa,
        defaultValue: AudioQuality.hiRes.code);
    oid.value = IdUtils.bv2av(Get.parameters['bvid']!);
    headerControl = HeaderControl(
      controller: plPlayerController,
      videoDetailCtr: this,
      floating: floating,
      bvid: bvid,
      videoType: videoType,
    );

    sourceType.value = argMap['sourceType'] ?? 'normal';
    if (isOffline) {
      offlinePlaylistId = argMap['playlistId'] as String?;
      final dynamic suppliedItems = argMap['offlineItems'];
      if (suppliedItems is List) {
        offlineItems.assignAll(suppliedItems.whereType<OfflineMediaItem>());
      }
      if (offlineItems.isEmpty) {
        throw StateError('离线播放列表为空');
      }
      offlineCurrentIndex =
          (argMap['startIndex'] as int? ?? 0).clamp(0, offlineItems.length - 1);
      offlineCurrentItem.value = offlineItems[offlineCurrentIndex];
      offlineQueue = OfflinePlaybackQueue(
        length: offlineItems.length,
        startIndex: offlineCurrentIndex,
        mode: OfflinePlayMode.fromValue(argMap['offlinePlayMode']),
      );
      watchLaterTitle.value = argMap['playlistTitle'] as String? ?? '离线缓存';
      tabs.assignAll(const ['列表详情', '评论']);
      autoPlay.value = true;
      enableHeart = false;
      lockMediaPlaylist.value = true;
      enableRelatedVideo = false;
    } else {
      getSubtitle();
    }
    activePlaylistBvid.value = bvid;
    isWatchLaterVisible.value =
        sourceType.value == 'watchLater' || sourceType.value == 'fav';
    lockMediaPlaylist.value = isWatchLaterVisible.value;
    if (sourceType.value == 'watchLater') {
      watchLaterTitle.value = '稍后再看';
      fetchMediaList();
    }
    if (sourceType.value == 'fav') {
      watchLaterTitle.value = argMap['favTitle'];
      final suppliedList = argMap['mediaList'];
      if (suppliedList is List<MediaVideoItemModel>) {
        mediaList.assignAll(suppliedList);
        final int? suppliedIndex = argMap['startIndex'] as int?;
        final int currentIndex =
            mediaList.indexWhere((item) => item.bvid == bvid);
        activePlaylistIndex.value = mediaList.isEmpty
            ? 0
            : suppliedIndex?.clamp(0, mediaList.length - 1) ??
                (currentIndex < 0 ? 0 : currentIndex);
      } else {
        queryFavVideoList();
      }
    }
    tabCtr.addListener(onTabChanged);
  }

  showReplyReplyPanel(oid, fRpid, firstFloor, currentReply, loadMore) {
    replyReplyBottomSheetCtr =
        scaffoldKey.currentState?.showBottomSheet((BuildContext context) {
      return VideoReplyReplyPanel(
        oid: oid,
        rpid: fRpid,
        closePanel: () => {
          fRpid = 0,
        },
        firstFloor: firstFloor,
        replyType: ReplyType.video,
        source: 'videoDetail',
        sheetHeight: sheetHeight.value,
        currentReply: currentReply,
        loadMore: loadMore,
      );
    });
    replyReplyBottomSheetCtr?.closed.then((value) {
      fRpid = 0;
    });
  }

  /// 更新画质、音质
  /// TODO 继续进度播放
  updatePlayer() {
    defaultST = plPlayerController.position.value;
    plPlayerController.removeListeners();
    plPlayerController.isBuffering.value = false;
    plPlayerController.buffered.value = Duration.zero;

    if (archiveSourceType.value == 'dash') {
      /// 根据currentVideoQa和currentDecodeFormats 重新设置videoUrl
      List<VideoItem> videoList =
          data.dash!.video!.where((i) => i.id == currentVideoQa.code).toList();
      try {
        firstVideo = videoList.firstWhere(
            (i) => i.codecs!.startsWith(currentDecodeFormats?.code));
      } catch (_) {
        if (currentVideoQa == VideoQuality.dolbyVision) {
          firstVideo = videoList.first;
          currentDecodeFormats =
              VideoDecodeFormatsCode.fromString(videoList.first.codecs!)!;
        } else {
          // 当前格式不可用
          currentDecodeFormats = VideoDecodeFormatsCode.fromString(setting.get(
              SettingBoxKey.defaultDecode,
              defaultValue: VideoDecodeFormats.values.last.code))!;
          firstVideo = videoList.firstWhere(
              (i) => i.codecs!.startsWith(currentDecodeFormats?.code));
        }
      }
      videoUrl = firstVideo.baseUrl!;

      /// 根据currentAudioQa 重新设置audioUrl
      if (currentAudioQa != null) {
        final AudioItem firstAudio = data.dash!.audio!.firstWhere(
          (AudioItem i) => i.id == currentAudioQa!.code,
          orElse: () => data.dash!.audio!.first,
        );
        audioUrl = firstAudio.baseUrl ?? '';
      }
    }

    if (archiveSourceType.value == 'durl') {
      cacheVideoQa = VideoQualityCode.toCode(currentVideoQa);
      queryVideoUrl();
    }
    playerInit();
  }

  Future playerInit({
    video,
    audio,
    seekToTime,
    duration,
    bool? autoplay,
  }) async {
    if (isClosed || !PlaybackSession.instance.owns(heroTag)) return;

    /// 设置/恢复 屏幕亮度
    if (brightness != null) {
      ScreenBrightness().setScreenBrightness(brightness!);
    } else {
      ScreenBrightness().resetScreenBrightness();
    }
    await plPlayerController.setDataSource(
      DataSource(
        videoSource: video ?? videoUrl,
        audioSource: audio ?? audioUrl,
        type: DataSourceType.network,
        httpHeaders: {
          'user-agent':
              'Mozilla/5.0 (Macintosh; Intel Mac OS X 13_3_1) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/16.4 Safari/605.1.15',
          'referer': HttpString.baseUrl
        },
      ),
      // 硬解
      enableHA: enableHA.value,
      seekTo: seekToTime ?? defaultST,
      duration: duration ?? Duration(milliseconds: data.timeLength ?? 0),
      // 宽>高 水平 否则 垂直
      direction: firstVideo.width != null && firstVideo.height != null
          ? ((firstVideo.width! - firstVideo.height!) > 0
              ? 'horizontal'
              : 'vertical')
          : null,
      bvid: bvid,
      cid: cid.value,
      enableHeart: enableHeart,
      isFirstTime: isFirstTime,
      autoplay: autoplay ?? autoPlay.value,
    );

    /// 开启自动全屏时，在player初始化完成后立即传入headerControl
    plPlayerController.headerControl = headerControl;

    plPlayerController.subtitles.value = subtitles;
  }

  // 视频链接
  Future queryVideoUrl({bool? resumeHistoryProgress}) async {
    offlineSourceReady.value = false;
    if (isOffline) return _initializeOfflineSource();
    return _queryOnlineVideoUrl(
        resumeHistoryProgress:
            resumeHistoryProgress ?? resumePlaylistProgress.value);
  }

  Future _queryOnlineVideoUrl({bool resumeHistoryProgress = true}) async {
    var result =
        await VideoHttp.videoUrl(cid: cid.value, bvid: bvid, qn: cacheVideoQa);
    if (isClosed || !PlaybackSession.instance.owns(heroTag)) {
      return {'status': false, 'msg': '播放会话已切换'};
    }
    if (result['status']) {
      data = result['data'];
      if (data.acceptDesc!.isNotEmpty && data.acceptDesc!.contains('试看')) {
        SmartDialog.showToast(
          '该视频为专属视频，仅提供试看',
          displayTime: const Duration(seconds: 3),
        );
        videoUrl = data.durl!.first.url!;
        audioUrl = '';
        defaultST = Duration.zero;
        firstVideo = VideoItem();
        currentVideoQa = VideoQualityCode.fromCode(data.quality ?? 16) ??
            VideoQuality.flunt360;
        offlineSourceReady.value = true;
        if (autoPlay.value) {
          await playerInit();
          isShowCover.value = false;
        }
        return result;
      }
      if (data.durl != null) {
        archiveSourceType.value = 'durl';
        videoUrl = data.durl!.first.url!;
        audioUrl = '';
        defaultST = Duration(
            milliseconds: PlaylistProgress.resolve(
                bvid: bvid,
                cid: cid.value,
                durationMs: data.timeLength ?? 0,
                serverMs:
                    data.lastPlayCid == cid.value ? data.lastPlayTime ?? 0 : 0,
                inherit: resumeHistoryProgress));
        firstVideo = VideoItem();
        currentVideoQa = VideoQualityCode.fromCode(data.quality!)!;
        offlineSourceReady.value = true;
        if (autoPlay.value) {
          await playerInit();
          isShowCover.value = false;
        }
        return result;
      }
      final List<VideoItem> allVideosList = data.dash!.video!;
      try {
        archiveSourceType.value = 'dash';
        // 当前可播放的最高质量视频
        int currentHighVideoQa = allVideosList.first.quality!.code;
        // 预设的画质为null，则当前可用的最高质量
        cacheVideoQa ??= currentHighVideoQa;
        int resVideoQa = currentHighVideoQa;
        if (cacheVideoQa! <= currentHighVideoQa) {
          // 如果预设的画质低于当前最高
          final List<int> numbers = data.acceptQuality!
              .where((e) => e <= currentHighVideoQa)
              .toList();
          resVideoQa = Utils.findClosestNumber(cacheVideoQa!, numbers);
        }
        currentVideoQa = VideoQualityCode.fromCode(resVideoQa)!;

        /// 取出符合当前画质的videoList
        final List<VideoItem> videosList =
            allVideosList.where((e) => e.quality!.code == resVideoQa).toList();

        /// 优先顺序 设置中指定解码格式 -> 当前可选的首个解码格式
        final List<FormatItem> supportFormats = data.supportFormats!;
        // 根据画质选编码格式
        final List supportDecodeFormats =
            supportFormats.firstWhere((e) => e.quality == resVideoQa).codecs!;
        // 默认从设置中取AVC
        currentDecodeFormats = VideoDecodeFormatsCode.fromString(cacheDecode)!;
        try {
          // 当前视频没有对应格式返回第一个
          bool flag = false;
          for (var i in supportDecodeFormats) {
            if (i.startsWith(currentDecodeFormats?.code)) {
              flag = true;
            }
          }
          currentDecodeFormats = flag
              ? currentDecodeFormats
              : VideoDecodeFormatsCode.fromString(supportDecodeFormats.first)!;
        } catch (err) {
          SmartDialog.showToast('DecodeFormats error: $err');
        }

        /// 取出符合当前解码格式的videoItem
        try {
          firstVideo = videosList.firstWhere(
              (e) => e.codecs!.startsWith(currentDecodeFormats?.code));
        } catch (_) {
          firstVideo = videosList.first;
        }
        videoUrl = enableCDN
            ? VideoUtils.getCdnUrl(firstVideo)
            : (firstVideo.backupUrl ?? firstVideo.baseUrl!);
      } catch (err) {
        SmartDialog.showToast('firstVideo error: $err');
      }

      /// 优先顺序 设置中指定质量 -> 当前可选的最高质量
      late AudioItem? firstAudio;
      final List<AudioItem> audiosList = data.dash!.audio!;

      try {
        if (data.dash!.dolby?.audio?.isNotEmpty == true) {
          // 杜比
          audiosList.insert(0, data.dash!.dolby!.audio!.first);
        }

        if (data.dash!.flac?.audio != null) {
          // 无损
          audiosList.insert(0, data.dash!.flac!.audio!);
        }

        if (audiosList.isNotEmpty) {
          final List<int> numbers = audiosList.map((map) => map.id!).toList();
          int closestNumber = Utils.findClosestNumber(defaultAudioQa, numbers);
          if (!numbers.contains(defaultAudioQa) &&
              numbers.any((e) => e > defaultAudioQa)) {
            closestNumber = 30280;
          }
          firstAudio = audiosList.firstWhere((e) => e.id == closestNumber);
        } else {
          firstAudio = AudioItem();
        }
      } catch (err) {
        firstAudio = audiosList.isNotEmpty ? audiosList.first : AudioItem();
        SmartDialog.showToast('firstAudio error: $err');
      }

      audioUrl = enableCDN
          ? VideoUtils.getCdnUrl(firstAudio)
          : (firstAudio.backupUrl ?? firstAudio.baseUrl!);
      //
      if (firstAudio.id != null) {
        currentAudioQa = AudioQualityCode.fromCode(firstAudio.id!)!;
      }
      defaultST = Duration(
          milliseconds: PlaylistProgress.resolve(
              bvid: bvid,
              cid: cid.value,
              durationMs: data.timeLength ?? 0,
              serverMs:
                  data.lastPlayCid == cid.value ? data.lastPlayTime ?? 0 : 0,
              inherit: resumeHistoryProgress));
      offlineSourceReady.value = true;
      if (autoPlay.value) {
        await playerInit();
        isShowCover.value = false;
      }
    } else {
      if (result['code'] == -404) {
        isShowCover.value = false;
      }
      SmartDialog.showToast(result['msg'].toString());
    }
    return result;
  }

  Future<Map<String, dynamic>> _initializeOfflineSource(
      {bool forceFromStart = false}) async {
    OfflineMediaItem? item = offlineCurrentItem.value;
    if (item == null) throw StateError('离线媒体信息不存在');
    offlineSourceReady.value = false;
    item = await OfflineCacheService.instance.findCachedMedia(item.cacheKey) ??
        item;
    if (isClosed || !PlaybackSession.instance.owns(heroTag)) {
      throw StateError('Playback session changed');
    }
    offlineCurrentItem.value = item;
    if (Get.isRegistered<VideoReplyController>(tag: heroTag) &&
        Get.find<VideoReplyController>(tag: heroTag).aid !=
            IdUtils.bv2av(item.bvid)) {
      // Old replies belong to the previous video. Their outstanding request
      // may finish, but must not populate the next video's controller.
      await Get.delete<VideoReplyController>(tag: heroTag, force: true);
    }
    bvid = item.bvid;
    cid.value = item.cid;
    danmakuCid.value = item.cid;
    oid.value = IdUtils.bv2av(item.bvid);
    cover.value = item.coverPath;
    final cached = item.videoPath.isNotEmpty &&
        await File(item.videoPath).exists() &&
        (!item.hasAudio || await File(item.audioPath).exists());
    if (isClosed || !PlaybackSession.instance.owns(heroTag)) {
      throw StateError('Playback session changed');
    }
    playingLocalFile.value = cached;
    if (!cached) {
      final result = await _queryOnlineVideoUrl(
          resumeHistoryProgress:
              resumePlaylistProgress.value && !forceFromStart);
      if (result['status'] != true) {
        throw StateError('视频未缓存且在线加载失败，请检查网络或视频权限');
      }
      if (plPlayerController.dataStatus.status.value == DataStatus.error) {
        throw StateError('在线播放器打开失败');
      }
      return Map<String, dynamic>.from(result);
    }
    videoUrl = item.videoPath;
    audioUrl = item.audioPath;
    defaultST = Duration(
        milliseconds: PlaylistProgress.resolve(
            bvid: item.bvid,
            cid: item.cid,
            durationMs: item.durationSeconds * 1000,
            inherit: resumePlaylistProgress.value && !forceFromStart));
    await plPlayerController.setDataSource(
      DataSource(
        videoSource: item.videoPath,
        audioSource: item.audioPath,
        type: DataSourceType.file,
      ),
      autoplay: true,
      seekTo: defaultST,
      duration: Duration(seconds: item.durationSeconds),
      durationIsAuthoritative: true,
      direction: 'horizontal',
      bvid: item.bvid,
      cid: item.cid,
      enableHeart: false,
      isFirstTime: isFirstTime,
    );
    plPlayerController.headerControl = headerControl;
    offlineSourceReady.value = true;
    if (plPlayerController.dataStatus.status.value == DataStatus.error) {
      throw StateError('缓存播放器打开失败');
    }
    isShowCover.value = false;
    return {'status': true, 'data': item};
  }

  Future<bool> playOfflineAdjacent(int offset, {bool automatic = false}) async {
    if (!isOffline ||
        offlineItems.isEmpty ||
        _offlineSwitching ||
        queueBusy.value ||
        isClosed) {
      return false;
    }
    final target = offset < 0
        ? offlineQueue.peekPrevious()
        : offlineQueue.peekNext(automatic: automatic);
    if (target == null) return false;
    return _switchOfflineItem(target, () {
      if (offset < 0) {
        offlineQueue.commitPrevious();
      } else {
        offlineQueue.commitNext(automatic: automatic);
      }
    }, forceFromStart: automatic && target == offlineCurrentIndex);
  }

  Future<bool> _switchOfflineItem(int target, VoidCallback commit,
      {bool forceFromStart = false}) async {
    _offlineSwitching = true;
    queueBusy.value = true;
    final previous = offlineCurrentIndex;
    offlineCurrentItem.value = offlineItems[target];
    try {
      await _initializeOfflineSource(forceFromStart: forceFromStart);
      if (isClosed) return false;
      commit();
      offlineCurrentIndex = target;
      activePlaylistIndex.value = target;
      activePlaylistBvid.value = offlineItems[target].bvid;
      queueRevision.value++;
      return true;
    } catch (_) {
      offlineCurrentItem.value = offlineItems[previous];
      bvid = offlineItems[previous].bvid;
      cid.value = offlineItems[previous].cid;
      danmakuCid.value = cid.value;
      oid.value = IdUtils.bv2av(bvid);
      SmartDialog.showToast('无法播放该项目，请检查缓存、网络或视频权限后重试');
      return false;
    } finally {
      _offlineSwitching = false;
      queueBusy.value = false;
    }
  }

  // mob端全屏状态关闭二级回复
  hiddenReplyReplyPanel() {
    replyReplyBottomSheetCtr != null
        ? replyReplyBottomSheetCtr!.close()
        : debugPrint('replyReplyBottomSheetCtr is null');
  }

  // 获取字幕配置
  Future getSubtitle() async {
    var result = await VideoHttp.getSubtitle(bvid: bvid, cid: cid.value);
    if (result['status']) {
      if (result['data'].subtitles.isNotEmpty) {
        subtitles = result['data'].subtitles;
        getDanmaku(subtitles);
      }
    }
  }

  // 获取弹幕
  Future getDanmaku(List subtitles) async {
    if (subtitles.isNotEmpty) {
      for (var i in subtitles) {
        final Map<String, dynamic> res = await VideoHttp.getSubtitleContent(
          i.subtitleUrl,
        );
        i.content = res['content'];
        i.body = res['body'];
      }
    }
  }

  setSubtitleContent() {
    plPlayerController.subtitleContent.value = '';
    plPlayerController.subtitles.value = subtitles;
  }

  clearSubtitleContent() {
    plPlayerController.subtitleContent.value = '';
    plPlayerController.subtitles.value = [];
  }

  /// 发送弹幕
  void showShootDanmakuSheet() {
    final TextEditingController textController = TextEditingController();
    bool isSending = false; // 追踪是否正在发送
    showDialog(
      context: Get.context!,
      builder: (BuildContext context) {
        // TODO: 支持更多类型和颜色的弹幕
        return AlertDialog(
          title: const Text('发送弹幕'),
          content: StatefulBuilder(
              builder: (BuildContext context, StateSetter setState) {
            return TextField(
              controller: textController,
            );
          }),
          actions: [
            TextButton(
              onPressed: () => Get.back(),
              child: Text(
                '取消',
                style: TextStyle(color: Theme.of(context).colorScheme.outline),
              ),
            ),
            StatefulBuilder(
                builder: (BuildContext context, StateSetter setState) {
              return TextButton(
                onPressed: isSending
                    ? null
                    : () async {
                        final String msg = textController.text;
                        if (msg.isEmpty) {
                          SmartDialog.showToast('弹幕内容不能为空');
                          return;
                        } else if (msg.length > 100) {
                          SmartDialog.showToast('弹幕内容不能超过100个字符');
                          return;
                        }
                        setState(() {
                          isSending = true; // 开始发送，更新状态
                        });
                        //修改按钮文字
                        // SmartDialog.showToast('弹幕发送中,\n$msg');
                        final dynamic res = await DanmakaHttp.shootDanmaku(
                          oid: cid.value,
                          msg: textController.text,
                          bvid: bvid,
                          progress:
                              plPlayerController.position.value.inMilliseconds,
                          type: 1,
                        );
                        setState(() {
                          isSending = false; // 发送结束，更新状态
                        });
                        if (res['status']) {
                          SmartDialog.showToast('发送成功');
                          // 发送成功，自动预览该弹幕，避免重新请求
                          // TODO: 暂停状态下预览弹幕仍会移动与计时，可考虑添加到dmSegList或其他方式实现
                          plPlayerController.danmakuController?.addItems([
                            DanmakuItem(
                              msg,
                              color: Colors.white,
                              time: plPlayerController
                                  .position.value.inMilliseconds,
                              type: DanmakuItemType.scroll,
                              isSend: true,
                            )
                          ]);
                          Get.back();
                        } else {
                          SmartDialog.showToast('发送失败，错误信息为${res['msg']}');
                        }
                      },
                child: Text(isSending ? '发送中...' : '发送'),
              );
            })
          ],
        );
      },
    );
  }

  void updateCover(String? pic) {
    if (pic != null) {
      cover.value = videoItem['pic'] = pic;
    }
  }

  void onControllerCreated(ScrollController controller) {
    replyScrollController = controller;
  }

  void onTapTabbar(int index) {
    if (tabCtr.animation!.isCompleted && index == 1 && tabCtr.index == 1) {
      replyScrollController?.animateTo(0,
          duration: const Duration(milliseconds: 300), curve: Curves.ease);
    }
  }

  void toggeleWatchLaterVisible(bool val) {
    if (sourceType.value == 'watchLater' || sourceType.value == 'fav') {
      isWatchLaterVisible.value = !isWatchLaterVisible.value;
    }
  }

  // 获取稍后再看列表
  Future fetchMediaList() async {
    final Map argMap = routeArguments;
    var count = argMap['count'];
    var res = await UserHttp.getMediaList(
      type: 2,
      bizId: userInfo.mid,
      ps: count,
    );
    if (res['status']) {
      mediaList.assignAll(res['data'].reversed);
      final int currentIndex =
          mediaList.indexWhere((item) => item.bvid == bvid);
      activePlaylistIndex.value = currentIndex < 0 ? 0 : currentIndex;
    } else {
      SmartDialog.showToast(res['msg']);
    }
  }

  // 稍后再看面板展开
  showMediaListPanel() {
    replyReplyBottomSheetCtr =
        scaffoldKey.currentState?.showBottomSheet((BuildContext context) {
      return MediaListPanel(
        sheetHeight: sheetHeight.value,
        mediaList: mediaList,
        activeBvid: activePlaylistBvid,
        changeMediaList: changeMediaList,
        panelTitle: watchLaterTitle.value,
        mediaId: routeArguments['mediaId'],
        hasMore: mediaList.length != routeArguments['count'],
        playlistLocked: lockMediaPlaylist.value,
        resumeProgress: resumePlaylistProgress.value,
        onPlaylistLockChanged: toggleMediaPlaylistLock,
        onResumeProgressChanged: togglePlaylistProgressResume,
      );
    });
    replyReplyBottomSheetCtr?.closed.then((value) {
      isWatchLaterVisible.value = true;
    });
  }

  void toggleMediaPlaylistLock() {
    lockMediaPlaylist.toggle();
    SmartDialog.showToast(
      lockMediaPlaylist.value ? '已锁定当前播放队列' : '已切换到视频原始列表',
    );
  }

  Future<void> togglePlaylistProgressResume() async {
    try {
      if (_sessionProgress) {
        resumePlaylistProgress.toggle();
      } else {
        await PlaylistProgress.setEnabled(!resumePlaylistProgress.value);
      }
      SmartDialog.showToast(
          resumePlaylistProgress.value ? '下次播放将继承历史进度' : '下次播放将从头开始');
    } catch (_) {
      SmartDialog.showToast('进度开关保存失败，请重试');
    }
  }

  // 切换稍后再看
  Future changeMediaList(bvidVal, cidVal, aidVal, coverVal, index) async {
    final VideoIntroController videoIntroCtr =
        Get.find<VideoIntroController>(tag: heroTag);
    bvid = bvidVal;
    activePlaylistBvid.value = bvidVal;
    activePlaylistIndex.value = index;
    oid.value = aidVal ?? IdUtils.bv2av(bvid);
    cid.value = cidVal;
    danmakuCid.value = cidVal;
    cover.value = coverVal;
    await queryVideoUrl(
      resumeHistoryProgress: resumePlaylistProgress.value,
    );
    clearSubtitleContent();
    await getSubtitle();
    setSubtitleContent();
    // 重新请求评论
    try {
      /// 未渲染回复组件时可能异常
      final VideoReplyController videoReplyCtr =
          Get.find<VideoReplyController>(tag: heroTag);
      videoReplyCtr.aid = aidVal;
      videoReplyCtr.queryReplyList(type: 'init');
    } catch (_) {}
    videoIntroCtr.lastPlayCid.value = cidVal;
    videoIntroCtr.bvid = bvidVal;
    replyReplyBottomSheetCtr?.close();
    await videoIntroCtr.queryVideoIntro();
  }

  // 获取收藏夹视频列表
  Future queryFavVideoList() async {
    final Map argMap = routeArguments;
    var mediaId = argMap['mediaId'];
    var oid = argMap['oid'];
    var res = await UserHttp.parseFavVideo(
      mediaId: mediaId,
      oid: oid,
      bvid: bvid,
    );
    if (res['status']) {
      mediaList.assignAll(res['data']);
      final int currentIndex =
          mediaList.indexWhere((item) => item.bvid == bvid);
      activePlaylistIndex.value = currentIndex < 0 ? 0 : currentIndex;
    }
  }

  // 监听tabBarView切换
  void onTabChanged() {
    isWatchLaterVisible.value = tabCtr.index == 0;
  }

  @override
  void onClose() {
    tabCtr.removeListener(onTabChanged);
    tabCtr.dispose();
    floating?.dispose();
    super.onClose();
  }
}
