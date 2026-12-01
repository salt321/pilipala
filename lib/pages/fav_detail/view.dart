import 'dart:async';

import 'package:easy_debounce/easy_throttle.dart';
import 'package:flutter/material.dart';
import 'package:pilipala/common/widgets/desktop_refresh_button.dart';
import 'package:pilipala/common/widgets/desktop_shell.dart';
import 'package:get/get.dart';
import 'package:pilipala/common/skeleton/video_card_h.dart';
import 'package:pilipala/common/widgets/http_error.dart';
import 'package:pilipala/common/widgets/network_img_layer.dart';
import 'package:pilipala/common/widgets/no_data.dart';
import 'package:pilipala/pages/fav_detail/index.dart';

import 'widget/fav_video_card.dart';

class FavDetailPage extends StatefulWidget {
  const FavDetailPage({super.key});

  @override
  State<FavDetailPage> createState() => _FavDetailPageState();
}

class _FavDetailPageState extends State<FavDetailPage> {
  late final ScrollController _controller = ScrollController();
  late final String _controllerTag = 'fav_detail_${identityHashCode(this)}';
  late final FavDetailController _favDetailController =
      Get.put(FavDetailController(), tag: _controllerTag);
  late StreamController<bool> titleStreamC =
      StreamController<bool>.broadcast(); // a
  Future? _futureBuilderFuture;
  late String mediaId;
  Future<void> _reloadContents({bool retry = false}) async {
    if (!mounted) return;
    final future = retry
        ? _favDetailController.retryContents()
        : _favDetailController.refreshFavContents();
    setState(() => _futureBuilderFuture = future);
    await future;
  }

  @override
  void initState() {
    super.initState();
    mediaId = Get.parameters['mediaId']!;
    _futureBuilderFuture = _favDetailController.queryUserFavFolderDetail();
    _controller.addListener(
      () {
        if (_controller.offset > 160) {
          titleStreamC.add(true);
        } else if (_controller.offset <= 160) {
          titleStreamC.add(false);
        }

        if (_controller.position.pixels >=
            _controller.position.maxScrollExtent - 200) {
          EasyThrottle.throttle('favDetail', const Duration(seconds: 1), () {
            _favDetailController.onLoad();
          });
        }
      },
    );
  }

  @override
  void dispose() {
    Get.delete<FavDetailController>(tag: _controllerTag);
    _controller.dispose();
    titleStreamC.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: RefreshIndicator(
          onRefresh: _reloadContents,
          child: CustomScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            controller: _controller,
            slivers: [
              SliverAppBar(
                expandedHeight: 260 - MediaQuery.of(context).padding.top,
                pinned: true,
                titleSpacing: 0,
                title: StreamBuilder(
                  stream: titleStreamC.stream.distinct(),
                  initialData: false,
                  builder: (context, AsyncSnapshot snapshot) {
                    return AnimatedOpacity(
                      opacity: snapshot.data ? 1 : 0,
                      curve: Curves.easeOut,
                      duration: const Duration(milliseconds: 500),
                      child: Row(
                        children: [
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Obx(
                                () => Text(
                                  _favDetailController.title.value,
                                  style:
                                      Theme.of(context).textTheme.titleMedium,
                                ),
                              ),
                              Obx(
                                () => Text(
                                  '共${_favDetailController.mediaCount}条视频',
                                  style:
                                      Theme.of(context).textTheme.labelMedium,
                                ),
                              )
                            ],
                          )
                        ],
                      ),
                    );
                  },
                ),
                actions: [
                  if (DesktopShell.supported)
                    DesktopRefreshButton(
                        onRefresh: _reloadContents, tooltip: '刷新收藏夹内容'),
                  IconButton(
                    onPressed: () async {
                      var changed = false;
                      await Get.toNamed(
                          '/favSearch?searchType=0&mediaId=$mediaId',
                          arguments: {'onChanged': () => changed = true});
                      if (mounted && changed) await _reloadContents();
                    },
                    icon: const Icon(Icons.search_outlined),
                  ),
                  PopupMenuButton<String>(
                    icon: const Icon(Icons.more_vert_outlined),
                    position: PopupMenuPosition.under,
                    onSelected: (String type) {},
                    itemBuilder: (BuildContext context) =>
                        <PopupMenuEntry<String>>[
                      PopupMenuItem<String>(
                        onTap: () => _favDetailController.onEditFavFolder(),
                        value: 'edit',
                        child: const Text('编辑收藏夹'),
                      ),
                      PopupMenuItem<String>(
                        onTap: () => _favDetailController.onDelFavFolder(),
                        value: 'pause',
                        child: const Text('删除收藏夹'),
                      ),
                    ],
                  ),
                  const SizedBox(width: 14),
                ],
                flexibleSpace: FlexibleSpaceBar(
                  background: Container(
                    decoration: BoxDecoration(
                      border: Border(
                        bottom: BorderSide(
                          color: Theme.of(context)
                              .dividerColor
                              .withValues(alpha: 0.2),
                        ),
                      ),
                    ),
                    padding: EdgeInsets.only(
                        top: kTextTabBarHeight +
                            MediaQuery.of(context).padding.top +
                            30,
                        left: 20,
                        right: 20),
                    child: SizedBox(
                      height: 200,
                      child: Row(
                        // mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Hero(
                            tag: _favDetailController.heroTag,
                            child: NetworkImgLayer(
                              width: 180,
                              height: 110,
                              src: _favDetailController.item!.cover,
                            ),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.start,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const SizedBox(height: 4),
                                Obx(
                                  () => Text(
                                    _favDetailController.title.value,
                                    style: TextStyle(
                                        fontSize: Theme.of(context)
                                            .textTheme
                                            .titleMedium!
                                            .fontSize,
                                        fontWeight: FontWeight.bold),
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  _favDetailController.item!.upper!.name!,
                                  style: TextStyle(
                                      fontSize: Theme.of(context)
                                          .textTheme
                                          .labelSmall!
                                          .fontSize,
                                      color: Theme.of(context)
                                          .colorScheme
                                          .outline),
                                )
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.only(top: 15, bottom: 8, left: 14),
                  child: Obx(
                    () => Text(
                      '共${_favDetailController.mediaCount}条视频',
                      style: TextStyle(
                          fontSize:
                              Theme.of(context).textTheme.labelMedium!.fontSize,
                          color: Theme.of(context).colorScheme.outline,
                          letterSpacing: 1),
                    ),
                  ),
                ),
              ),
              FutureBuilder(
                future: _futureBuilderFuture,
                builder: (context, snapshot) {
                  if (snapshot.connectionState == ConnectionState.done ||
                      _favDetailController.favList.isNotEmpty) {
                    final Map data = snapshot.data is Map
                        ? snapshot.data as Map
                        : {'status': false, 'msg': '收藏内容加载失败'};
                    if (data['status'] == true ||
                        _favDetailController.favList.isNotEmpty) {
                      return Obx(
                        () => _favDetailController.favList.isEmpty
                            ? const NoData()
                            : SliverList(
                                delegate: SliverChildBuilderDelegate(
                                    (context, index) {
                                  return FavVideoCardH(
                                    videoItem:
                                        _favDetailController.favList[index],
                                    isOwner: _favDetailController.isOwner,
                                    callFn: () => _favDetailController
                                        .onCancelFav(_favDetailController
                                            .favList[index].id),
                                  );
                                },
                                    childCount:
                                        _favDetailController.favList.length),
                              ),
                      );
                    } else {
                      return HttpError(
                        errMsg: data['msg'],
                        fn: _reloadContents,
                      );
                    }
                  } else {
                    // 骨架屏
                    return SliverList(
                      delegate: SliverChildBuilderDelegate((context, index) {
                        return const VideoCardHSkeleton();
                      }, childCount: 10),
                    );
                  }
                },
              ),
              SliverToBoxAdapter(
                child: Container(
                  height: MediaQuery.of(context).padding.bottom + 60,
                  padding: EdgeInsets.only(
                      bottom: MediaQuery.of(context).padding.bottom),
                  child: Center(
                    child: Obx(
                      () => _favDetailController.loading.value
                          ? const CircularProgressIndicator()
                          : _favDetailController.loadError.value.isNotEmpty
                              ? TextButton(
                                  onPressed: () => _reloadContents(retry: true),
                                  child: Text(
                                      '${_favDetailController.loadError.value} · 重试'),
                                )
                              : Text(
                                  _favDetailController.loadingText.value,
                                  style: TextStyle(
                                      color:
                                          Theme.of(context).colorScheme.outline,
                                      fontSize: 13),
                                ),
                    ),
                  ),
                ),
              )
            ],
          )),
      floatingActionButton: Obx(
        () => _favDetailController.mediaCount > 0
            ? FloatingActionButton.extended(
                onPressed: _favDetailController.toViewPlayAll,
                label: const Text('整理并播放'),
                icon: const Icon(Icons.playlist_add_check),
              )
            : const SizedBox(),
      ),
    );
  }
}
