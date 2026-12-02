import 'package:flutter/material.dart';

import '../../pages/dynamics/index.dart';
import '../../pages/home/index.dart';
import '../../pages/media/index.dart';
import '../../pages/rank/index.dart';

// 页面 ID 保持不变，只调整展示顺序，兼容已有启动页设置。
const defaultNavigationOrder = <int>[0, 2, 1, 3];

/// Explicit startup preference changes take priority over the last desktop tab.
int resolveDesktopNavigationId(
    Object? stored, int startup, List<int> available) {
  if (available.isEmpty) return startup;
  if (stored is Map &&
      stored['startup'] == startup &&
      stored['page'] is int &&
      available.contains(stored['page'])) {
    return stored['page'] as int;
  }
  return available.contains(startup) ? startup : available.first;
}

List<int> resolveNavigationOrder(dynamic stored) {
  if (stored == null ||
      (stored is List &&
          stored.length == 4 &&
          stored[0] == 0 &&
          stored[1] == 1 &&
          stored[2] == 2 &&
          stored[3] == 3)) {
    return List<int>.of(defaultNavigationOrder);
  }
  return List<int>.from(stored as List);
}

List defaultNavigationBars = [
  {
    'id': 0,
    'icon': const Icon(
      Icons.home_outlined,
      size: 21,
    ),
    'selectIcon': const Icon(
      Icons.home,
      size: 21,
    ),
    'label': "首页",
    'count': 0,
    'page': const HomePage(),
  },
  {
    'id': 1,
    'icon': const Icon(
      Icons.trending_up,
      size: 21,
    ),
    'selectIcon': const Icon(
      Icons.trending_up_outlined,
      size: 21,
    ),
    'label': "排行榜",
    'count': 0,
    'page': const RankPage(),
  },
  {
    'id': 2,
    'icon': const Icon(
      Icons.motion_photos_on_outlined,
      size: 21,
    ),
    'selectIcon': const Icon(
      Icons.motion_photos_on,
      size: 21,
    ),
    'label': "动态",
    'count': 0,
    'page': const DynamicsPage(),
  },
  {
    'id': 3,
    'icon': const Icon(
      Icons.person_outline,
      size: 20,
    ),
    'selectIcon': const Icon(
      Icons.person,
      size: 21,
    ),
    'label': "我的",
    'count': 0,
    'page': const MediaPage(),
  }
];
