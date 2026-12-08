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
    final transform = tester.widget<Transform>(find.descendant(
        of: find.byType(OverflowScrollingTitle),
        matching: find.byType(Transform)));
    expect(transform.transform.getTranslation().x, lessThan(0));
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
