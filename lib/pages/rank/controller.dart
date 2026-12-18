import 'dart:async';

import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:hive/hive.dart';
import 'package:pilipala/models/common/rank_type.dart';
import 'package:pilipala/pages/rank/zone/index.dart';
import 'package:pilipala/utils/storage.dart';

class RankController extends GetxController with GetTickerProviderStateMixin {
  late RxList tabs = [].obs;
  RxInt initialIndex = 0.obs;
  late TabController tabController;
  late List<Widget> tabsPageList;
  Box setting = GStrorage.setting;
  late final StreamController<bool> searchBarStream =
      StreamController<bool>.broadcast();

  @override
  void onInit() {
    super.onInit();
    // 进行tabs配置
    setTabConfig();
  }

  ZoneController? get _currentZone {
    final tag = (tabsPageList[tabController.index] as ZonePage).rid.toString();
    return Get.isRegistered<ZoneController>(tag: tag)
        ? Get.find<ZoneController>(tag: tag)
        : null;
  }

  void onRefresh() {
    _currentZone?.onRefresh();
  }

  void animateToTop() {
    _currentZone?.animateToTop();
  }

  void setTabConfig() async {
    tabs.value = tabsConfig;
    initialIndex.value = 0;
    tabsPageList = tabs.map<Widget>((e) => e['page']).toList();

    tabController = TabController(
      initialIndex: initialIndex.value,
      length: tabs.length,
      vsync: this,
    );
  }

  @override
  void onClose() {
    searchBarStream.close();
    super.onClose();
  }
}
