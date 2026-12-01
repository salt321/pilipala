import 'dart:async';

import 'package:flutter/material.dart';
import 'package:pilipala/common/widgets/desktop_page_frame.dart';
import 'package:pilipala/common/widgets/desktop_shell.dart';
import 'package:pilipala/pages/mine/controller.dart';
import 'package:get/get.dart';
import 'package:pilipala/common/widgets/network_img_layer.dart';
import 'package:pilipala/models/user/fav_folder.dart';
import 'package:pilipala/pages/media/index.dart';
import 'package:pilipala/utils/utils.dart';

class MediaPage extends StatefulWidget {
  const MediaPage({super.key});

  @override
  State<MediaPage> createState() => _MediaPageState();
}

class _MediaPageState extends State<MediaPage>
    with AutomaticKeepAliveClientMixin, WidgetsBindingObserver {
  late MediaController mediaController;
  late Future _futureBuilderFuture;
  late MineController _account;
  StreamSubscription<int>? _loginSubscription;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    mediaController = Get.isRegistered<MediaController>()
        ? Get.find<MediaController>()
        : Get.put(MediaController());
    _account = Get.isRegistered<MineController>()
        ? Get.find<MineController>()
        : Get.put(MineController());
    _futureBuilderFuture = mediaController.queryFavFolder();
    _refreshAccount();
    _loginSubscription = _account.sessionRevision.listen((_) {
      if (!mounted) return;
      setState(() => _futureBuilderFuture = mediaController.queryFavFolder());
    });
  }

  Future<void> _refreshAccount() async {
    await _account.queryUserInfo();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _refreshAccount();
  }

  @override
  void dispose() {
    _loginSubscription?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return DesktopPageFrame(
        child: Scaffold(
      appBar: AppBar(
          title: const Text('我的'),
          centerTitle: !DesktopShell.supported,
          actions: [
            if (DesktopShell.supported)
              IconButton(
                  tooltip: '刷新账号和收藏',
                  onPressed: () {
                    setState(() => _futureBuilderFuture =
                        mediaController.queryFavFolder());
                    _refreshAccount();
                  },
                  icon: const Icon(Icons.refresh))
          ],
          automaticallyImplyLeading: false),
      body: DesktopShell.supported
          ? _desktopBody(context)
          : RefreshIndicator(
              onRefresh: () async {
                final task = mediaController.queryFavFolder();
                setState(() => _futureBuilderFuture = task);
                await Future.wait([task, _refreshAccount()]);
              },
              child: SingleChildScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                controller: mediaController.scrollController,
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Obx(() => _accountHeader(context)),
                      Obx(() => _account.refreshError.value.isEmpty
                          ? const SizedBox.shrink()
                          : Padding(
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 20),
                              child: Text(_account.refreshError.value,
                                  style: TextStyle(
                                      color: Theme.of(context)
                                          .colorScheme
                                          .error)))),
                      const SizedBox(height: 20),
                      _featureGrid(context),
                      Obx(() => mediaController.userLogin.value
                          ? favFolder(mediaController, context)
                          : const SizedBox.shrink()),
                      Container(
                        margin: const EdgeInsets.all(16),
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                            color: Theme.of(context)
                                .colorScheme
                                .surfaceContainerLow,
                            borderRadius: BorderRadius.circular(12)),
                        child: const Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('创作中心',
                                  style: TextStyle(
                                      fontSize: 16,
                                      fontWeight: FontWeight.w600)),
                              SizedBox(height: 8),
                              Text('暂未开放'),
                            ]),
                      ),
                      const Divider(height: 24),
                      ListTile(
                        leading: const Icon(Icons.settings_outlined),
                        title: const Text('设置'),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () =>
                            Get.toNamed('/setting', preventDuplicates: false),
                      ),
                      SizedBox(
                          height: MediaQuery.paddingOf(context).bottom +
                              kBottomNavigationBarHeight),
                    ]),
              ),
            ),
    ));
  }

  Widget _desktopBody(BuildContext context) {
    return LayoutBuilder(builder: (context, constraints) {
      final account = Card(
        elevation: 0,
        color: Theme.of(context).colorScheme.surfaceContainerLow,
        child: Padding(
            padding: const EdgeInsets.only(bottom: 20),
            child: Column(children: [
              Obx(() => _accountHeader(context)),
              Obx(() => _account.refreshError.value.isEmpty
                  ? const SizedBox()
                  : Padding(
                      padding: const EdgeInsets.all(16),
                      child: Text(_account.refreshError.value,
                          style: TextStyle(
                              color: Theme.of(context).colorScheme.error)))),
            ])),
      );
      final library =
          Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const Padding(
            padding: EdgeInsets.all(16),
            child: Text('我的内容',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600))),
        _featureGrid(context),
        Obx(() => mediaController.userLogin.value
            ? favFolder(mediaController, context)
            : const SizedBox()),
        const Divider(height: 32),
        const ListTile(
            title: Text('创作中心'),
            subtitle: Text('暂未开放'),
            leading: Icon(Icons.edit_note)),
        ListTile(
            leading: const Icon(Icons.settings_outlined),
            title: const Text('设置'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => Get.toNamed('/setting', preventDuplicates: false)),
      ]);
      return SingleChildScrollView(
        controller: mediaController.scrollController,
        padding: const EdgeInsets.all(16),
        child: constraints.maxWidth >= 900
            ? Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                SizedBox(width: 320, child: account),
                const SizedBox(width: 24),
                Expanded(child: library)
              ])
            : Column(children: [account, const SizedBox(height: 16), library]),
      );
    });
  }

  Widget _accountHeader(BuildContext context) {
    final user = _account.userInfo.value;
    final loggedIn = _account.userLogin.value;
    final stat = _account.userStat.value;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
      child: Column(children: [
        InkWell(
          onTap: () => _account.onLogin(),
          borderRadius: BorderRadius.circular(12),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Row(children: [
              if (loggedIn && user.face?.isNotEmpty == true)
                NetworkImgLayer(
                    src: user.face, type: 'avatar', width: 64, height: 64)
              else
                const CircleAvatar(
                    radius: 32, child: Icon(Icons.person_outline, size: 34)),
              const SizedBox(width: 16),
              Expanded(
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                    Text(loggedIn ? user.uname ?? '我的账号' : '点击登录',
                        style: Theme.of(context).textTheme.titleLarge,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis),
                    const SizedBox(height: 8),
                    Text(
                        loggedIn
                            ? 'LV${user.levelInfo?.currentLevel ?? 0}  ·  硬币 ${user.money ?? "—"}'
                            : '登录后查看账号资料',
                        style: Theme.of(context).textTheme.bodySmall),
                  ])),
              const SizedBox(width: 8),
              const Icon(Icons.chevron_right),
            ]),
          ),
        ),
        const SizedBox(height: 12),
        Row(children: [
          _statItem(context, '动态', loggedIn ? stat.dynamicCount : null,
              () => _account.pushDynamic()),
          _statDivider(context),
          _statItem(context, '关注', loggedIn ? stat.following : null,
              () => _account.pushFollow()),
          _statDivider(context),
          _statItem(context, '粉丝', loggedIn ? stat.follower : null,
              () => _account.pushFans()),
        ]),
      ]),
    );
  }

  Widget _statItem(
      BuildContext context, String label, int? count, VoidCallback onTap) {
    return Expanded(
        child: InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Column(children: [
          Text(count?.toString() ?? '—',
              style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 4),
          Text(label, style: Theme.of(context).textTheme.bodyMedium),
        ]),
      ),
    ));
  }

  Widget _statDivider(BuildContext context) {
    return SizedBox(
      width: 1,
      height: 28,
      child: ColoredBox(
        color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.08),
      ),
    );
  }

  Widget _featureGrid(BuildContext context) {
    // Wrap 允许文字增大后自然增高，不用固定高度截断功能名称。
    return LayoutBuilder(builder: (context, constraints) {
      final columns = constraints.maxWidth < 360 ||
              MediaQuery.textScalerOf(context).scale(14) > 20
          ? 3
          : 4;
      return Wrap(children: [
        for (final item in mediaController.list)
          SizedBox(
            width: constraints.maxWidth / columns,
            child: InkWell(
              onTap: () => item['onTap'](),
              child: Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 8, vertical: 18),
                child: Column(children: [
                  Icon(item['icon'],
                      size: 30, color: Theme.of(context).colorScheme.primary),
                  const SizedBox(height: 10),
                  Text(item['title'], textAlign: TextAlign.center),
                ]),
              ),
            ),
          ),
      ]);
    });
  }

  Widget favFolder(mediaController, context) {
    return Column(
      children: [
        Divider(
          height: 35,
          color: Theme.of(context).dividerColor.withOpacity(0.1),
        ),
        ListTile(
          onTap: () => Get.toNamed('/fav'),
          leading: null,
          dense: true,
          title: Padding(
            padding: const EdgeInsets.only(left: 10),
            child: Obx(
              () => Text.rich(
                TextSpan(
                  children: [
                    TextSpan(
                      text: '收藏夹 ',
                      style: TextStyle(
                          fontSize:
                              Theme.of(context).textTheme.titleMedium!.fontSize,
                          fontWeight: FontWeight.bold),
                    ),
                    if (mediaController.favFolderData.value.count != null)
                      TextSpan(
                        text: mediaController.favFolderData.value.count
                            .toString(),
                        style: TextStyle(
                          fontSize:
                              Theme.of(context).textTheme.titleSmall!.fontSize,
                          color: Theme.of(context).colorScheme.primary,
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
          trailing: IconButton(
            onPressed: () {
              setState(() {
                _futureBuilderFuture = mediaController.queryFavFolder();
              });
            },
            icon: const Icon(
              Icons.refresh,
              size: 20,
            ),
          ),
        ),
        // const SizedBox(height: 10),
        SizedBox(
          width: double.infinity,
          height: MediaQuery.textScalerOf(context).scale(200),
          child: FutureBuilder(
              future: _futureBuilderFuture,
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.done) {
                  if (snapshot.data == null) {
                    return const SizedBox();
                  }
                  Map data = snapshot.data as Map;
                  if (data['status']) {
                    return Obx(() {
                      List favFolderList =
                          mediaController.favFolderData.value.list ?? [];
                      int favFolderCount =
                          mediaController.favFolderData.value.count ?? 0;
                      bool flag = favFolderCount > favFolderList.length;
                      return ListView.builder(
                        itemCount: favFolderList.length + (flag ? 1 : 0),
                        itemBuilder: (context, index) {
                          if (flag && index == favFolderList.length) {
                            return Padding(
                                padding: const EdgeInsets.only(
                                    right: 14, bottom: 35),
                                child: Center(
                                  child: IconButton(
                                    style: ButtonStyle(
                                      padding: MaterialStateProperty.all(
                                          EdgeInsets.zero),
                                      backgroundColor:
                                          MaterialStateProperty.resolveWith(
                                              (states) {
                                        return Theme.of(context)
                                            .colorScheme
                                            .primaryContainer
                                            .withOpacity(0.5);
                                      }),
                                    ),
                                    onPressed: () => Get.toNamed('/fav'),
                                    icon: Icon(
                                      Icons.arrow_forward_ios,
                                      size: 18,
                                      color:
                                          Theme.of(context).colorScheme.primary,
                                    ),
                                  ),
                                ));
                          } else {
                            return FavFolderItem(
                                item: favFolderList[index], index: index);
                          }
                        },
                        scrollDirection: Axis.horizontal,
                      );
                    });
                  } else {
                    return SizedBox(
                      height: 160,
                      child: Center(child: Text(data['msg'])),
                    );
                  }
                } else {
                  // 骨架屏
                  return const SizedBox();
                }
              }),
        ),
      ],
    );
  }
}

class FavFolderItem extends StatelessWidget {
  const FavFolderItem({super.key, this.item, this.index});
  final FavFolderItemData? item;
  final int? index;
  @override
  Widget build(BuildContext context) {
    String heroTag = Utils.makeHeroTag(item!.fid);

    return Container(
      margin: EdgeInsets.only(left: index == 0 ? 20 : 0, right: 14),
      child: GestureDetector(
        onTap: () => Get.toNamed('/favDetail', arguments: item, parameters: {
          'mediaId': item!.id.toString(),
          'heroTag': heroTag,
          'isOwner': '1',
        }),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.start,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(height: 12),
            Container(
              width: 180,
              height: 110,
              margin: const EdgeInsets.only(bottom: 8),
              clipBehavior: Clip.hardEdge,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(12),
                color: Theme.of(context).colorScheme.onInverseSurface,
                boxShadow: [
                  BoxShadow(
                    color: Theme.of(context).colorScheme.onInverseSurface,
                    offset: const Offset(4, -12), // 阴影与容器的距离
                    blurRadius: 0.0, // 高斯的标准偏差与盒子的形状卷积。
                    spreadRadius: 0.0, // 在应用模糊之前，框应该膨胀的量。
                  ),
                ],
              ),
              child: LayoutBuilder(
                builder: (context, BoxConstraints box) {
                  return Hero(
                    tag: heroTag,
                    child: NetworkImgLayer(
                      src: item!.cover,
                      width: box.maxWidth,
                      height: box.maxHeight,
                    ),
                  );
                },
              ),
            ),
            Text(
              ' ${item!.title}',
              overflow: TextOverflow.fade,
              maxLines: 1,
            ),
            Text(
              ' 共${item!.mediaCount}条视频',
              style: Theme.of(context)
                  .textTheme
                  .labelSmall!
                  .copyWith(color: Theme.of(context).colorScheme.outline),
            )
          ],
        ),
      ),
    );
  }
}
