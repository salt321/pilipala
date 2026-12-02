import 'package:flutter/material.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pilipala/common/widgets/desktop_video_actions.dart';

void main() {
  testWidgets('right click opens actions without activating video',
      (tester) async {
    var opened = 0;
    DesktopVideoAction? chosen;
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: DesktopVideoActions(
                bvid: 'BV1234567890',
                onAction: (action) async {
                  chosen = action;
                },
                child: InkWell(
                    onTap: () => opened++,
                    child: const SizedBox(
                        width: 200, height: 120, child: Text('视频')))))));
    await tester.tap(find.text('视频'),
        buttons: kSecondaryMouseButton, kind: PointerDeviceKind.mouse);
    await tester.pumpAndSettle();
    expect(opened, 0);
    expect(find.text('离线缓存'), findsOneWidget);
    await tester.tap(find.text('复制链接'));
    await tester.pumpAndSettle();
    expect(chosen, DesktopVideoAction.copy);
    expect(opened, 0);
  });

  testWidgets('Tab Enter activates card and Shift F10 opens dismissible menu',
      (tester) async {
    var opened = 0;
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: DesktopVideoActions(
                bvid: 'BV1234567890',
                onAction: (_) async {},
                child: InkWell(
                    onTap: () => opened++,
                    child: const SizedBox(
                        width: 200, height: 120, child: Text('视频')))))));
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(opened, 1);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.f10);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
    await tester.pumpAndSettle();
    expect(find.text('加入播放列表'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.text('加入播放列表'), findsNothing);
    expect(opened, 1);
  });
}
