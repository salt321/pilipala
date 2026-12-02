import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:pilipala/common/widgets/desktop_refresh_button.dart';
import 'package:pilipala/common/widgets/desktop_shortcuts.dart';

void main() {
  testWidgets('refresh icon centers then rises with the configured key hint',
      (tester) async {
    final directory = await tester.runAsync(() async {
      final dir = await Directory.systemTemp.createTemp('refresh-hint-');
      Hive.init(dir.path);
      await Hive.openBox('setting');
      return dir;
    });
    addTearDown(() async {
      await Hive.close();
      await directory!.delete(recursive: true);
    });
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
      appBar: AppBar(actions: [DesktopRefreshButton(onRefresh: () async {})]),
    )));
    final button = find.byType(IconButton);
    final icon = find.byIcon(Icons.refresh);
    final opacity = find.byKey(const ValueKey('refresh-hint-opacity'));
    final rect = tester.getRect(button);
    final center = tester.getCenter(icon);
    expect(center.dy, closeTo(rect.center.dy, 0.1));
    expect(tester.widget<AnimatedOpacity>(opacity).opacity, 0);
    final modifier = Platform.isMacOS
        ? LogicalKeyboardKey.metaLeft
        : LogicalKeyboardKey.controlLeft;
    await tester.sendKeyDownEvent(modifier);
    await tester.pumpAndSettle();
    expect(tester.getCenter(icon).dy, lessThan(center.dy));
    expect(tester.getRect(button), rect);
    expect(tester.widget<AnimatedOpacity>(opacity).opacity, 1);
    await tester.runAsync(() => DesktopShortcutBindings.save(
        DesktopCommand.refresh,
        const SingleActivator(LogicalKeyboardKey.keyR,
            control: true, shift: true)));
    await tester.pump();
    expect(find.text('Ctrl+Shift+R'), findsOneWidget);
    expect(tester.widget<IconButton>(button).tooltip, '刷新当前页面（Ctrl+Shift+R）');
    await tester.sendKeyUpEvent(modifier);
    await tester.pumpAndSettle();
    expect(tester.getCenter(icon), center);
    expect(tester.getRect(button), rect);
    expect(tester.widget<AnimatedOpacity>(opacity).opacity, 0);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });
  testWidgets(
      'refresh remains busy until completion and prevents duplicate clicks',
      (tester) async {
    final pending = Completer<void>();
    var calls = 0;
    await tester
        .pumpWidget(MaterialApp(home: Scaffold(body: DesktopRefreshButton(
      onRefresh: () {
        calls++;
        return pending.future;
      },
    ))));
    await tester.tap(find.byType(IconButton));
    await tester.pump();
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    await tester.tap(find.byType(IconButton));
    expect(calls, 1);
    pending.complete();
    await tester.pumpAndSettle();
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(tester.widget<IconButton>(find.byType(IconButton)).onPressed,
        isNotNull);
  });
  testWidgets('completion after route disposal does not update disposed state',
      (tester) async {
    final pending = Completer<void>();
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: DesktopRefreshButton(onRefresh: () => pending.future))));
    await tester.tap(find.byType(IconButton));
    await tester.pumpWidget(const SizedBox());
    pending.complete();
    await tester.pump();
    expect(tester.takeException(), isNull);
  });
}
