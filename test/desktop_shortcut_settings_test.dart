import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:pilipala/common/widgets/desktop_shortcuts.dart';
import 'package:pilipala/pages/setting/pages/desktop_shortcut_settings.dart';

void main() {
  late Directory directory;
  setUpAll(() async {
    directory = await Directory.systemTemp.createTemp('shortcut-settings-test');
    Hive.init(directory.path);
    await Hive.openBox('setting');
  });
  setUp(() async => DesktopShortcutBindings.reset());
  tearDownAll(() async {
    await Hive.close();
    await directory.delete(recursive: true);
  });

  test('custom binding persists and replaces all default aliases', () async {
    const custom =
        SingleActivator(LogicalKeyboardKey.keyR, control: true, shift: true);
    await DesktopShortcutBindings.save(DesktopCommand.refresh, custom);
    await Hive.box('setting').close();
    await Hive.openBox('setting');
    expect(
        DesktopShortcutBindings.hint(DesktopCommand.refresh), 'Ctrl+Shift+R');
    expect(DesktopShortcutBindings.current[DesktopCommand.refresh]!.length, 1);
    await DesktopShortcutBindings.reset();
    expect(DesktopShortcutBindings.current[DesktopCommand.refresh]!.length, 2);
  });
  test('conflicts and reserved combinations cannot be saved', () async {
    await expectLater(
        DesktopShortcutBindings.save(DesktopCommand.refresh,
            const SingleActivator(LogicalKeyboardKey.space)),
        throwsFormatException);
    expect(
        DesktopShortcutBindings.reserved(
            const SingleActivator(LogicalKeyboardKey.keyQ, meta: true)),
        isNotNull);
    expect(
        DesktopShortcutBindings.reserved(
            const SingleActivator(LogicalKeyboardKey.tab)),
        isNotNull);
  });

  test('existing custom number keys take priority over new sidebar defaults',
      () {
    final bindings = DesktopShortcutBindings.resolve({
      'playPause': {
        'key': LogicalKeyboardKey.digit1.keyId,
        'control': !Platform.isMacOS,
        'meta': Platform.isMacOS,
        'alt': false,
        'shift': false
      },
    });
    expect(bindings[DesktopCommand.playPause]!.single.trigger,
        LogicalKeyboardKey.digit1);
    expect(bindings[DesktopCommand.sidebar1], isEmpty);
    expect(bindings[DesktopCommand.sidebar2], hasLength(1));
  });
  test('malformed settings fall back visibly and reset repairs them', () async {
    await Hive.box('setting')
        .put(DesktopShortcutBindings.storageKey, 'invalid');
    expect(DesktopShortcutBindings.current[DesktopCommand.refresh]!.length, 2);
    expect(DesktopShortcutBindings.loadError, isNotNull);
    await DesktopShortcutBindings.reset();
    DesktopShortcutBindings.current;
    expect(DesktopShortcutBindings.loadError, isNull);
  });
  testWidgets('saving updates dispatch without remounting the page',
      (tester) async {
    var calls = 0;
    await tester.pumpWidget(MaterialApp(
        builder: (_, child) => DesktopShortcutHost(child: child!),
        home: Scaffold(
            body: DesktopCommandTarget(commands: {
          DesktopCommand.refresh: () {
            calls++;
          }
        }, child: const SizedBox.expand()))));
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.f5);
    expect(calls, 1);
    await tester.runAsync(() => DesktopShortcutBindings.save(
        DesktopCommand.refresh, const SingleActivator(LogicalKeyboardKey.f6)));
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.f5);
    expect(calls, 1);
    await tester.sendKeyEvent(LogicalKeyboardKey.f6);
    expect(calls, 2);
  });
  testWidgets('recorder displays conflicts and does not trigger playback',
      (tester) async {
    await tester.pumpWidget(MaterialApp(
        builder: (_, child) => DesktopShortcutHost(child: child!),
        home: const DesktopShortcutSettingsPage()));
    expect(find.byType(Card), findsNothing);
    expect(find.text('使用说明'), findsNothing);
    expect(find.textContaining('点击操作录入按键'), findsNothing);
    await tester.tap(find.text('刷新当前页面'));
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await tester.pump();
    expect(find.textContaining('已用于「播放 / 暂停」'), findsOneWidget);
    expect(
        tester
            .widget<FilledButton>(find.widgetWithText(FilledButton, '保存'))
            .onPressed,
        isNull);
    await tester.sendKeyEvent(LogicalKeyboardKey.f6);
    await tester.pump();
    expect(
        tester
            .widget<FilledButton>(find.widgetWithText(FilledButton, '保存'))
            .onPressed,
        isNotNull);
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
  });
}
