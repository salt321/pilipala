import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pilipala/pages/video/detail/widgets/desktop_queue_panel.dart';

void main() {
  testWidgets('narrow queue supports large text with pagination actions',
      (tester) async {
    await tester.pumpWidget(MaterialApp(
        home: MediaQuery(
            data: const MediaQueryData(textScaler: TextScaler.linear(2)),
            child: Scaffold(
                body: SizedBox(
                    width: 360,
                    height: 540,
                    child: DesktopQueuePanel(
                        count: 1000,
                        current: 0,
                        revision: 0,
                        busy: false,
                        title: '很长的播放列表名称用于检查窄侧栏显示',
                        resumeProgress: true,
                        onResume: () {},
                        onLock: () {},
                        onLoadMore: () {},
                        itemAt: (i) =>
                            ('$i', '这是一个有很长标题的测试视频 $i', '作者名称 · 缓存视频'),
                        onPlay: (_) {},
                        onNext: (_) {},
                        onEdit: (_) {}))))));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });
  testWidgets(
      'queue is virtualized and exposes reorder and play-next callbacks',
      (tester) async {
    var built = 0;
    List<int>? order;
    int? next;
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: SizedBox(
                width: 400,
                child: DesktopQueuePanel(
                    count: 10000,
                    current: 0,
                    revision: 0,
                    busy: false,
                    title: '播放列表',
                    resumeProgress: true,
                    onResume: () {},
                    itemAt: (i) {
                      built++;
                      return ('$i', '视频 $i', '在线 / 缓存');
                    },
                    onPlay: (_) {},
                    onNext: (i) => next = i,
                    onEdit: (v) => order = v)))));
    expect(built, lessThan(30));
    expect(find.text('视频 9999'), findsNothing);
    tester
        .widget<ReorderableListView>(find.byType(ReorderableListView))
        .onReorder(2, 1);
    expect(order!.take(3), [0, 2, 1]);
    await tester.tap(find.byTooltip('下一首播放').at(1));
    expect(next, 1);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('batch removal requires confirmation and retains playing item',
      (tester) async {
    List<int>? order;
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: SizedBox(
                width: 400,
                child: DesktopQueuePanel(
                    count: 3,
                    current: 1,
                    revision: 0,
                    busy: false,
                    title: '播放列表',
                    resumeProgress: true,
                    onResume: () {},
                    itemAt: (i) => ('$i', '视频 $i', '在线'),
                    onPlay: (_) {},
                    onNext: (_) {},
                    onEdit: (v) => order = v)))));
    await tester.tap(find.text('全选'));
    await tester.pump();
    await tester.tap(find.text('移除'));
    await tester.pumpAndSettle();
    expect(order, isNull);
    expect(find.text('移除 2 项？'), findsOneWidget);
    await tester.tap(find.widgetWithText(TextButton, '移除').last);
    await tester.pumpAndSettle();
    expect(order, [1]);
    await tester.pumpWidget(const SizedBox());
  });
}
