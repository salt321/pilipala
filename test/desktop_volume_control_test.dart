import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pilipala/plugin/pl_player/widgets/desktop_volume_control.dart';

Widget volumeHost({required Widget home}) => MaterialApp(
    home: Scaffold(body: Align(alignment: Alignment.topLeft, child: home)));

Future<TestGesture> openVolume(WidgetTester tester) async {
  final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
  await mouse.addPointer(location: const Offset(700, 500));
  await mouse.moveTo(tester.getCenter(find.byType(IconButton)));
  await tester.pumpAndSettle();
  addTearDown(mouse.removePointer);
  return mouse;
}

void main() {
  testWidgets('late failed write after disposal does not update disposed UI',
      (tester) async {
    final events = StreamController<double>();
    final pending = Completer<void>();
    await tester.pumpWidget(volumeHost(
        home: DesktopVolumeControl(
            initialVolume: 40,
            volumeChanges: events.stream,
            setVolume: (_) => pending.future)));
    await tester.tap(find.byTooltip('静音'));
    await tester.pump();
    await tester.pumpWidget(const SizedBox());
    expect(events.hasListener, isFalse);
    pending.completeError(StateError('player disposed'));
    await tester.pump();
    expect(tester.takeException(), isNull);
    await tester.runAsync(events.close);
  });

  testWidgets('volume stream recovery clears stale error', (tester) async {
    final events = StreamController<double>(sync: true);
    await tester.pumpWidget(volumeHost(
        home: DesktopVolumeControl(
            initialVolume: 40,
            volumeChanges: events.stream,
            setVolume: (_) async {})));
    await openVolume(tester);
    events.addError(StateError('disconnected'));
    await tester.pump();
    expect(find.text('无法读取播放器音量，请重新打开面板'), findsOneWidget);
    events.add(60);
    await tester.pump();
    expect(find.text('60%'), findsOneWidget);
    expect(find.text('无法读取播放器音量，请重新打开面板'), findsNothing);
    await tester.pumpWidget(const SizedBox());
    await tester.runAsync(events.close);
  });
  testWidgets('volume follows player and mute restores previous level',
      (tester) async {
    final events = StreamController<double>(sync: true);
    final writes = <double>[];
    await tester.pumpWidget(volumeHost(
        home: DesktopVolumeControl(
            initialVolume: 40,
            volumeChanges: events.stream,
            setVolume: (value) async {
              writes.add(value);
              events.add(value);
            })));
    expect(find.byType(Slider), findsNothing);
    final mouse = await openVolume(tester);
    expect(find.text('40%'), findsOneWidget);
    await mouse.moveTo(tester.getCenter(find.byType(Slider)));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byType(Slider), findsOneWidget);
    await tester.tap(find.byTooltip('静音'));
    await tester.pump();
    expect(writes, [0]);
    expect(find.text('0%'), findsOneWidget);
    await tester.tap(find.byTooltip('恢复音量'));
    await tester.pump();
    expect(writes, [0, 40]);
    events.add(65);
    await tester.pump();
    expect(find.text('65%'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    expect(events.hasListener, isFalse);
    await tester.runAsync(events.close);
  });

  testWidgets('slider serializes writes and coalesces intermediate values',
      (tester) async {
    final events = StreamController<double>();
    final first = Completer<void>();
    final writes = <double>[];
    await tester.pumpWidget(volumeHost(
        home: DesktopVolumeControl(
            initialVolume: 40,
            volumeChanges: events.stream,
            setVolume: (value) {
              writes.add(value);
              return writes.length == 1 ? first.future : Future<void>.value();
            })));
    final mouse = await openVolume(tester);
    final change = tester.widget<Slider>(find.byType(Slider)).onChanged!;
    change(30);
    change(50);
    change(80);
    expect(writes, [30]);
    first.complete();
    await tester.pump();
    expect(writes, [30, 80]);
    expect(find.text('80%'), findsOneWidget);
    await mouse.moveTo(const Offset(700, 500));
    await tester.pumpAndSettle(const Duration(milliseconds: 300));
    expect(find.byType(Slider), findsNothing);
    await tester.pumpWidget(const SizedBox());
    await tester.runAsync(events.close);
  });

  testWidgets('write failure is visible and restores confirmed volume',
      (tester) async {
    await tester.pumpWidget(volumeHost(
        home: DesktopVolumeControl(
            initialVolume: 40,
            volumeChanges: const Stream<double>.empty(),
            setVolume: (_) async => throw StateError('unavailable'))));
    await tester.tap(find.byTooltip('静音'));
    await tester.pump();
    expect(find.text('音量调整失败，请重试'), findsOneWidget);
    expect(find.text('40%'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    expect(tester.takeException(), isNull);
  });
}
