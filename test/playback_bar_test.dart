import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pilipala/common/widgets/playback_bar.dart';

void main() {
  testWidgets('shared bar isolates return, controls and seek', (tester) async {
    final actions = <String>[];
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: Center(
      child: SizedBox(
          width: 360,
          child: PlaybackBar(
            title: '测试视频',
            playing: true,
            duration: 100,
            position: 30,
            onToggle: () => actions.add('toggle'),
            onOpen: () => actions.add('open'),
            onClose: () => actions.add('close'),
            onSettings: () => actions.add('settings'),
            onNext: () => actions.add('next'),
            onSeek: (_) => actions.add('seek'),
          )),
    ))));
    expect(
        tester
            .widget<IconButton>(
                find.widgetWithIcon(IconButton, Icons.skip_previous))
            .onPressed,
        isNull);
    await tester.tap(find.byIcon(Icons.pause));
    await tester.tap(find.byIcon(Icons.skip_next));
    await tester.tap(find.byIcon(Icons.more_vert));
    await tester.tap(find.byIcon(Icons.close));
    expect(actions, ['toggle', 'next', 'settings', 'close']);
    final open = find.byKey(const ValueKey('floating-playback-open'));
    expect(tester.getRect(open).right,
        lessThanOrEqualTo(tester.getRect(find.byTooltip('上一首')).left));
    await tester.tap(open);
    expect(actions.last, 'open');
    expect(tester.widget<Slider>(find.byType(Slider)).value, 30);
  });
}
