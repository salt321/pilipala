import 'package:flutter_test/flutter_test.dart';
import 'package:pilipala/models/common/nav_bar_config.dart';
import 'package:pilipala/pages/dynamics/index.dart';
import 'package:pilipala/pages/media/index.dart';

void main() {
  test('未配置与旧默认顺序都采用首页动态排行榜我的', () {
    expect(resolveNavigationOrder(null), [0, 2, 1, 3]);
    expect(resolveNavigationOrder([0, 1, 2, 3]), [0, 2, 1, 3]);
    final tabs = resolveNavigationOrder(null).map(
        (id) => defaultNavigationBars.firstWhere((tab) => tab['id'] == id));
    expect(tabs.map((tab) => tab['label']), ['首页', '动态', '排行榜', '我的']);
  });

  test('保留自定义及隐藏标签配置，不修改输入列表', () {
    final stored = [3, 0, 2];
    final result = resolveNavigationOrder(stored);
    expect(result, stored);
    result.removeLast();
    expect(stored, [3, 0, 2]);
  });

  test('改序后页面ID及原媒体功能入口保持稳定', () {
    expect(defaultNavigationBars.firstWhere((tab) => tab['id'] == 2)['page'],
        isA<DynamicsPage>());
    expect(defaultNavigationBars.firstWhere((tab) => tab['id'] == 3)['page'],
        isA<MediaPage>());
  });
}
