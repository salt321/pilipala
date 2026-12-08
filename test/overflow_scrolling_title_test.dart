import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pilipala/common/widgets/overflow_scrolling_title.dart';

void main() {
  Widget host(String title, {bool reduceMotion = false}) => MaterialApp(
        home: MediaQuery(
          data: MediaQueryData(disableAnimations: reduceMotion),
          child: Scaffold(
              body: Center(
            child: SizedBox(width: 100, child: OverflowScrollingTitle(title)),
          )),
        ),
      );

  testWidgets('short titles stay still and overflowing titles move',
      (tester) async {
    await tester.pumpWidget(host('短标题'));
    expect(
        find.descendant(
            of: find.byType(OverflowScrollingTitle),
            matching: find.byType(AnimatedBuilder)),
        findsNothing);
    await tester.pumpWidget(host('这是一个超出播放条可用宽度的很长的视频标题'));
    await tester.pump(const Duration(seconds: 2));
    await tester.pump(const Duration(seconds: 2));
    final copies = tester
        .widgetList<Positioned>(find.descendant(
            of: find.byType(OverflowScrollingTitle),
            matching: find.byType(Positioned)))
        .toList();
    expect(copies.first.left, greaterThan(0));
    final initial = copies.first.left!;
    await tester.pump(const Duration(milliseconds: 200));
    final advanced = tester
        .widgetList<Positioned>(find.descendant(
            of: find.byType(OverflowScrollingTitle),
            matching: find.byType(Positioned)))
        .toList();
    expect(advanced.first.left, greaterThan(initial));
    final period = advanced.first.left! - advanced.last.left!;
    final builder = tester.widget<AnimatedBuilder>(find.descendant(
        of: find.byType(OverflowScrollingTitle),
        matching: find.byType(AnimatedBuilder)));
    final controller = builder.animation as AnimationController;
    await tester.pump(controller.duration!);
    final wrapped = tester
        .widgetList<Positioned>(find.descendant(
            of: find.byType(OverflowScrollingTitle),
            matching: find.byType(Positioned)))
        .toList();
    expect(wrapped.first.left, closeTo(advanced.first.left!, .1));
    expect(wrapped.first.left! - wrapped.last.left!, closeTo(period, .1));
    await tester.pumpWidget(host('新标题'));
    await tester.pumpAndSettle();
    expect(
        find.descendant(
            of: find.byType(OverflowScrollingTitle),
            matching: find.byType(AnimatedBuilder)),
        findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('reduced motion keeps long titles static', (tester) async {
    await tester.pumpWidget(host('这是一个超出播放条可用宽度的很长的视频标题', reduceMotion: true));
    await tester.pumpAndSettle();
    expect(
        find.descendant(
            of: find.byType(OverflowScrollingTitle),
            matching: find.byType(AnimatedBuilder)),
        findsNothing);
  });
}
