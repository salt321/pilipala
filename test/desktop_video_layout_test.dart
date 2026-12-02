import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:pilipala/common/widgets/desktop_shortcuts.dart';
import 'package:pilipala/pages/video/detail/widgets/desktop_layout.dart';

void main() {
  testWidgets('desktop queue replaces detail slot without replacing player',
      (tester) async {
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: DesktopVideoLayout(
                fullScreen: false,
                onBack: () {},
                onExitFullScreen: () {},
                player: const SizedBox(key: ValueKey('stable-player')),
                details: const Text('原有评论'),
                queue: const Text('当前队列')))));
    final player = tester.element(find.byKey(const ValueKey('stable-player')));
    expect(find.text('原有评论'), findsOneWidget);
    await tester.tap(find.text('播放队列'));
    await tester.pumpAndSettle();
    expect(find.text('当前队列'), findsOneWidget);
    expect(find.text('原有评论'), findsNothing);
    expect(tester.element(find.byKey(const ValueKey('stable-player'))),
        same(player));
    await tester.tap(find.text('简介 / 评论'));
    await tester.pumpAndSettle();
    expect(find.text('原有评论'), findsOneWidget);
  });
  testWidgets('back hint reads current user binding and updates while held',
      (tester) async {
    final directory = await tester.runAsync(() async {
      final dir = await Directory.systemTemp.createTemp('back-hint-');
      Hive.init(dir.path);
      await Hive.openBox('setting');
      return dir;
    });
    addTearDown(() async {
      await Hive.close();
      await directory!.delete(recursive: true);
    });
    await tester.pumpWidget(MaterialApp(
      builder: (_, child) => DesktopShortcutHost(child: child!),
      home: Scaffold(
          body: DesktopVideoLayout(
              fullScreen: false,
              onBack: () {},
              onExitFullScreen: () {},
              player: const SizedBox.expand(),
              details: const SizedBox.expand())),
    ));
    final opacity = find.byKey(const ValueKey('video-back-hint-opacity'));
    final text = find.text('返回上一页');
    final button = find.ancestor(
        of: text,
        matching: find.byWidgetPredicate((widget) => widget is TextButton));
    final initialButton = tester.getRect(button);
    final initialText = tester.getCenter(text);
    expect(initialText.dy, closeTo(initialButton.center.dy, 0.1));
    expect(tester.widget<AnimatedOpacity>(opacity).opacity, 0);
    final modifier = Platform.isMacOS
        ? LogicalKeyboardKey.metaLeft
        : LogicalKeyboardKey.controlLeft;
    await tester.sendKeyDownEvent(modifier);
    await tester.pumpAndSettle();
    expect(tester.widget<AnimatedOpacity>(opacity).opacity, 1);
    expect(tester.getCenter(text).dy, lessThan(initialText.dy));
    expect(tester.getRect(button), initialButton);
    expect(find.text(DesktopShortcutBindings.hint(DesktopCommand.back)),
        findsOneWidget);
    await tester.runAsync(() => DesktopShortcutBindings.save(
        DesktopCommand.back,
        const SingleActivator(LogicalKeyboardKey.keyB,
            control: true, shift: true)));
    await tester.pump();
    expect(find.text('Ctrl+Shift+B'), findsOneWidget);
    expect(find.byTooltip('返回上一页（Ctrl+Shift+B）'), findsOneWidget);
    await tester.sendKeyUpEvent(modifier);
    await tester.pumpAndSettle();
    expect(tester.widget<AnimatedOpacity>(opacity).opacity, 0);
    expect(tester.getCenter(text), initialText);
    expect(tester.getRect(button), initialButton);
    await tester.pumpWidget(const SizedBox());
    expect(tester.takeException(), isNull);
  });
  testWidgets('edge handle hides details without remounting the player',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(1200, 760));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    var created = 0;
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: DesktopVideoLayout(
                fullScreen: false,
                onBack: () {},
                onExitFullScreen: () {},
                player: _PlayerProbe(onCreated: () => created++),
                details: const SizedBox.expand(key: ValueKey('details'))))));
    final handle = find.byKey(const ValueKey('video-details-toggle'));
    expect(tester.getSize(handle), const Size(12, 72));
    final opacity =
        find.ancestor(of: handle, matching: find.byType(AnimatedOpacity));
    expect(tester.widget<AnimatedOpacity>(opacity).opacity, 0);
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: const Offset(1100, 100));
    await mouse.moveTo(tester.getCenter(handle));
    await tester.pumpAndSettle();
    expect(tester.widget<AnimatedOpacity>(opacity).opacity, 1);
    await tester.tap(handle);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('details')), findsNothing);
    expect(tester.getSize(find.byType(_PlayerProbe)).width, 1200);
    await mouse.moveTo(const Offset(100, 100));
    await tester.pumpAndSettle();
    expect(tester.widget<AnimatedOpacity>(opacity).opacity, 1);
    await tester.tap(handle);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('details')), findsOneWidget);
    expect(created, 1);
    expect(tester.takeException(), isNull);
    await mouse.removePointer();
  });
  testWidgets('desktop panes resize without recreating player state',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(1200, 760));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    var created = 0;
    Widget page(bool full) => MaterialApp(
            home: Scaffold(
                body: DesktopVideoLayout(
          fullScreen: full,
          onBack: () {},
          onExitFullScreen: () {},
          player: _PlayerProbe(onCreated: () => created++),
          details: const SizedBox.expand(key: ValueKey('details')),
        )));
    await tester.pumpWidget(page(false));
    expect(tester.getTopLeft(find.byKey(const ValueKey('details'))).dx,
        greaterThan(600));
    expect(find.text('返回上一页'), findsOneWidget);
    await tester.binding.setSurfaceSize(const Size(800, 600));
    await tester.pump();
    expect(tester.getTopLeft(find.byKey(const ValueKey('details'))).dy,
        greaterThan(250));
    await tester.pumpWidget(page(true));
    expect(find.text('返回上一页'), findsNothing);
    expect(find.byKey(const ValueKey('details')), findsNothing);
    expect(tester.getSize(find.byType(_PlayerProbe)), const Size(800, 600));
    await tester.pumpWidget(page(false));
    expect(created, 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets('desktop navigation buttons and keyboard are accessible',
      (tester) async {
    var backs = 0;
    var exits = 0;
    var queues = 0;
    Widget page(bool full) => MaterialApp(
        builder: (_, child) => DesktopShortcutHost(child: child!),
        home: Scaffold(
            body: DesktopVideoLayout(
          fullScreen: full,
          onBack: () => backs++,
          onExitFullScreen: () => exits++,
          onPlaylist: () => queues++,
          player: const SizedBox.expand(),
          details: const SizedBox.expand(),
        )));
    await tester.pumpWidget(page(false));
    await tester.pump();
    await tester.tap(find.text('返回上一页'));
    await tester.tap(find.text('播放队列'));
    await tester.sendKeyDownEvent(LogicalKeyboardKey.altLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.altLeft);
    expect(backs, 2);
    expect(queues, 1);
    await tester.pumpWidget(page(true));
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    expect(exits, 1);
    expect(tester.takeException(), isNull);
  });
}

/// Records mount count without creating a real media engine in widget tests.
class _PlayerProbe extends StatefulWidget {
  const _PlayerProbe({required this.onCreated});
  final VoidCallback onCreated;
  @override
  State<_PlayerProbe> createState() => _PlayerProbeState();
}

class _PlayerProbeState extends State<_PlayerProbe> {
  @override
  void initState() {
    super.initState();
    widget.onCreated();
  }

  @override
  Widget build(BuildContext context) => const SizedBox.expand();
}
