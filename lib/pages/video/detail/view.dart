import 'dart:async';
import 'widgets/desktop_queue_panel.dart';
import 'dart:io';

import 'package:extended_nested_scroll_view/extended_nested_scroll_view.dart';
import 'package:floating/floating.dart';
import 'package:flutter/services.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:flutter_svg/svg.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:get/get.dart';
import 'package:flutter/material.dart';
import 'package:hive/hive.dart';
import 'package:lottie/lottie.dart';
import 'package:pilipala/common/widgets/network_img_layer.dart';
import 'package:pilipala/common/widgets/transition_aware_tab.dart';
import 'package:pilipala/http/user.dart';
import 'package:pilipala/models/common/search_type.dart';
import 'package:pilipala/models/video/play/quality.dart';
import 'package:pilipala/pages/bangumi/introduction/index.dart';
import 'package:pilipala/pages/danmaku/view.dart';
import 'package:pilipala/pages/main/index.dart';
import 'package:pilipala/pages/offline_media/detail_panel.dart';
import 'package:pilipala/pages/video/detail/reply/index.dart';
import 'package:pilipala/pages/video/detail/controller.dart';
import 'package:pilipala/pages/video/detail/introduction/index.dart';
import 'package:pilipala/pages/video/detail/related/index.dart';
import 'package:pilipala/plugin/pl_player/index.dart';
import 'package:pilipala/services/playback_session.dart';
import 'package:pilipala/services/service_locator.dart';
import 'package:pilipala/utils/storage.dart';
import 'package:status_bar_control/status_bar_control.dart';

import '../../../plugin/pl_player/models/bottom_control_type.dart';
import 'widgets/app_bar.dart';
import 'widgets/desktop_layout.dart';

class VideoDetailPage extends StatefulWidget {
  const VideoDetailPage({Key? key}) : super(key: key);

  @override
  State<VideoDetailPage> createState() => _VideoDetailPageState();
  static final RouteObserver<PageRoute> routeObserver =
      RouteObserver<PageRoute>();
}

class _VideoDetailPageState extends State<VideoDetailPage>
    with TickerProviderStateMixin, RouteAware, WidgetsBindingObserver {
  late VideoDetailController vdCtr;
  PlPlayerController? plPlayerController;
  final ScrollController _extendNestCtr = ScrollController();
  late StreamController<double> appbarStream;
  final List<StreamSubscription<dynamic>> _pageSubscriptions = [];
  late VideoIntroController videoIntroController;
  late BangumiIntroController bangumiIntroController;
  late String heroTag;
  bool _resumingPlayback = false;

  Rx<PlayerStatus> playerStatus = PlayerStatus.playing.obs;
  double doubleOffset = 0;

  final Box<dynamic> localCache = GStrorage.localCache;
  final Box<dynamic> setting = GStrorage.setting;
  late double statusBarHeight;
  final double videoHeight = Get.size.width * 9 / 16;
  late Future _futureBuilderFuture;
  // 自动退出全屏
  late bool autoExitFullcreen;
  late bool autoPlayEnable;
  late bool autoPiP;
  late Floating floating;
  RxBool isShowing = true.obs;
  // 生命周期监听
  late final AppLifecycleListener _lifecycleListener;
  late double statusHeight;

  @override
  void initState() {
    super.initState();
    getStatusHeight();
    heroTag = Get.arguments['heroTag'];
    _resumingPlayback = PlaybackSession.instance.owns(heroTag) &&
        Get.isRegistered<VideoDetailController>(tag: heroTag);
    vdCtr = _resumingPlayback
        ? Get.find<VideoDetailController>(tag: heroTag)
        : Get.put(VideoDetailController(), tag: heroTag, permanent: true);
    vdCtr.sheetHeight.value = localCache.get('sheetHeight');
    videoIntroController = _resumingPlayback
        ? Get.find<VideoIntroController>(tag: heroTag)
        : Get.put(VideoIntroController(bvid: Get.parameters['bvid']!),
            tag: heroTag, permanent: true);
    _pageSubscriptions.add(videoIntroController.videoDetail.listen((value) {
      videoPlayerServiceHandler.onVideoDetailChange(value, vdCtr.cid.value);
    }));
    if (vdCtr.videoType == SearchType.media_bangumi) {
      bangumiIntroController = _resumingPlayback
          ? Get.find<BangumiIntroController>(tag: heroTag)
          : Get.put(BangumiIntroController(), tag: heroTag, permanent: true);
      _pageSubscriptions
          .add(bangumiIntroController.bangumiDetail.listen((value) {
        videoPlayerServiceHandler.onVideoDetailChange(value, vdCtr.cid.value);
      }));
      _pageSubscriptions.add(vdCtr.cid.listen((p0) {
        videoPlayerServiceHandler.onVideoDetailChange(
            bangumiIntroController.bangumiDetail.value, p0);
      }));
    }
    statusBarHeight = localCache.get('statusBarHeight');
    autoExitFullcreen =
        setting.get(SettingBoxKey.enableAutoExit, defaultValue: false);
    autoPlayEnable =
        setting.get(SettingBoxKey.autoPlayEnable, defaultValue: true);
    autoPiP = setting.get(SettingBoxKey.autoPiP, defaultValue: false);

    vdCtr.attachPlaybackSession();
    videoSourceInit();
    appbarStreamListen();
    fullScreenStatusListener();
    if (Platform.isAndroid) {
      floating = vdCtr.floating!;
    }
    WidgetsBinding.instance.addObserver(this);
    lifecycleListener();
  }

  // 获取视频资源，初始化播放器
  Future<void> videoSourceInit() async {
    _futureBuilderFuture = _resumingPlayback
        ? Future.value({'status': true})
        : vdCtr.queryVideoUrl();
    if (vdCtr.autoPlay.value) {
      plPlayerController = vdCtr.plPlayerController;
      plPlayerController!.addStatusLister(playerListener);
    }
  }

  // 流
  appbarStreamListen() {
    appbarStream = StreamController<double>.broadcast();
    _extendNestCtr.addListener(
      () {
        final double offset = _extendNestCtr.position.pixels;
        vdCtr.sheetHeight.value =
            Get.size.height - videoHeight - statusBarHeight + offset;
        appbarStream.add(offset);
      },
    );
  }

  // 播放器状态监听
  void playerListener(PlayerStatus status) async {
    playerStatus.value = status;
    autoEnterPip(status: status);
    if (status == PlayerStatus.completed) {
      // Queue continuation belongs to the session, including detached playback.
      // 播放完展示控制栏
      try {
        PiPStatus currentStatus = await vdCtr.floating!.pipStatus;
        if (currentStatus == PiPStatus.disabled) {
          plPlayerController!.onLockControl(false);
        }
      } catch (_) {}
    }
    if (Platform.isAndroid) {
      floating.toggleAutoPip(
          autoEnter: status == PlayerStatus.playing && autoPiP);
    }
  }

  // 继续播放或重新播放
  void continuePlay() async {
    await _extendNestCtr.animateTo(0,
        duration: const Duration(milliseconds: 500), curve: Curves.easeInOut);
    plPlayerController!.play();
  }

  /// 未开启自动播放时触发播放
  Future<void> handlePlay() async {
    await vdCtr.playerInit(autoplay: true);
    plPlayerController = vdCtr.plPlayerController;
    plPlayerController!.addStatusLister(playerListener);
    vdCtr.autoPlay.value = true;
    vdCtr.isShowCover.value = false;
    isShowing.value = true;
    autoEnterPip(status: PlayerStatus.playing);
  }

  void fullScreenStatusListener() {
    final subscription =
        plPlayerController?.isFullScreen.listen((bool isFullScreen) {
      if (isFullScreen) {
        vdCtr.hiddenReplyReplyPanel();
        if (vdCtr.videoType == SearchType.video) {
          videoIntroController.hiddenEpisodeBottomSheet();
          if (videoIntroController.videoDetail.value.ugcSeason != null ||
              (videoIntroController.videoDetail.value.pages != null &&
                  videoIntroController.videoDetail.value.pages!.length > 1)) {
            vdCtr.bottomList.insert(3, BottomControlType.episode);
          }
        }
        if (vdCtr.videoType == SearchType.media_bangumi) {
          bangumiIntroController.hiddenEpisodeBottomSheet();
          if (bangumiIntroController.bangumiDetail.value.episodes != null &&
              bangumiIntroController.bangumiDetail.value.episodes!.length > 1) {
            vdCtr.bottomList.insert(3, BottomControlType.episode);
          }
        }
      } else {
        if (vdCtr.bottomList.contains(BottomControlType.episode)) {
          vdCtr.bottomList.removeAt(3);
        }
      }
      vdCtr.toggeleWatchLaterVisible(!isFullScreen);
    });
    if (subscription != null) _pageSubscriptions.add(subscription);
  }

  getStatusHeight() async {
    statusHeight = Platform.isAndroid || Platform.isIOS
        ? await StatusBarControl.getHeight
        : 0;
  }

  @override
  void dispose() {
    for (final subscription in _pageSubscriptions) {
      subscription.cancel();
    }
    _pageSubscriptions.clear();
    _extendNestCtr.dispose();
    if (plPlayerController != null) {
      plPlayerController!.removeStatusLister(playerListener);
    }
    if (Platform.isAndroid) {
      floating.toggleAutoPip(autoEnter: false);
    }
    vdCtr.pageAttached = false;
    VideoDetailPage.routeObserver.unsubscribe(this);
    if (PlaybackSession.instance.owns(heroTag)) {
      PlaybackSession.instance.leave(heroTag);
    } else {
      vdCtr.releasePlaybackSession();
    }
    appbarStream.close();
    WidgetsBinding.instance.removeObserver(this);
    _lifecycleListener.dispose();
    super.dispose();
  }

  @override
  // 离开当前页面时
  void didPushNext() async {
    final MainController mainController = Get.find<MainController>();
    if (mainController.imgPreviewStatus) {
      return;
    }

    if (PlaybackSession.instance.mode.value != PlaybackExitMode.stop &&
        PlaybackSession.instance.owns(heroTag)) {
      vdCtr.defaultST = plPlayerController?.position.value ?? Duration.zero;
      plPlayerController?.removeStatusLister(playerListener);
      isShowing.value = false;
      PlaybackSession.instance.leave(heroTag);
      super.didPushNext();
      return;
    }

    /// 开启
    if (setting.get(SettingBoxKey.enableAutoBrightness, defaultValue: false)
        as bool) {
      vdCtr.brightness = plPlayerController!.brightness.value;
    }
    if (plPlayerController != null) {
      vdCtr.defaultST = plPlayerController!.position.value;
      videoIntroController.isPaused = true;
      plPlayerController!.removeStatusLister(playerListener);
      plPlayerController!.pause();
      vdCtr.clearSubtitleContent();
    }
    isShowing.value = false;
    super.didPushNext();
  }

  @override
  // 返回当前页面时
  void didPopNext() async {
    final MainController mainController = Get.find<MainController>();
    if (mainController.imgPreviewStatus) {
      return;
    }
    final continuing = PlaybackSession.instance.owns(heroTag) &&
        PlaybackSession.instance.mode.value != PlaybackExitMode.stop;
    vdCtr.attachPlaybackSession();
    if (!identical(plPlayerController, vdCtr.plPlayerController)) {
      // The floating player may have been closed while this route was covered.
      plPlayerController = vdCtr.plPlayerController;
      fullScreenStatusListener();
      _futureBuilderFuture = vdCtr.queryVideoUrl();
      plPlayerController?.addStatusLister(playerListener);
      isShowing.value = true;
      setState(() {});
      super.didPopNext();
      return;
    }
    if (continuing) {
      isShowing.value = true;
      plPlayerController?.addStatusLister(playerListener);
      appbarStream.add(0);
      super.didPopNext();
      return;
    }

    if (plPlayerController != null &&
        plPlayerController!.videoPlayerController != null) {
      vdCtr.setSubtitleContent();
      isShowing.value = true;
    }
    vdCtr.isFirstTime = false;
    final bool autoplay = autoPlayEnable;
    if (!vdCtr.isOffline) vdCtr.playerInit();

    /// 未开启自动播放时，未播放跳转下一页返回/播放后跳转下一页返回
    vdCtr.autoPlay.value = !vdCtr.isShowCover.value;
    videoIntroController.isPaused = false;
    if (_extendNestCtr.position.pixels == 0 && autoplay) {
      await Future.delayed(const Duration(milliseconds: 300));
      plPlayerController?.seekTo(vdCtr.defaultST);
      plPlayerController?.play();
    }
    plPlayerController?.addStatusLister(playerListener);
    appbarStream.add(0);
    super.didPopNext();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    VideoDetailPage.routeObserver
        .subscribe(this, ModalRoute.of(context)! as PageRoute);
  }

  void autoEnterPip({PlayerStatus? status}) {
    final String routePath = Get.currentRoute;
    if (autoPiP && routePath.startsWith('/video')) {
      floating.toggleAutoPip(
        autoEnter: autoPiP && status == PlayerStatus.playing,
      );
    }
  }

  // 生命周期监听
  void lifecycleListener() {
    _lifecycleListener = AppLifecycleListener(
      // onResume: () => _handleTransition('resume'),
      // 后台
      // onInactive: () => _handleTransition('inactive'),
      // 在Android和iOS端不生效
      // onHide: () => _handleTransition('hide'),
      onShow: () => _handleTransition('show'),
      onPause: () => _handleTransition('pause'),
      onRestart: () => _handleTransition('restart'),
      onDetach: () => _handleTransition('detach'),
    );
  }

  void _handleTransition(String name) {
    switch (name) {
      case 'show' || 'restart':
        plPlayerController?.danmakuController?.clear();
        break;
      case 'pause':
        if (autoPiP) {
          vdCtr.hiddenReplyReplyPanel();
          if (vdCtr.videoType == SearchType.video) {
            videoIntroController.hiddenEpisodeBottomSheet();
          }
          if (vdCtr.videoType == SearchType.media_bangumi) {
            bangumiIntroController.hiddenEpisodeBottomSheet();
          }
        }
        break;
    }
  }

  /// 手动播放
  Widget handlePlayPanel() {
    return Stack(
      children: [
        GestureDetector(
          onTap: handlePlay,
          child: Obx(
            () => NetworkImgLayer(
              src: vdCtr.cover.value,
              width: Get.width,
              height: videoHeight,
              type: 'emote',
            ),
          ),
        ),
        buildCustomAppBar(),
        Positioned(
          right: 12,
          bottom: 10,
          child: GestureDetector(
            onTap: handlePlay,
            child: Image.asset(
              'assets/images/play.png',
              width: 60,
              height: 60,
            ),
          ),
        ),
      ],
    );
  }

  /// tabbar
  Widget tabbarBuild() {
    return Container(
      width: double.infinity,
      height: 45,
      decoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(
            width: 1,
            color: Theme.of(context).dividerColor.withOpacity(0.1),
          ),
        ),
      ),
      child: Material(
        child: Row(
          children: [
            Expanded(
              child: Obx(
                () => TabBar(
                  padding: EdgeInsets.zero,
                  controller: vdCtr.tabCtr,
                  labelStyle: const TextStyle(fontSize: 13),
                  labelPadding: const EdgeInsets.symmetric(horizontal: 10.0),
                  dividerColor: Colors.transparent,
                  tabs:
                      vdCtr.tabs.map((String name) => Tab(text: name)).toList(),
                  onTap: (index) => vdCtr.onTapTabbar(index),
                ),
              ),
            ),
            Flexible(
              flex: 1,
              child: Center(
                child: vdCtr.isOffline
                    ? Obx(() => Row(
                          mainAxisAlignment: MainAxisAlignment.end,
                          children: [
                            Icon(
                                vdCtr.playingLocalFile.value
                                    ? Icons.offline_pin_outlined
                                    : Icons.cloud_outlined,
                                size: 18),
                            const SizedBox(width: 6),
                            Text(vdCtr.playingLocalFile.value ? '本地播放' : '在线播放',
                                style: const TextStyle(fontSize: 12)),
                            const SizedBox(width: 18),
                          ],
                        ))
                    : Row(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          Obx(() => AnimatedOpacity(
                                opacity:
                                    playerStatus.value != PlayerStatus.playing
                                        ? 1
                                        : 0,
                                duration: const Duration(milliseconds: 100),
                                child: const Icon(
                                  Icons.drag_handle_rounded,
                                  size: 20,
                                  color: Colors.grey,
                                ),
                              )),
                          const SizedBox(width: 8),
                          SizedBox(
                            height: 32,
                            child: TextButton(
                              style: ButtonStyle(
                                padding:
                                    MaterialStateProperty.all(EdgeInsets.zero),
                              ),
                              onPressed: () => vdCtr.showShootDanmakuSheet(),
                              child: const Text('发弹幕',
                                  style: TextStyle(fontSize: 12)),
                            ),
                          ),
                          SizedBox(
                            width: 38,
                            height: 38,
                            child: Obx(
                              () => !vdCtr.isShowCover.value
                                  ? IconButton(
                                      onPressed: () {
                                        plPlayerController?.isOpenDanmu.value =
                                            !(plPlayerController
                                                    ?.isOpenDanmu.value ??
                                                false);
                                      },
                                      icon: !(plPlayerController
                                                  ?.isOpenDanmu.value ??
                                              false)
                                          ? SvgPicture.asset(
                                              'assets/images/video/danmu_close.svg',
                                              // ignore: deprecated_member_use
                                              color: Theme.of(context)
                                                  .colorScheme
                                                  .outline,
                                            )
                                          : SvgPicture.asset(
                                              'assets/images/video/danmu_open.svg',
                                              // ignore: deprecated_member_use
                                              color: Theme.of(context)
                                                  .colorScheme
                                                  .primary,
                                            ),
                                    )
                                  : IconButton(
                                      icon: SvgPicture.asset(
                                        'assets/images/video/danmu_close.svg',
                                        // ignore: deprecated_member_use
                                        color: Theme.of(context)
                                            .colorScheme
                                            .outline,
                                      ),
                                      onPressed: () {},
                                    ),
                            ),
                          ),
                          const SizedBox(width: 18),
                        ],
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final sizeContext = MediaQuery.sizeOf(context);
    final mediaQuery = MediaQuery.of(context);
    final mobile = Platform.isAndroid || Platform.isIOS;
    // A wide desktop window is not an explicit fullscreen request. Keep
    // room for the existing introduction/comments panels below the player.
    final double defaultVideoHeight = mobile
        ? sizeContext.width * 9 / 16
        : (sizeContext.width * 9 / 16).clamp(0.0, sizeContext.height * 0.55);
    late RxDouble videoHeight = defaultVideoHeight.obs;
    final double pinnedHeaderHeight =
        statusBarHeight + kToolbarHeight + videoHeight.value;
    // ignore: no_leading_underscores_for_local_identifiers

    // 竖屏
    // 横屏
    final bool isLandscape =
        mobile && mediaQuery.orientation == Orientation.landscape;
    final Rx<bool> isFullScreen = plPlayerController?.isFullScreen ?? false.obs;
    // 全屏时高度撑满
    if (isLandscape || isFullScreen.value == true) {
      videoHeight.value = Get.size.height;
      // Desktop rebuilds must not change the native window state. Explicit
      // player fullscreen actions are handled by triggerFullScreen instead.
      if (mobile) enterFullScreen();
    } else {
      videoHeight.value = defaultVideoHeight;
      if (mobile) exitFullScreen();
    }

    Widget buildLoadingWidget() {
      return Center(child: Lottie.asset('assets/loading.json', width: 200));
    }

    Widget buildVideoPlayerWidget(AsyncSnapshot snapshot) {
      return Obx(() => !vdCtr.autoPlay.value
          ? const SizedBox()
          : Stack(fit: StackFit.expand, children: [
              PLVideoPlayer(
                controller: plPlayerController!,
                headerControl: vdCtr.headerControl,
                mediaPlaceholder: vdCtr.playingLocalFile.value &&
                        vdCtr.offlineCurrentItem.value?.audioOnly == true
                    ? ColoredBox(
                        color: Colors.black,
                        child: Center(
                            child: SizedBox.square(
                          dimension: 120,
                          child:
                              vdCtr.offlineCurrentItem.value!.coverPath.isEmpty
                                  ? const Icon(Icons.headphones,
                                      color: Colors.white70, size: 64)
                                  : Image.file(
                                      File(vdCtr
                                          .offlineCurrentItem.value!.coverPath),
                                      fit: BoxFit.contain,
                                      errorBuilder: (_, __, ___) => const Icon(
                                          Icons.headphones,
                                          color: Colors.white70,
                                          size: 64)),
                        )),
                      )
                    : null,
                danmuWidget: vdCtr.isOffline
                    ? null
                    : PlDanmaku(
                        key: Key(vdCtr.danmakuCid.value.toString()),
                        cid: vdCtr.danmakuCid.value,
                        playerController: plPlayerController!,
                      ),
                bottomList: vdCtr.bottomList,
                onPrevious: () {
                  if (vdCtr.isOffline) {
                    vdCtr.playOfflineAdjacent(-1);
                  } else if (vdCtr.lockMediaPlaylist.value ||
                      vdCtr.videoType == SearchType.video) {
                    videoIntroController.previousPlay();
                  } else if (vdCtr.videoType == SearchType.media_bangumi) {
                    bangumiIntroController.previousPlay();
                  }
                },
                onNext: () {
                  if (vdCtr.isOffline) {
                    vdCtr.playOfflineAdjacent(1);
                  } else if (vdCtr.lockMediaPlaylist.value ||
                      vdCtr.videoType == SearchType.video) {
                    videoIntroController.nextPlay();
                  } else if (vdCtr.videoType == SearchType.media_bangumi) {
                    bangumiIntroController.nextPlay();
                  }
                },
                showEposideCb: vdCtr.isOffline
                    ? null
                    : () => vdCtr.videoType == SearchType.video
                        ? videoIntroController.showEposideHandler()
                        : bangumiIntroController.showEposideHandler(),
                fullScreenCb: (bool status) {
                  videoHeight.value =
                      status ? Get.size.height : defaultVideoHeight;
                },
              ),
              if (vdCtr.isOffline &&
                  vdCtr.offlineSourceReady.value &&
                  plPlayerController!.showControls.value)
                Positioned(
                  top: 52,
                  left: 12,
                  right: 12,
                  child: IgnorePointer(
                      child: Text(
                    vdCtr.playingLocalFile.value
                        ? '${vdCtr.offlineCurrentItem.value?.qualityLabel ?? ''}'
                            ' · ${((vdCtr.offlineCurrentItem.value?.sizeBytes ?? 0) / 1048576).toStringAsFixed(1)} MB'
                        : vdCtr.currentVideoQa.description as String,
                    style: const TextStyle(
                        color: Colors.white,
                        fontSize: 12,
                        shadows: [Shadow(blurRadius: 4)]),
                  )),
                ),
            ]));
    }

    Widget buildErrorWidget(dynamic error) {
      return Obx(
        () => SizedBox(
          height: videoHeight.value,
          width: Get.size.width,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              const Text('加载失败', style: TextStyle(color: Colors.white)),
              Text('$error', style: const TextStyle(color: Colors.white)),
              const SizedBox(height: 10),
              IconButton.filled(
                onPressed: () {
                  setState(() {
                    _futureBuilderFuture = vdCtr.queryVideoUrl();
                  });
                },
                icon: const Icon(Icons.refresh),
              )
            ],
          ),
        ),
      );
    }

    /// 播放器面板
    Widget buildVideoPlayerPanel() {
      return FutureBuilder(
        future: _futureBuilderFuture,
        builder: (BuildContext context, AsyncSnapshot snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return buildLoadingWidget();
          } else if (snapshot.connectionState == ConnectionState.done) {
            if (snapshot.hasData && snapshot.data['status']) {
              return buildVideoPlayerWidget(snapshot);
            } else {
              return buildErrorWidget(snapshot.error);
            }
          } else {
            return buildErrorWidget('未知错误');
          }
        },
      );
    }

    Widget buildDetails() => Obx(() {
          final local = vdCtr.isOffline &&
              (vdCtr.playingLocalFile.value || !vdCtr.offlineSourceReady.value);
          return Column(
            children: [
              if (!local) tabbarBuild(),
              Expanded(
                child: local
                    ? CustomScrollView(
                        key: const PageStorageKey<String>('缓存详情'),
                        slivers: [OfflineVideoDetailPanel(controller: vdCtr)],
                      )
                    : TabBarView(
                        controller: vdCtr.tabCtr,
                        children: <Widget>[
                          TransitionAwareTab(
                            key: ValueKey('intro-${vdCtr.bvid}'),
                            controller: vdCtr.tabCtr,
                            index: 0,
                            builder: (BuildContext context) {
                              return CustomScrollView(
                                key: const PageStorageKey<String>('简介'),
                                slivers: <Widget>[
                                  if (!vdCtr.isOffline &&
                                      (vdCtr.sourceType.value == 'fav' ||
                                          vdCtr.sourceType.value ==
                                              'watchLater'))
                                    SliverToBoxAdapter(
                                      child: ListTile(
                                        leading:
                                            const Icon(Icons.playlist_play),
                                        title:
                                            Text(vdCtr.watchLaterTitle.value),
                                        trailing:
                                            const Icon(Icons.chevron_right),
                                        onTap: () => vdCtr.showMediaListPanel(),
                                      ),
                                    ),
                                  if (vdCtr.isOffline) ...[
                                    OfflineVideoDetailPanel(controller: vdCtr),
                                  ] else if (vdCtr.videoType ==
                                      SearchType.video) ...[
                                    VideoIntroPanel(bvid: vdCtr.bvid),
                                  ] else if (vdCtr.videoType ==
                                      SearchType.media_bangumi) ...[
                                    Obx(() => BangumiIntroPanel(
                                        cid: vdCtr.cid.value)),
                                  ],
                                  SliverToBoxAdapter(
                                    child: Divider(
                                      indent: 12,
                                      endIndent: 12,
                                      color: Theme.of(context)
                                          .dividerColor
                                          .withOpacity(0.06),
                                    ),
                                  ),
                                  if (!vdCtr.isOffline &&
                                      vdCtr.videoType == SearchType.video &&
                                      vdCtr.enableRelatedVideo)
                                    const RelatedVideoPanel(),
                                ],
                              );
                            },
                          ),
                          TransitionAwareTab(
                            key: ValueKey('reply-${vdCtr.bvid}'),
                            controller: vdCtr.tabCtr,
                            index: 1,
                            builder: (_) => Obx(() => VideoReplyPanel(
                                  key: ValueKey(vdCtr.bvid),
                                  bvid: vdCtr.bvid,
                                  oid: vdCtr.oid.value,
                                  onControllerCreated:
                                      vdCtr.onControllerCreated,
                                )),
                          )
                        ],
                      ),
              ),
            ],
          );
        });

    if (!mobile) {
      return Obx(() => Scaffold(
            key: vdCtr.scaffoldKey,
            body: DesktopVideoLayout(
              fullScreen: isFullScreen.value,
              onBack: () {
                if (isFullScreen.value) {
                  plPlayerController?.triggerFullScreen(status: false);
                } else {
                  Navigator.of(context).maybePop();
                }
              },
              onExitFullScreen: () =>
                  plPlayerController?.triggerFullScreen(status: false),
              onPlaylist: vdCtr.sourceType.value == 'watchLater' ||
                      vdCtr.sourceType.value == 'fav'
                  ? () => vdCtr.showMediaListPanel()
                  : null,
              queue: vdCtr.isOffline ||
                      vdCtr.sourceType.value == 'watchLater' ||
                      vdCtr.sourceType.value == 'fav'
                  ? Obx(() {
                      final active = vdCtr.activePlaylistIndex.value;
                      return DesktopQueuePanel(
                        count: vdCtr.queueLength,
                        current: vdCtr.isOffline
                            ? vdCtr.offlineCurrentIndex
                            : active,
                        revision: vdCtr.queueRevision.value,
                        busy: vdCtr.queueBusy.value,
                        title: vdCtr.watchLaterTitle.value,
                        resumeProgress: vdCtr.resumePlaylistProgress.value,
                        onResume: vdCtr.togglePlaylistProgressResume,
                        locked: vdCtr.lockMediaPlaylist.value,
                        onLock: vdCtr.isOffline
                            ? null
                            : vdCtr.toggleMediaPlaylistLock,
                        onPlay: vdCtr.playQueueItem,
                        onNext: vdCtr.queuePlayNext,
                        onEdit: vdCtr.editQueue,
                        onLoadMore: vdCtr.hasMoreQueueItems
                            ? vdCtr.loadMoreQueue
                            : null,
                        itemAt: (index) {
                          if (vdCtr.isOffline) {
                            final item = vdCtr.offlineItems[index];
                            return (
                              item.cacheKey,
                              item.title,
                              '${item.ownerName} · ${item.videoPath.isEmpty ? '在线' : '缓存'}'
                            );
                          }
                          final item = vdCtr.mediaList[index];
                          return (
                            item.bvid ?? '$index',
                            item.title ?? '',
                            '${item.upper?.name ?? ''} · 在线'
                          );
                        },
                      );
                    })
                  : null,
              player: Stack(fit: StackFit.expand, children: [
                Obx(() => isShowing.value
                    ? buildVideoPlayerPanel()
                    : const SizedBox()),
                Obx(() => !vdCtr.autoPlay.value && vdCtr.isShowCover.value
                    ? handlePlayPanel()
                    : const SizedBox()),
              ]),
              details: buildDetails(),
            ),
          ));
    }

    Widget childWhenDisabled = SafeArea(
      top: MediaQuery.of(context).orientation == Orientation.portrait &&
          plPlayerController?.isFullScreen.value == true,
      bottom: MediaQuery.of(context).orientation == Orientation.portrait &&
          plPlayerController?.isFullScreen.value == true,
      left: false,
      right: false,
      child: Stack(
        children: [
          Scaffold(
            resizeToAvoidBottomInset: false,
            key: vdCtr.scaffoldKey,
            appBar: PreferredSize(
              preferredSize: const Size.fromHeight(0),
              child: StreamBuilder(
                stream: appbarStream.stream.distinct(),
                initialData: 0,
                builder: ((context, snapshot) {
                  return AppBar(
                    backgroundColor: Colors.black,
                    elevation: 0,
                    scrolledUnderElevation: 0,
                    systemOverlayStyle: Get.isDarkMode
                        ? SystemUiOverlayStyle.light
                        : snapshot.data!.toDouble() > kToolbarHeight
                            ? SystemUiOverlayStyle.dark
                            : SystemUiOverlayStyle.light,
                  );
                }),
              ),
            ),
            body: ExtendedNestedScrollView(
              controller: _extendNestCtr,
              headerSliverBuilder:
                  (BuildContext context2, bool innerBoxIsScrolled) {
                return <Widget>[
                  Obx(
                    () {
                      final bool landscape = mobile &&
                          MediaQuery.of(context).orientation ==
                              Orientation.landscape;
                      final bool isFullScreen =
                          plPlayerController?.isFullScreen.value == true;
                      final double expandedHeight = landscape || isFullScreen
                          ? (MediaQuery.sizeOf(context).height -
                              (landscape
                                  ? 0
                                  : MediaQuery.of(context).padding.top))
                          : videoHeight.value;
                      if (landscape || isFullScreen) {
                        enterFullScreen();
                      } else {
                        exitFullScreen();
                      }
                      return SliverAppBar(
                        automaticallyImplyLeading: false,
                        pinned: true,
                        elevation: 0,
                        scrolledUnderElevation: 0,
                        forceElevated: innerBoxIsScrolled,
                        expandedHeight: expandedHeight,
                        backgroundColor: Colors.black,
                        flexibleSpace: FlexibleSpaceBar(
                          background: PopScope(
                            canPop:
                                plPlayerController?.isFullScreen.value != true,
                            onPopInvoked: (bool didPop) {
                              if (plPlayerController?.isFullScreen.value ==
                                  true) {
                                plPlayerController!
                                    .triggerFullScreen(status: false);
                              }
                              if (mobile &&
                                  MediaQuery.of(context).orientation ==
                                      Orientation.landscape) {
                                verticalScreen();
                              }
                            },
                            child: LayoutBuilder(
                              builder: (BuildContext context,
                                  BoxConstraints constraints) {
                                return Hero(
                                  tag: heroTag,
                                  child: Stack(
                                    children: <Widget>[
                                      Obx(
                                        () => isShowing.value
                                            ? buildVideoPlayerPanel()
                                            : const SizedBox(),
                                      ),

                                      /// 关闭自动播放时 手动播放
                                      Obx(
                                        () => Visibility(
                                          visible: !vdCtr.autoPlay.value &&
                                              vdCtr.isShowCover.value,
                                          child: Positioned(
                                            top: 0,
                                            left: 0,
                                            right: 0,
                                            child: handlePlayPanel(),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                );
                              },
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ];
              },

              /// 不收回
              pinnedHeaderSliverHeightBuilder: () {
                return isLandscape ||
                        plPlayerController?.isFullScreen.value == true
                    ? MediaQuery.sizeOf(context).height
                    : playerStatus.value != PlayerStatus.playing
                        ? kToolbarHeight
                        : pinnedHeaderHeight;
              },
              onlyOneScrollInBody: true,
              body: buildDetails(),
            ),
          ),

          /// 重新进入会刷新
          // 播放完成/暂停播放
          StreamBuilder(
            stream: appbarStream.stream.distinct(),
            initialData: 0,
            builder: ((context, snapshot) {
              return ScrollAppBar(
                snapshot.data!.toDouble(),
                () => continuePlay(),
                playerStatus.value,
                null,
              );
            }),
          ),

          /// 稍后再看列表
          Obx(
            () => Visibility(
              visible: vdCtr.sourceType.value == 'watchLater' ||
                  vdCtr.sourceType.value == 'fav',
              child: AnimatedPositioned(
                duration: const Duration(milliseconds: 400),
                curve: Curves.easeInOut,
                left: 12,
                bottom: vdCtr.isWatchLaterVisible.value
                    ? MediaQuery.of(context).padding.bottom + 12
                    : -100,
                child: Material(
                  color: Colors.transparent,
                  child: InkWell(
                    onTap: () {
                      vdCtr.toggeleWatchLaterVisible(
                          !vdCtr.isWatchLaterVisible.value);
                      vdCtr.showMediaListPanel();
                    },
                    borderRadius: const BorderRadius.all(Radius.circular(14)),
                    child: Container(
                      width: Get.width - 24,
                      height: 54,
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      decoration: BoxDecoration(
                        color: Theme.of(context)
                            .colorScheme
                            .secondaryContainer
                            .withOpacity(0.95),
                        borderRadius:
                            const BorderRadius.all(Radius.circular(14)),
                      ),
                      child: Row(children: [
                        const Icon(Icons.playlist_play, size: 24),
                        const SizedBox(width: 10),
                        Text(
                          vdCtr.watchLaterTitle.value,
                          style: TextStyle(
                            color: Theme.of(context)
                                .colorScheme
                                .onSecondaryContainer,
                            fontWeight: FontWeight.bold,
                            letterSpacing: 0.2,
                          ),
                        ),
                        const Spacer(),
                        const Icon(Icons.keyboard_arrow_up_rounded, size: 26),
                      ]),
                    ),
                  ),
                ),
              ),
            ),
          )
        ],
      ),
    );

    if (Platform.isAndroid) {
      return PiPSwitcher(
        childWhenDisabled: childWhenDisabled,
        childWhenEnabled: buildVideoPlayerPanel(),
        floating: floating,
      );
    } else {
      return childWhenDisabled;
    }
  }

  Widget buildCustomAppBar() {
    return AppBar(
      backgroundColor: Colors.transparent, // 使背景透明
      foregroundColor: Colors.white,
      elevation: 0,
      scrolledUnderElevation: 0,
      primary: false,
      centerTitle: false,
      automaticallyImplyLeading: false,
      titleSpacing: 0,
      title: Container(
        height: kToolbarHeight,
        padding: const EdgeInsets.symmetric(horizontal: 14),
        decoration: const BoxDecoration(
            gradient: LinearGradient(
          begin: Alignment.bottomCenter,
          end: Alignment.topCenter,
          colors: <Color>[
            Colors.transparent,
            Colors.black54,
          ],
          tileMode: TileMode.mirror,
        )),
        child: Row(
          children: [
            ComBtn(
              icon: const Icon(FontAwesomeIcons.arrowLeft, size: 15),
              fuc: () => Get.back(),
            ),
            const Spacer(),
            ComBtn(
              icon: const Icon(Icons.history_outlined, size: 22),
              fuc: () async {
                var res = await UserHttp.toViewLater(bvid: vdCtr.bvid);
                SmartDialog.showToast(res['msg']);
              },
            ),
          ],
        ),
      ),
    );
  }
}
