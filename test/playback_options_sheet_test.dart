import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pilipala/common/widgets/playback_options_sheet.dart';
import 'package:pilipala/common/widgets/shutdown_timer_setting.dart';
import 'package:pilipala/services/shutdown_timer_service.dart';

void main() {
  testWidgets('timer subpanel closes back to a menu without cancel',
      (tester) async {
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: Builder(
      builder: (context) => TextButton(
        child: const Text('打开菜单'),
        onPressed: () => showPlaybackOptionsSheet<void>(
          context: context,
          showCancel: false,
          builder: (context) => ListTile(
            title: const Text('定时入口'),
            onTap: () => showShutdownTimerSettings(context),
          ),
        ),
      ),
    ))));
    await tester.tap(find.text('打开菜单'));
    await tester.pumpAndSettle();
    expect(find.text('取消'), findsNothing);
    await tester.tap(find.text('定时入口'));
    await tester.pumpAndSettle();
    expect(find.text('关闭时间'), findsOneWidget);
    expect(find.text('取消'), findsOneWidget);
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
    expect(find.text('定时入口'), findsOneWidget);
    expect(find.text('取消'), findsNothing);
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();
    expect(find.byType(BottomSheet), findsNothing);
  });

  testWidgets('timer settings shrink to content and use cancellable choices',
      (tester) async {
    final timer = shutdownTimerService;
    final originalWait = timer.waitForPlayingCompleted;
    final originalExit = timer.exitApp;
    timer.waitForPlayingCompleted = false;
    timer.exitApp = false;
    addTearDown(() {
      timer.waitForPlayingCompleted = originalWait;
      timer.exitApp = originalExit;
    });
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: Builder(
      builder: (context) => TextButton(
        onPressed: () => showShutdownTimerSettings(context),
        child: const Text('打开'),
      ),
    ))));
    await tester.tap(find.text('打开'));
    await tester.pumpAndSettle();
    expect(find.byType(Switch), findsNothing);
    expect(tester.getSize(find.byType(BottomSheet)).height, lessThan(400));
    await tester.tap(find.text('等待当前视频结束'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('开启'));
    await tester.pumpAndSettle();
    expect(timer.waitForPlayingCompleted, true);
    await tester.tap(find.text('到时执行'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('退出 App'));
    await tester.pumpAndSettle();
    expect(timer.exitApp, true);
    await tester.tap(find.text('到时执行'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('取消').last);
    await tester.pumpAndSettle();
    expect(timer.exitApp, true);
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
    expect(find.byType(BottomSheet), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('long player options keep cancel visible on a small screen',
      (tester) async {
    tester.view.physicalSize = const Size(360, 400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetViewInsets);
    var completed = false;
    String? result = 'pending';
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: Builder(
                builder: (context) => TextButton(
                      onPressed: () async {
                        result = await showPlaybackOptionsSheet<String>(
                            context: context,
                            builder: (context) =>
                                const SizedBox(height: 580, child: Text('选项')));
                        completed = true;
                      },
                      child: const Text('打开'),
                    )))));
    await tester.tap(find.text('打开'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(tester.getRect(find.text('取消')).bottom, lessThanOrEqualTo(400));
    tester.view.viewInsets = const FakeViewPadding(bottom: 160);
    await tester.pumpAndSettle();
    expect(tester.getRect(find.text('取消')).bottom, lessThanOrEqualTo(240));
    expect(tester.takeException(), isNull);
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
    expect(completed, true);
    expect(result, isNull);
    expect(find.text('选项'), findsNothing);
  });
}
