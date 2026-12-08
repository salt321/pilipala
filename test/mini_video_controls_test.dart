import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pilipala/common/widgets/mini_video_controls.dart';
import 'package:pilipala/common/widgets/playback_bar.dart';

void main() {
  testWidgets('tap reveals controls, actions do not open video, timeout hides',
      (tester) async {
    var opens = 0;
    var toggles = 0;
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: Center(
      child: SizedBox(
          width: 200,
          child: MiniVideoControls(
            video: const ColoredBox(color: Colors.black),
            transport: PlaybackTransport(
                playing: true,
                overVideo: true,
                onToggle: () => toggles++,
                onPrevious: () {},
                onNext: () {}),
            onOpen: () => opens++,
            onSettings: () {},
            onClose: () {},
          )),
    ))));
    final opacity = find.byKey(const ValueKey('mini-video-controls'));
    final surface = find.byKey(const ValueKey('mini-video-tap-surface'));
    expect(tester.widget<AnimatedOpacity>(opacity).opacity, 0);
    await tester.tap(surface);
    await tester.pumpAndSettle();
    expect(tester.widget<AnimatedOpacity>(opacity).opacity, 1);
    expect(opens, 0);
    final bounds = tester.getRect(surface);
    for (final tooltip in ['上一首', '暂停', '下一首', '返回播放页', '关闭播放']) {
      final rect = tester.getRect(find.byTooltip(tooltip));
      expect(rect.left, greaterThanOrEqualTo(bounds.left));
      expect(rect.right, lessThanOrEqualTo(bounds.right));
      expect(rect.bottom, lessThanOrEqualTo(bounds.bottom));
    }
    await tester.tap(find.byTooltip('暂停'));
    await tester.pump();
    expect(toggles, 1);
    expect(opens, 0);
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
    expect(tester.widget<AnimatedOpacity>(opacity).opacity, 0);
    await tester.drag(surface, const Offset(60, 0));
    await tester.pumpAndSettle();
    expect(tester.widget<AnimatedOpacity>(opacity).opacity, 0);
    await tester.tap(surface);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('返回播放页'));
    expect(opens, 1);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 4));
    expect(tester.takeException(), isNull);
  });
}
