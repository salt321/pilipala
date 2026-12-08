import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pilipala/common/widgets/transition_aware_tab.dart';

void main() {
  testWidgets('动画结束前不构建目标内容，返回保留文本状态', (tester) async {
    final tabs = TabController(length: 2, vsync: tester);
    var built = false;
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: TabBarView(
      controller: tabs,
      children: [
        TransitionAwareTab(
            controller: tabs,
            index: 0,
            builder: (_) => const TextField(key: ValueKey('input'))),
        TransitionAwareTab(
            controller: tabs,
            index: 1,
            builder: (_) {
              built = true;
              return const Text('评论内容');
            }),
      ],
    ))));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '保留内容');
    tabs.animateTo(1, duration: const Duration(milliseconds: 300));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(built, false);
    await tester.pumpAndSettle();
    expect(built, true);
    tabs.animateTo(0);
    await tester.pumpAndSettle();
    expect(find.text('保留内容'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    tabs.dispose();
    expect(tester.takeException(), isNull);
  });

  testWidgets('过渡中销毁不执行延后构建', (tester) async {
    final tabs = TabController(length: 2, vsync: tester);
    var built = false;
    await tester.pumpWidget(MaterialApp(
        home: TransitionAwareTab(
      controller: tabs,
      index: 1,
      builder: (_) {
        built = true;
        return const SizedBox();
      },
    )));
    tabs.animateTo(1);
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pumpWidget(const SizedBox());
    tabs.dispose();
    await tester.pumpAndSettle();
    expect(built, false);
    expect(tester.takeException(), isNull);
  });
}
