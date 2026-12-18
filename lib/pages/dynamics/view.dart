import 'dart:async';

import 'package:easy_debounce/easy_throttle.dart';
import 'package:flutter/material.dart';
import 'package:pilipala/common/widgets/desktop_page_frame.dart';
import 'package:pilipala/common/widgets/desktop_shell.dart';
import 'package:get/get.dart';
import 'package:hive/hive.dart';
import 'package:pilipala/common/skeleton/dynamic_card.dart';
import 'package:pilipala/common/widgets/http_error.dart';
import 'package:pilipala/common/widgets/network_img_layer.dart';
import 'package:pilipala/common/widgets/no_data.dart';
import 'package:pilipala/models/dynamics/result.dart';
import 'package:pilipala/utils/feed_back.dart';
import 'package:pilipala/utils/main_stream.dart';
import 'package:pilipala/utils/route_push.dart';
import 'package:pilipala/utils/storage.dart';

import '../mine/controller.dart';
import 'controller.dart';
import 'widgets/dynamic_panel.dart';
import 'widgets/up_panel.dart';
import 'widgets/desktop_layout.dart';

class DynamicsPage extends StatefulWidget {
  const DynamicsPage({super.key});

  @override
  State<DynamicsPage> createState() => _DynamicsPageState();
}

class _DynamicsPageState extends State<DynamicsPage>
    with AutomaticKeepAliveClientMixin {
  final DynamicsController _dynamicsController = Get.put(DynamicsController());
  final MineController mineController = Get.put(MineController());
  late Future _futureBuilderFuture;
  late Future _futureBuilderFutureUp;
  Box userInfoCache = GStrorage.userInfo;
  late ScrollController scrollController;
  late VoidCallback _scrollListener;
  StreamSubscription? _loginSubscription;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    final reuse = _dynamicsController.hasReusableFeed;
    _futureBuilderFuture = reuse
        ? Future.value({'status': true})
        : _dynamicsController.queryFollowDynamic();
    _futureBuilderFutureUp = reuse
        ? Future.value({'status': true})
        : _dynamicsController.queryFollowUp();
    scrollController = _dynamicsController.scrollController;
    _scrollListener = () {
      if (scrollController.position.pixels >=
          scrollController.position.maxScrollExtent - 200) {
        EasyThrottle.throttle('queryFollowDynamic', const Duration(seconds: 1),
            () {
          _dynamicsController.queryFollowDynamic(type: 'onLoad');
        });
      }
      handleScrollEvent(scrollController);
    };
    scrollController.addListener(_scrollListener);

    _loginSubscription = _dynamicsController.userLogin.listen((status) {
      if (mounted) {
        setState(() {
          _futureBuilderFuture = _dynamicsController.queryFollowDynamic();
          _futureBuilderFutureUp = _dynamicsController.queryFollowUp();
        });
      }
    });
  }

  @override
  void dispose() {
    scrollController.removeListener(_scrollListener);
    _loginSubscription?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    Widget peoplePanel() => FutureBuilder(
          future: _futureBuilderFutureUp,
          builder: (context, snapshot) {
            if (snapshot.connectionState == ConnectionState.done) {
              return Obx(() => SliverMainAxisGroup(slivers: [
                    if (snapshot.hasError ||
                        _dynamicsController.headerError.value.isNotEmpty)
                      SliverToBoxAdapter(
                          child: ListTile(
                        title: Text(snapshot.hasError
                            ? '顶部用户列表加载异常'
                            : _dynamicsController.headerError.value),
                        trailing: TextButton(
                            onPressed: () => setState(() {
                                  _futureBuilderFutureUp =
                                      _dynamicsController.queryFollowUp();
                                }),
                            child: const Text('重试')),
                      )),
                    UpPanel(
                      upData: _dynamicsController.upData.value,
                      desktopSidebar: DesktopShell.supported,
                    ),
                  ]));
            } else {
              return const SliverToBoxAdapter(
                  child: SizedBox(
                height: 90,
                child: UpPanelSkeleton(),
              ));
            }
          },
        );

    Widget feed() => _buildFeed(DesktopShell.supported ? null : peoplePanel());
    Widget filters() => Obx(() => Wrap(spacing: 8, runSpacing: 4, children: [
          for (final entry in {0: '全部', 1: '视频', 2: '番剧', 3: '专栏'}.entries)
            ChoiceChip(
                label: Text(entry.value),
                selected: _dynamicsController.initialValue.value == entry.key,
                onSelected: (_) => _dynamicsController.onSelectType(entry.key)),
        ]));
    return DesktopPageFrame(
        maxWidth: 1440,
        child: Scaffold(
          appBar: AppBar(
            elevation: 0,
            scrolledUnderElevation: 0,
            centerTitle: !DesktopShell.supported,
            automaticallyImplyLeading: false,
            actions: [
              if (DesktopShell.supported)
                IconButton(
                    tooltip: '刷新动态',
                    onPressed: () => _dynamicsController.onRefresh(),
                    icon: const Icon(Icons.refresh))
            ],
            title: Obx(() => Text(
                _dynamicsController.mid.value != -1
                    ? '${_dynamicsController.upInfo.value.uname ?? ""}的动态'
                    : (DesktopShell.supported ? '动态' : '关注'),
                style: const TextStyle(fontWeight: FontWeight.w600))),
            bottom: PreferredSize(
              preferredSize: const Size.fromHeight(48),
              child: DesktopShell.supported
                  ? Align(
                      alignment: Alignment.centerLeft,
                      child: Padding(
                          padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                          child: filters()))
                  : Obx(() => Padding(
                        padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
                        child: Row(children: [
                          for (final entry
                              in {0: '全部', 1: '视频', 2: '番剧', 3: '专栏'}.entries)
                            Expanded(
                                child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 2),
                                    child: TextButton(
                                        style: TextButton.styleFrom(
                                            backgroundColor: Theme.of(context)
                                                .colorScheme
                                                .surfaceContainerLow,
                                            foregroundColor: _dynamicsController
                                                        .initialValue.value ==
                                                    entry.key
                                                ? Theme.of(context)
                                                    .colorScheme
                                                    .primary
                                                : Theme.of(context)
                                                    .colorScheme
                                                    .onSurfaceVariant,
                                            shape: RoundedRectangleBorder(
                                                borderRadius:
                                                    BorderRadius.circular(4))),
                                        onPressed: () {
                                          feedBack();
                                          _dynamicsController
                                              .onSelectType(entry.key);
                                        },
                                        child: Text(entry.value)))),
                        ]),
                      )),
            ),
          ),
          body: DesktopShell.supported
              ? DesktopDynamicsLayout(
                  feed: feed(),
                  people: CustomScrollView(
                      key: const PageStorageKey('desktop-dynamic-people'),
                      slivers: [peoplePanel()]))
              : feed(),
        ));
  }

  Widget _buildFeed(Widget? header) => RefreshIndicator(
        onRefresh: () => _dynamicsController.onRefresh(),
        child: CustomScrollView(
          physics: const FeedScrollPhysics(),
          controller: _dynamicsController.scrollController,
          slivers: [
            if (header != null) header,
            FutureBuilder(
              future: _futureBuilderFuture,
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.done) {
                  if (snapshot.hasError) {
                    return HttpError(
                      errMsg: '动态页面异常\n'
                          '${snapshot.error.runtimeType}: ${snapshot.error}',
                      fn: () {
                        setState(() {
                          _futureBuilderFuture =
                              _dynamicsController.queryFollowDynamic();
                          _futureBuilderFutureUp =
                              _dynamicsController.queryFollowUp();
                        });
                      },
                    );
                  }
                  if (snapshot.data == null) {
                    return HttpError(
                      errMsg: '动态接口没有返回有效数据',
                      fn: () {
                        setState(() {
                          _futureBuilderFuture =
                              _dynamicsController.queryFollowDynamic();
                        });
                      },
                    );
                  }
                  Map? data = snapshot.data;
                  if (data != null && data['status']) {
                    List<DynamicItemModel> list =
                        _dynamicsController.dynamicsList;
                    return Obx(
                      () {
                        if (list.isEmpty) {
                          if (_dynamicsController.isLoadingDynamic.value) {
                            return skeleton();
                          } else {
                            return const NoData();
                          }
                        } else {
                          return SliverList(
                            delegate: SliverChildBuilderDelegate(
                              (context, index) {
                                return DynamicPanel(item: list[index]);
                              },
                              childCount: list.length,
                            ),
                          );
                        }
                      },
                    );
                  } else {
                    return HttpError(
                      errMsg: data?['msg'] ?? '请求异常',
                      btnText: data?['code'] == -101 ? '去登录' : null,
                      fn: () {
                        if (data?['code'] == -101) {
                          RoutePush.loginRedirectPush();
                        } else {
                          setState(() {
                            _futureBuilderFuture =
                                _dynamicsController.queryFollowDynamic();
                            _futureBuilderFutureUp =
                                _dynamicsController.queryFollowUp();
                          });
                        }
                      },
                    );
                  }
                } else {
                  // 骨架屏
                  return skeleton();
                }
              },
            ),
            const SliverToBoxAdapter(child: SizedBox(height: 40))
          ],
        ),
      );

  Widget skeleton() {
    return SliverList(
      delegate: SliverChildBuilderDelegate((context, index) {
        return const DynamicCardSkeleton();
      }, childCount: 5),
    );
  }
}
