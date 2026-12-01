import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pilipala/pages/dynamics/widgets/desktop_layout.dart';

void main() {
  testWidgets(
      'resizing reflows people pane while retaining feed scroll position',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(1200, 760));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final scroll = ScrollController();
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: DesktopDynamicsLayout(
      feed: ListView.builder(
          key: const ValueKey('feed'),
          controller: scroll,
          itemExtent: 80,
          itemCount: 100,
          itemBuilder: (_, index) => Text('动态 $index')),
      people: ListView(children: const [Text('常访用户'), Text('直播用户')]),
    ))));
    await tester.pumpAndSettle();
    expect(find.text('常访用户'), findsOneWidget);
    expect(tester.getTopLeft(find.text('常访用户')).dx, greaterThan(800));
    scroll.jumpTo(640);
    await tester.pump();
    final position = scroll.position;
    await tester.binding.setSurfaceSize(const Size(760, 600));
    await tester.pumpAndSettle();
    expect(find.text('常访用户'), findsNothing);
    expect(find.text('展开常访与直播'), findsOneWidget);
    expect(scroll.offset, 640);
    expect(scroll.position, same(position));
    await tester.tap(find.text('展开常访与直播'));
    await tester.pumpAndSettle();
    expect(find.text('常访用户'), findsOneWidget);
    expect(tester.getTopLeft(find.byKey(const ValueKey('feed'))).dy, 240);
    expect(scroll.offset, 640);
    await tester.binding.setSurfaceSize(const Size(1400, 800));
    await tester.pumpAndSettle();
    expect(find.text('展开常访与直播'), findsNothing);
    expect(tester.getSize(find.byKey(const ValueKey('feed'))).width,
        lessThanOrEqualTo(900));
    expect(scroll.position, same(position));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    scroll.dispose();
  });

  testWidgets('narrow desktop with large fonts has no overflow',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(640, 480));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(const MaterialApp(
        home: MediaQuery(
      data: MediaQueryData(
          size: Size(640, 480), textScaler: TextScaler.linear(1.6)),
      child: Scaffold(
          body: DesktopDynamicsLayout(
              feed: SizedBox.expand(),
              people: SingleChildScrollView(child: Text('常访与直播')))),
    )));
    await tester.tap(find.text('展开常访与直播'));
    await tester.pumpAndSettle();
    expect(find.text('常访与直播'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
