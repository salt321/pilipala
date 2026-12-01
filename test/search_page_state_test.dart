import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:pilipala/models/common/search_type.dart';
import 'package:pilipala/pages/search_panel/controller.dart';
import 'package:pilipala/pages/search_panel/view.dart';

// 仅替代网络请求，保留真实页面注册和销毁逻辑。
class _SearchController extends SearchPanelController {
  _SearchController()
      : super(keyword: 'same', searchType: SearchType.bili_user);
  int requests = 0;

  @override
  Future onSearch({type = 'init'}) async {
    requests++;
    return {'status': true};
  }
}

void main() {
  tearDown(() => Get.reset());

  testWidgets('同关键词不同页面隔离，重建保留筛选和分页，销毁不影响另一页', (tester) async {
    final first = Get.put<SearchPanelController>(_SearchController(), tag: 'a')
        as _SearchController;
    final second = Get.put<SearchPanelController>(_SearchController(), tag: 'b')
        as _SearchController;

    Widget host({bool showFirst = true}) => GetMaterialApp(
          home: Scaffold(
            body: Row(children: [
              if (showFirst)
                const Expanded(
                  key: ValueKey('a'),
                  child: SearchPanel(
                    keyword: 'same',
                    searchType: SearchType.bili_user,
                    tag: 'a',
                  ),
                ),
              const Expanded(
                key: ValueKey('b'),
                child: SearchPanel(
                  keyword: 'same',
                  searchType: SearchType.bili_user,
                  tag: 'b',
                ),
              ),
            ]),
          ),
        );

    await tester.pumpWidget(host());
    await tester.pumpAndSettle();
    first.order.value = 'click';
    first.duration.value = 3;
    first.page.value = 7;
    await tester.pumpWidget(host());
    await tester.pumpAndSettle();
    expect(first.requests, 1);
    expect(second.requests, 1);
    expect(first.order.value, 'click');
    expect(first.duration.value, 3);
    expect(first.page.value, 7);
    expect(second.page.value, 1);
    expect(second.duration.value, 0);
    expect(identical(first.scrollController, second.scrollController), false);

    await tester.pumpWidget(host(showFirst: false));
    await tester.pumpAndSettle();
    expect(first.isClosed, true);
    expect(second.isClosed, false);
    expect(Get.isRegistered<SearchPanelController>(tag: 'a'), false);
    expect(second.requests, 1);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });
}
