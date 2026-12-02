import 'dart:async';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pilipala/common/widgets/desktop_network_monitor.dart';

void main() {
  testWidgets('only explicit disconnection is offline; old reads cannot win',
      (tester) async {
    final initial = Completer<List<ConnectivityResult>>();
    final events = StreamController<List<ConnectivityResult>>(sync: true);
    await tester.pumpWidget(MaterialApp(
        home: DesktopNetworkMonitor(
            read: () => initial.future,
            changes: events.stream,
            builder: (_, offline) => Text(offline ? 'offline' : 'online'))));
    events.add([ConnectivityResult.none]);
    await tester.pump();
    expect(find.text('offline'), findsOneWidget);
    initial.complete([ConnectivityResult.wifi]);
    await tester.pump();
    expect(find.text('offline'), findsOneWidget);
    for (final result in [
      <ConnectivityResult>[],
      [ConnectivityResult.none, ConnectivityResult.wifi],
      [ConnectivityResult.ethernet]
    ]) {
      events.add(result);
      await tester.pump();
      expect(find.text('online'), findsOneWidget);
    }
    events.addError(StateError('unavailable'));
    await tester.pump();
    expect(find.text('online'), findsOneWidget);
    expect(
        find.byWidgetPredicate(
            (w) => w is Semantics && w.properties.label == '网络状态暂不可用'),
        findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    expect(events.hasListener, isFalse);
    await tester.runAsync(events.close);
  });

  testWidgets('failed initial check is unknown and late completion is safe',
      (tester) async {
    final events = StreamController<List<ConnectivityResult>>(sync: true);
    final initial = Completer<List<ConnectivityResult>>();
    await tester.pumpWidget(MaterialApp(
        home: DesktopNetworkMonitor(
            read: () => initial.future,
            changes: events.stream,
            builder: (_, offline) => Text(offline ? 'offline' : 'online'))));
    initial.completeError(StateError('unavailable'));
    await tester.pump();
    expect(find.text('online'), findsOneWidget);
    events.add([ConnectivityResult.none]);
    await tester.pump();
    expect(find.text('offline'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await tester.runAsync(events.close);
    expect(tester.takeException(), isNull);
  });
}
