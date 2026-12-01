import 'package:easy_debounce/easy_throttle.dart';
import 'package:flutter/material.dart';
import 'package:pilipala/common/widgets/desktop_refresh_button.dart';
import 'package:pilipala/common/widgets/desktop_shell.dart';
import 'package:get/get.dart';
import 'package:pilipala/common/skeleton/video_card_h.dart';
import 'package:pilipala/common/widgets/http_error.dart';
import 'package:pilipala/pages/fav/index.dart';
import 'package:pilipala/pages/fav/widgets/item.dart';
import 'package:pilipala/utils/route_push.dart';

class FavPage extends StatefulWidget {
  const FavPage({super.key});

  @override
  State<FavPage> createState() => _FavPageState();
}

class _FavPageState extends State<FavPage> {
  final FavController _favController = Get.put(FavController());
  late Future _futureBuilderFuture;
  late ScrollController scrollController;
  late VoidCallback _scrollListener;

  @override
  void initState() {
    super.initState();
    _futureBuilderFuture = _favController.queryFavFolder();
    scrollController = _favController.scrollController;
    _scrollListener = () {
      if (scrollController.position.pixels >=
          scrollController.position.maxScrollExtent - 300) {
        EasyThrottle.throttle('history', const Duration(seconds: 1), () {
          _favController.onLoad();
        });
      }
    };
    scrollController.addListener(_scrollListener);
  }

  @override
  void dispose() {
    scrollController.removeListener(_scrollListener);
    super.dispose();
  }

  Future<void> _refreshFolders() async {
    if (!mounted) return;
    final future = _favController.queryFavFolder();
    setState(() => _futureBuilderFuture = future);
    await future;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        centerTitle: false,
        titleSpacing: 0,
        title: Obx(() => Text(
              '${_favController.isOwner.value ? '我' : 'Ta'}的收藏',
              style: Theme.of(context).textTheme.titleMedium,
            )),
        actions: [
          if (DesktopShell.supported)
            DesktopRefreshButton(onRefresh: _refreshFolders, tooltip: '刷新收藏夹'),
          Obx(() => !_favController.isOwner.value
              ? IconButton(
                  onPressed: () =>
                      Get.toNamed('/subscription?mid=${_favController.mid}'),
                  icon: const Icon(Icons.subscriptions_outlined, size: 21),
                  tooltip: 'Ta的订阅',
                )
              : const SizedBox.shrink()),

          // 新建收藏夹
          Obx(() => _favController.isOwner.value
              ? IconButton(
                  onPressed: () async {
                    await Get.toNamed('/favEdit');
                    await _refreshFolders();
                  },
                  icon: const Icon(Icons.add_outlined),
                  tooltip: '新建收藏夹',
                )
              : const SizedBox.shrink()),
          Obx(() {
            final folders = _favController.favFolderList;
            final mediaId = folders.isNotEmpty ? folders.first.id : null;
            return IconButton(
              onPressed: mediaId == null
                  ? null
                  : () =>
                      Get.toNamed('/favSearch?searchType=1&mediaId=$mediaId'),
              icon: const Icon(Icons.search_outlined),
            );
          }),
          const SizedBox(width: 14),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _refreshFolders,
        child: _buildBody(),
      ),
    );
  }

  Widget _buildBody() {
    return FutureBuilder(
      future: _futureBuilderFuture,
      builder: (context, snapshot) {
        if (_favController.favFolderList.isNotEmpty) {
          return Obx(() => CustomScrollView(
                controller: scrollController,
                physics: const AlwaysScrollableScrollPhysics(),
                slivers: [
                  if (_favController.loading.value)
                    const SliverToBoxAdapter(child: LinearProgressIndicator()),
                  SliverList(
                      delegate: SliverChildBuilderDelegate(
                          (context, index) => FavItem(
                              favFolderItem:
                                  _favController.favFolderList[index],
                              isOwner: _favController.isOwner.value),
                          childCount: _favController.favFolderList.length)),
                  if (_favController.loadError.value.isNotEmpty)
                    SliverToBoxAdapter(
                        child: ListTile(
                            title: Text(_favController.loadError.value),
                            trailing: TextButton(
                                onPressed: _refreshFolders,
                                child: const Text('重试')))),
                ],
              ));
        }
        if (snapshot.connectionState == ConnectionState.done) {
          final Map? data = snapshot.data is Map ? snapshot.data as Map : null;
          if (data != null && data['status']) {
            return Obx(
              () => _favController.favFolderList.isEmpty
                  ? const CustomScrollView(
                      physics: AlwaysScrollableScrollPhysics(),
                      slivers: [
                        SliverFillRemaining(
                          hasScrollBody: false,
                          child: Center(child: Text('暂无公开收藏夹')),
                        ),
                      ],
                    )
                  : ListView.builder(
                      controller: scrollController,
                      itemCount: _favController.favFolderList.length,
                      itemBuilder: (context, index) {
                        return FavItem(
                          favFolderItem: _favController.favFolderList[index],
                          isOwner: _favController.isOwner.value,
                        );
                      },
                    ),
            );
          } else {
            return CustomScrollView(
              physics: const AlwaysScrollableScrollPhysics(),
              slivers: [
                HttpError(
                  errMsg: data?['msg'] ?? '请求异常',
                  btnText: data?['code'] == -101 ? '去登录' : null,
                  fn: () async {
                    if (data?['code'] == -101) {
                      await RoutePush.loginRedirectPush();
                      await _refreshFolders();
                    } else {
                      await _refreshFolders();
                    }
                  },
                ),
              ],
            );
          }
        } else {
          // 骨架屏
          return ListView.builder(
            itemBuilder: (context, index) {
              return const VideoCardHSkeleton();
            },
            itemCount: 10,
          );
        }
      },
    );
  }
}
