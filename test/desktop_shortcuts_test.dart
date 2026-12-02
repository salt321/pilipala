import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:pilipala/common/widgets/desktop_shortcuts.dart';

void main() {
  testWidgets('modified navigation key remains available from focused button',
      (tester) async {
    var returned = 0;
    await tester.pumpWidget(MaterialApp(
        builder: (_, child) => DesktopShortcutHost(child: child!),
        home: Scaffold(
            body: DesktopCommandTarget(
                commands: {
              DesktopCommand.back: () {
                returned++;
              }
            },
                child: FilledButton(
                    autofocus: true,
                    onPressed: () {},
                    child: const Text('按钮'))))));
    await tester.pumpAndSettle();
    await tester.sendKeyDownEvent(LogicalKeyboardKey.altLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.altLeft);
    await tester.pump();
    expect(returned, 1);
    await tester.pumpWidget(const SizedBox());
  });
  test('existing custom binding wins over newly added volume default', () {
    final bindings = DesktopShortcutBindings.resolve({
      'seekForward': {
        'key': LogicalKeyboardKey.arrowUp.keyId,
        'control': false,
        'meta': false,
        'alt': false,
        'shift': false
      }
    });
    expect(bindings[DesktopCommand.volumeUp], isEmpty);
    expect(bindings[DesktopCommand.seekForward]!.single.trigger,
        LogicalKeyboardKey.arrowUp);
  });

  testWidgets('focused slider owns arrows rather than global volume shortcut',
      (tester) async {
    var global = 0;
    var value = .5;
    await tester.pumpWidget(MaterialApp(
        builder: (_, child) => DesktopShortcutHost(child: child!),
        home: Scaffold(
            body: DesktopCommandTarget(
                commands: {
              DesktopCommand.volumeUp: () {
                global++;
              }
            },
                child: Slider(
                    autofocus: true,
                    value: value,
                    onChanged: (next) => value = next)))));
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    await tester.pump();
    expect(global, 0);
    expect(value, greaterThan(.5));
    await tester.pumpWidget(const SizedBox());
  });
  testWidgets('focused button keeps Space instead of player shortcut',
      (tester) async {
    var activated = 0;
    var played = 0;
    await tester.pumpWidget(MaterialApp(
        builder: (_, child) => DesktopShortcutHost(child: child!),
        home: Scaffold(
            body: DesktopCommandTarget(
                commands: {
              DesktopCommand.playPause: () {
                played++;
              }
            },
                child: FilledButton(
                    autofocus: true,
                    onPressed: () => activated++,
                    child: const Text('确认'))))));
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await tester.pumpAndSettle();
    expect(played, 0);
    expect(activated, 1);
  });

  testWidgets('Escape closes popup before returning from detail route',
      (tester) async {
    await tester.pumpWidget(GetMaterialApp(
        builder: (_, child) => DesktopShortcutHost(child: child!),
        home: const Scaffold(body: Text('首页'))));
    Get.key.currentState!.push(MaterialPageRoute<void>(
        builder: (_) => const Scaffold(body: Text('详情'))));
    await tester.pumpAndSettle();
    showDialog<void>(
        context: tester.element(find.text('详情')),
        builder: (_) => const AlertDialog(title: Text('窗口')));
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.text('窗口'), findsNothing);
    expect(find.text('详情'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.text('首页'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    Get.reset();
  });
  testWidgets('volume shortcuts work without click but not while typing',
      (tester) async {
    final calls = <DesktopCommand>[];
    await tester.pumpWidget(MaterialApp(
      builder: (_, child) => DesktopShortcutHost(child: child!),
      home: Scaffold(
          body: DesktopCommandTarget(
              commands: {
            for (final command in [
              DesktopCommand.volumeUp,
              DesktopCommand.volumeDown,
              DesktopCommand.mute
            ])
              command: () {
                calls.add(command);
              }
          },
              child: const Column(children: [
                TextField(),
                Expanded(child: SizedBox.expand())
              ]))),
    ));
    await tester.pump();
    for (final key in [
      LogicalKeyboardKey.arrowUp,
      LogicalKeyboardKey.arrowDown,
      LogicalKeyboardKey.keyM
    ]) {
      await tester.sendKeyEvent(key);
      await tester.pump();
    }
    expect(calls, [
      DesktopCommand.volumeUp,
      DesktopCommand.volumeDown,
      DesktopCommand.mute
    ]);
    await tester.tap(find.byType(TextField));
    await tester.sendKeyEvent(LogicalKeyboardKey.keyM);
    await tester.pump();
    expect(calls.length, 3);
    await tester.pumpWidget(const SizedBox());
  });
  testWidgets(
      'page player shortcut works without click and shows timed feedback',
      (tester) async {
    var calls = 0;
    await tester.pumpWidget(MaterialApp(
      builder: (_, child) => DesktopShortcutHost(child: child!),
      home: Scaffold(
          body: DesktopCommandTarget(
        commands: {
          DesktopCommand.playPause: () {
            calls++;
          }
        },
        feedback: {DesktopCommand.playPause: () => (Icons.pause, '已暂停')},
        child: const SizedBox.expand(),
      )),
    ));
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await tester.pump();
    expect(calls, 1);
    final hud = find.byKey(const ValueKey('desktop-shortcut-feedback'));
    expect(hud, findsOneWidget);
    expect(find.text('已暂停'), findsOneWidget);
    expect(tester.getCenter(hud), const Offset(400, 300));
    await tester.pump(const Duration(seconds: 1));
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await tester.pump();
    expect(calls, 2);
    await tester.pump(const Duration(milliseconds: 1500));
    expect(hud, findsOneWidget);
    await tester.pump(const Duration(milliseconds: 500));
    expect(hud, findsNothing);
  });
  testWidgets('player commands require focus and release it on outside click',
      (tester) async {
    var calls = 0;
    await tester.pumpWidget(MaterialApp(
      builder: (_, child) => DesktopShortcutHost(child: child!),
      home: Scaffold(
          body: Row(children: [
        DesktopCommandTarget(
          requiresFocus: true,
          commands: {
            DesktopCommand.playPause: () {
              calls++;
            }
          },
          child:
              const SizedBox(key: ValueKey('player'), width: 200, height: 200),
        ),
        const SizedBox(key: ValueKey('outside'), width: 200, height: 200),
      ])),
    ));
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    expect(calls, 0);
    await tester.tap(find.byKey(const ValueKey('player')), warnIfMissed: false);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    expect(calls, 1);
    await tester.tap(find.byKey(const ValueKey('outside')),
        warnIfMissed: false);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    expect(calls, 1);
  });
  testWidgets('refresh coalesces pending commands and unregisters on disposal',
      (tester) async {
    var calls = 0;
    final pending = Completer<void>();
    await tester.pumpWidget(MaterialApp(
      builder: (_, child) => DesktopShortcutHost(child: child!),
      home: Scaffold(
          body: DesktopCommandTarget(
        commands: {
          DesktopCommand.refresh: () {
            calls++;
            return pending.future;
          }
        },
        child: const SizedBox.expand(),
      )),
    ));
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.f5);
    await tester.sendKeyEvent(LogicalKeyboardKey.f5);
    expect(calls, 1);
    await tester.pumpWidget(const SizedBox());
    pending.complete();
    await tester.pump();
    expect(tester.takeException(), isNull);
  });

  testWidgets('typing focus prevents global refresh', (tester) async {
    var calls = 0;
    await tester.pumpWidget(MaterialApp(
      builder: (_, child) => DesktopShortcutHost(child: child!),
      home: Scaffold(
          body: DesktopCommandTarget(
        commands: {
          DesktopCommand.refresh: () {
            calls++;
          }
        },
        child: const TextField(),
      )),
    ));
    await tester.tap(find.byType(TextField));
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.f5);
    expect(calls, 0);
  });

  testWidgets('covered routes never receive refresh', (tester) async {
    var calls = 0;
    final navigator = GlobalKey<NavigatorState>();
    await tester.pumpWidget(MaterialApp(
      navigatorKey: navigator,
      builder: (_, child) => DesktopShortcutHost(child: child!),
      home: Scaffold(
          body: DesktopCommandTarget(
        commands: {
          DesktopCommand.refresh: () {
            calls++;
          }
        },
        child: const SizedBox.expand(),
      )),
    ));
    navigator.currentState!.push(MaterialPageRoute<void>(
        builder: (_) => const Scaffold(body: Text('detail'))));
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.f5);
    expect(calls, 0);
    navigator.currentState!.pop();
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.f5);
    expect(calls, 1);
  });
}
