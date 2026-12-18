import 'package:flutter/material.dart';
import 'package:pilipala/common/widgets/desktop_shell.dart';
import 'package:get/get.dart';
import 'package:hive/hive.dart';
import 'package:pilipala/models/common/dynamic_badge_mode.dart';
import 'package:pilipala/pages/dynamics/index.dart';
import 'package:pilipala/pages/home/index.dart';
import 'package:pilipala/pages/media/index.dart';
import 'package:pilipala/pages/mine/controller.dart';
import 'package:pilipala/pages/rank/index.dart';
import 'package:pilipala/utils/event_bus.dart';
import 'package:pilipala/utils/feed_back.dart';
import 'package:pilipala/utils/storage.dart';
import './controller.dart';

class MainApp extends StatefulWidget {
  const MainApp({super.key});

  @override
  State<MainApp> createState() => _MainAppState();
}

class _MainAppState extends State<MainApp> with SingleTickerProviderStateMixin {
  final MainController _mainController = Get.put(MainController());
  late HomeController _homeController;
  MediaController? _mediaController;

  int? _lastSelectTime; //上次点击时间
  Box setting = GStrorage.setting;
  late bool enableMYBar;

  @override
  void initState() {
    super.initState();
    _lastSelectTime = DateTime.now().millisecondsSinceEpoch;
    _mainController.pageController =
        PageController(initialPage: _mainController.selectedIndex);
    enableMYBar = setting.get(SettingBoxKey.enableMYBar, defaultValue: true);
    controllerInit();
    if (DesktopShell.supported) {
      DesktopShell.onSelectTab = setIndex;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        DesktopShell.selectedIndex.value = _mainController.selectedIndex;
        DesktopShell.ready.value = true;
      });
    }
  }

  void setIndex(int value) async {
    if (DesktopShell.supported) {
      if (value < 0 || value >= _mainController.pages.length) return;
      _mainController.pageController.jumpToPage(value);
      if (_mainController.pages[value] is DynamicsPage) {
        _mainController.clearUnread();
      }
      // Desktop has explicit refresh controls; tab navigation preserves content.
      return;
    }
    feedBack();
    final reselected = value == _mainController.selectedIndex;
    _mainController.pageController.jumpToPage(value);
    var currentPage = _mainController.pages[value];
    if (currentPage is HomePage) {
      if (_homeController.flag) {
        // 单击返回顶部 双击并刷新
        if (DateTime.now().millisecondsSinceEpoch - _lastSelectTime! < 500) {
          _homeController.onRefresh();
        } else {
          _homeController.animateToTop();
        }
        _lastSelectTime = DateTime.now().millisecondsSinceEpoch;
      }
      _homeController.flag = true;
    } else {
      _homeController.flag = false;
    }

    // Let each page register its controller on first mount. Rapid repeat taps
    // may arrive before PageView has built the newly selected page.
    if (reselected &&
        currentPage is RankPage &&
        Get.isRegistered<RankController>()) {
      final rank = Get.find<RankController>();
      if (DateTime.now().millisecondsSinceEpoch - _lastSelectTime! < 500) {
        rank.onRefresh();
      } else {
        rank.animateToTop();
      }
      _lastSelectTime = DateTime.now().millisecondsSinceEpoch;
    }

    if (currentPage is DynamicsPage) {
      if (reselected && Get.isRegistered<DynamicsController>()) {
        final dynamics = Get.find<DynamicsController>();
        // 单击返回顶部 双击并刷新
        if (DateTime.now().millisecondsSinceEpoch - _lastSelectTime! < 500) {
          dynamics.onRefresh();
        } else {
          dynamics.animateToTop();
        }
        _lastSelectTime = DateTime.now().millisecondsSinceEpoch;
      }
      _mainController.clearUnread();
    }

    if (currentPage is MediaPage) {
      _mediaController!.queryFavFolder();
    }
  }

  void controllerInit() {
    _homeController = Get.put(HomeController());
    if (_mainController.pagesIds.contains(3)) {
      _mediaController = Get.put(MediaController());
    }
  }

  @override
  void dispose() async {
    if (DesktopShell.supported) DesktopShell.onSelectTab = null;
    await GStrorage.close();
    EventBus().off(EventName.loginEvent);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    Box localCache = GStrorage.localCache;
    final desktop = DesktopShell.supported;
    final statusBarHeight = MediaQuery.paddingOf(context).top;
    final size = MediaQuery.sizeOf(context);
    final sheetHeight = size.height - statusBarHeight - size.width * 9 / 16;
    if (localCache.get('sheetHeight') != sheetHeight) {
      localCache.put('sheetHeight', sheetHeight);
    }
    if (localCache.get('statusBarHeight') != statusBarHeight) {
      localCache.put('statusBarHeight', statusBarHeight);
    }
    return PopScope(
      canPop: false,
      onPopInvoked: (bool didPop) async {
        _mainController.onBackPressed(context);
      },
      child: Scaffold(
        extendBody: true,
        body: Row(children: [
          Expanded(
              child: Stack(
            children: [
              if (_mainController.enableGradientBg)
                Align(
                  alignment: Alignment.topLeft,
                  child: Opacity(
                    opacity: Theme.of(context).brightness == Brightness.dark
                        ? 0.3
                        : 0.6,
                    child: Container(
                      width: MediaQuery.of(context).size.width,
                      height: MediaQuery.of(context).size.height,
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                            colors: [
                              Theme.of(context)
                                  .colorScheme
                                  .primary
                                  .withOpacity(0.7),
                              Theme.of(context).colorScheme.surface,
                              Theme.of(context)
                                  .colorScheme
                                  .surface
                                  .withOpacity(0.3),
                            ],
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            stops: const [0.1, 0.3, 5]),
                      ),
                    ),
                  ),
                ),
              PageView(
                physics: const NeverScrollableScrollPhysics(),
                controller: _mainController.pageController,
                onPageChanged: (index) {
                  _mainController.selectedIndex = index;
                  if (desktop) {
                    DesktopShell.selectedIndex.value = index;
                    _mainController.saveDesktopPage(index);
                  }
                  if (_mainController.pages[index] is MediaPage &&
                      Get.isRegistered<MineController>()) {
                    Get.find<MineController>().queryUserInfo();
                  }
                  setState(() {});
                },
                children: _mainController.pages,
              ),
            ],
          )),
        ]),
        bottomNavigationBar: !desktop &&
                _mainController.navigationBars.length > 1
            ? StreamBuilder(
                stream: _mainController.hideTabBar
                    ? _mainController.bottomBarStream.stream.distinct()
                    : null,
                initialData: true,
                builder: (context, AsyncSnapshot snapshot) {
                  return AnimatedSlide(
                    curve: Curves.easeInOutCubicEmphasized,
                    duration: const Duration(milliseconds: 500),
                    offset: Offset(0, snapshot.data ? 0 : 1),
                    child: enableMYBar
                        ? Obx(
                            () => NavigationBar(
                              onDestinationSelected: (value) => setIndex(value),
                              selectedIndex: _mainController.selectedIndex,
                              destinations: <Widget>[
                                ..._mainController.navigationBars.map((e) {
                                  return NavigationDestination(
                                    icon: Badge(
                                      label: _mainController
                                                  .dynamicBadgeType.value ==
                                              DynamicBadgeMode.number
                                          ? Text(e['count'].toString())
                                          : null,
                                      padding:
                                          const EdgeInsets.fromLTRB(6, 0, 6, 0),
                                      isLabelVisible: _mainController
                                                  .dynamicBadgeType.value !=
                                              DynamicBadgeMode.hidden &&
                                          e['count'] > 0,
                                      child: e['icon'],
                                    ),
                                    selectedIcon: e['selectIcon'],
                                    label: e['label'],
                                  );
                                }).toList(),
                              ],
                            ),
                          )
                        : Obx(
                            () => BottomNavigationBar(
                              currentIndex: _mainController.selectedIndex,
                              type: BottomNavigationBarType.fixed,
                              onTap: (value) => setIndex(value),
                              iconSize: 16,
                              selectedFontSize: 12,
                              unselectedFontSize: 12,
                              items: [
                                ..._mainController.navigationBars.map((e) {
                                  return BottomNavigationBarItem(
                                    icon: Badge(
                                      label: _mainController
                                                  .dynamicBadgeType.value ==
                                              DynamicBadgeMode.number
                                          ? Text(e['count'].toString())
                                          : null,
                                      padding:
                                          const EdgeInsets.fromLTRB(6, 0, 6, 0),
                                      isLabelVisible: _mainController
                                                  .dynamicBadgeType.value !=
                                              DynamicBadgeMode.hidden &&
                                          e['count'] > 0,
                                      child: e['icon'],
                                    ),
                                    activeIcon: e['selectIcon'],
                                    label: e['label'],
                                  );
                                }).toList(),
                              ],
                            ),
                          ),
                  );
                },
              )
            : null,
      ),
    );
  }
}
