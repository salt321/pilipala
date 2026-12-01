import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pilipala/pages/video/detail/widgets/desktop_layout.dart';

void main() {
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
