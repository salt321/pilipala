import 'dart:async';
import 'dart:developer' show log;
import 'dart:io';

import 'package:easy_debounce/easy_throttle.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:pilipala/common/constants.dart';
import 'package:pilipala/common/skeleton/video_card_v.dart';
import 'package:pilipala/common/widgets/http_error.dart';
import 'package:pilipala/common/widgets/network_img_layer.dart';
import 'package:pilipala/utils/extension.dart';
import 'package:pilipala/common/widgets/video_card_v.dart';
import 'package:pilipala/utils/main_stream.dart';
import 'package:pilipala/utils/startup_metrics.dart';

import 'controller.dart';

class RcmdPage extends StatefulWidget {
  const RcmdPage({super.key});

  @override
  State<RcmdPage> createState() => _RcmdPageState();
}

class _RcmdPageState extends State<RcmdPage>
    with AutomaticKeepAliveClientMixin {
  final RcmdController _rcmdController = Get.put(RcmdController());
  late Future _futureBuilderFuture;
  bool _deferCovers = false;
  bool _interacted = false;
  int _visibleSlots = 0;
  int _pixelHeight = 0;
  bool get _isDesktop =>
      Platform.isMacOS || Platform.isWindows || Platform.isLinux;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _futureBuilderFuture = StartupMetrics.measureFeed(() =>
        _rcmdController.queryRcmdFeed('init', prepareCovers: _prepareCovers));
    final binding = WidgetsBinding.instance;
    // Keep cached titles interactive without decoding images offscreen
    // or competing with the first raster pass.
    if (_rcmdController.showingCache && !binding.firstFrameRasterized) {
      _deferCovers = true;
      binding.waitUntilFirstFrameRasterized.then((_) {
        if (mounted) setState(() => _deferCovers = false);
      });
    }
    _rcmdController.scrollController.addListener(_onScroll);
  }

  void _onScroll() {
    _interacted = true;
    final scrollController = _rcmdController.scrollController;
    if (scrollController.position.pixels >=
        scrollController.position.maxScrollExtent - 200) {
      EasyThrottle.throttle('my-throttler', const Duration(milliseconds: 200),
          () {
        _rcmdController.isLoadingMore = true;
        _rcmdController.onLoad();
      });
    }
    handleScrollEvent(scrollController);
  }

  Future<bool> _prepareCovers(List<dynamic> items) async {
    if (!mounted || _interacted || _visibleSlots == 0 || _pixelHeight <= 0) {
      return false;
    }
    final slots = _visibleSlots;
    final height = _pixelHeight;
    final pending = <Future<void>>[];
    bool failed = false;
    for (final item in items.take(slots)) {
      final String? src = item.pic;
      if (src == null || src.isEmpty) {
        log('Missing recommendation cover; keeping current feed');
        return false;
      }
      pending.add(
          precacheImage(NetworkImgLayer.coverProvider(src, height), context,
              onError: (_, __) {
        failed = true;
        log('Recommendation cover unavailable; keeping current feed');
      }));
    }
    try {
      await Future.wait(pending).timeout(const Duration(seconds: 2));
    } on TimeoutException {
      log('Recommendation cover timeout; keeping current feed');
      return false;
    }
    return mounted &&
        !_interacted &&
        !failed &&
        slots == _visibleSlots &&
        height == _pixelHeight;
  }

  @override
  void dispose() {
    _rcmdController.scrollController.removeListener(_onScroll);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return Listener(
      onPointerDown: (_) => _interacted = true,
      child: _buildFeed(context),
    );
  }

  Widget _buildFeed(BuildContext context) {
    return Container(
      clipBehavior: Clip.hardEdge,
      margin: const EdgeInsets.only(
          left: StyleString.safeSpace, right: StyleString.safeSpace),
      decoration: const BoxDecoration(
        borderRadius: BorderRadius.all(StyleString.imgRadius),
      ),
      child: RefreshIndicator(
        onRefresh: () async {
          await _rcmdController.onRefresh();
          await Future.delayed(const Duration(milliseconds: 300));
        },
        child: CustomScrollView(
          // Android's stretch effect filters the entire grid into an offscreen
          // layer on a fling into the pagination boundary. Keep scroll physics
          // and overscroll notifications for RefreshIndicator intact.
          scrollBehavior: Platform.isAndroid
              ? ScrollConfiguration.of(context).copyWith(overscroll: false)
              : null,
          cacheExtent: _deferCovers ? 0 : null,
          controller: _rcmdController.scrollController,
          physics:
              const FeedScrollPhysics(parent: AlwaysScrollableScrollPhysics()),
          slivers: [
            if (_isDesktop)
              SliverToBoxAdapter(
                child: LayoutBuilder(builder: (context, constraints) {
                  return Obx(() {
                    final preferred = _rcmdController.desktopColumns.value;
                    final actual = RcmdController.resolveDesktopColumns(
                      preferred,
                      constraints.maxWidth,
                      textScale:
                          MediaQuery.textScalerOf(context).scale(14) / 14,
                      spacing: StyleString.safeSpace,
                    );
                    return Align(
                      alignment: Alignment.centerRight,
                      child: PopupMenuButton<int>(
                        tooltip: '调整每行视频数量（卡片最小宽度 220）',
                        enabled: !_rcmdController.savingDesktopColumns.value,
                        initialValue: preferred,
                        onSelected: _rcmdController.setDesktopColumns,
                        itemBuilder: (_) => List.generate(
                            8,
                            (index) => CheckedPopupMenuItem<int>(
                                  value: index + 1,
                                  checked: preferred == index + 1,
                                  child: Text('每行 ${index + 1} 个'),
                                )),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                              vertical: 12, horizontal: 8),
                          child: Row(mainAxisSize: MainAxisSize.min, children: [
                            const Icon(Icons.grid_view_outlined, size: 18),
                            const SizedBox(width: 8),
                            Text(actual == preferred
                                ? '每行 $actual 个'
                                : '每行 $actual 个（偏好 $preferred 个）'),
                            const Icon(Icons.arrow_drop_down),
                          ]),
                        ),
                      ),
                    );
                  });
                }),
              ),
            SliverPadding(
              padding:
                  const EdgeInsets.fromLTRB(0, StyleString.safeSpace, 0, 0),
              sliver: FutureBuilder(
                future: _futureBuilderFuture,
                builder: (context, snapshot) {
                  final waiting =
                      snapshot.connectionState != ConnectionState.done;
                  if (_rcmdController.videoList.isNotEmpty || !waiting) {
                    final data = snapshot.data;
                    if (_rcmdController.videoList.isNotEmpty ||
                        (data is Map && data['status'] == true)) {
                      // The grid observes both its list and column preference.
                      return contentGrid(
                          _rcmdController, _rcmdController.videoList);
                    } else {
                      return HttpError(
                        errMsg: data is Map ? data['msg'] : '推荐加载失败，请重试',
                        fn: () {
                          setState(() {
                            _rcmdController.isLoadingMore = true;
                            _futureBuilderFuture =
                                _rcmdController.queryRcmdFeed('init');
                          });
                        },
                      );
                    }
                  } else {
                    return contentGrid(_rcmdController, []);
                  }
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget contentGrid(ctr, videoList) {
    // Sliver constraints also change on every scroll tick. Reuse the same
    // reactive subtree until its geometry changes; Obx still observes data
    // and column changes. A new feed build owns a fresh, single-entry cache.
    (double, double, Size, TextScaler, double)? previous;
    Widget? grid;
    return SliverLayoutBuilder(builder: (context, constraints) {
      final geometry = (
        constraints.crossAxisExtent,
        constraints.remainingPaintExtent,
        MediaQuery.sizeOf(context),
        MediaQuery.textScalerOf(context),
        MediaQuery.devicePixelRatioOf(context),
      );
      if (geometry == previous && grid != null) return grid!;
      previous = geometry;
      return grid = Obx(() {
        final int crossAxisCount = _isDesktop
            ? RcmdController.resolveDesktopColumns(
                ctr.desktopColumns.value, constraints.crossAxisExtent,
                textScale: MediaQuery.textScalerOf(context).scale(14) / 14,
                spacing: StyleString.safeSpace)
            : ctr.crossAxisCount.value;
        final width = _isDesktop
            ? constraints.crossAxisExtent -
                (crossAxisCount - 1) * StyleString.safeSpace
            : Get.size.width;
        double mainAxisExtent =
            (width / crossAxisCount / StyleString.aspectRatio) +
                (crossAxisCount == 1
                    ? 68
                    : MediaQuery.textScalerOf(context).scale(86));
        final gridContext = context;
        final rows = (constraints.remainingPaintExtent /
                (mainAxisExtent + StyleString.safeSpace))
            .ceil();
        _visibleSlots = rows * crossAxisCount;
        final cardWidth = (constraints.crossAxisExtent -
                (crossAxisCount - 1) * StyleString.safeSpace) /
            crossAxisCount;
        _pixelHeight = (cardWidth / StyleString.aspectRatio).cacheSize(context);
        return SliverGrid(
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            // 行间距
            mainAxisSpacing: StyleString.safeSpace,
            // 列间距
            crossAxisSpacing: StyleString.safeSpace,
            // 列数
            crossAxisCount: crossAxisCount,
            mainAxisExtent: mainAxisExtent,
          ),
          delegate: SliverChildBuilderDelegate(
            (BuildContext context, int index) {
              if (index == 0 && videoList!.isNotEmpty) {
                StartupMetrics.trackCardsFrame(
                    grid: gridContext,
                    visible: (rows * crossAxisCount)
                        .clamp(0, videoList.length as int),
                    cached: _rcmdController.showingCache);
              }
              return videoList!.isNotEmpty
                  ? VideoCardV(
                      cardWidth: cardWidth,
                      deferCover: _deferCovers,
                      videoItem: videoList[index],
                      crossAxisCount: crossAxisCount,
                      blockUserCb: (mid) => ctr.blockUserCb(mid),
                    )
                  : const VideoCardVSkeleton();
            },
            childCount: videoList!.isNotEmpty ? videoList!.length : 10,
          ),
        );
      });
    });
  }
}
