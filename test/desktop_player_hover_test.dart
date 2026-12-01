import 'dart:io';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pilipala/plugin/pl_player/widgets/hover_region.dart';
import 'package:pilipala/plugin/pl_player/utils/fullscreen.dart';

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('only pointer movement within video shows controls',
      (tester) async {
    final changes = <bool>[];
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: Row(children: [
      SizedBox(
          width: 300,
          height: 300,
          child: PlayerHoverRegion(
              enabled: true,
              onVisibilityChanged: changes.add,
              child: const ColoredBox(color: Colors.black))),
      const Expanded(child: SizedBox.expand()),
    ]))));
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: const Offset(500, 100));
    await tester.pump();
    expect(changes, isEmpty);
    await mouse.moveTo(tester.getCenter(find.byType(PlayerHoverRegion)));
    await tester.pump();
    expect(changes.last, isTrue);
    await mouse.moveTo(const Offset(500, 100));
    await tester.pump();
    expect(changes.last, isFalse);
    final count = changes.length;
    await mouse.moveTo(const Offset(600, 120));
    await tester.pump();
    expect(changes.length, count);
    await mouse.removePointer();
  });

  test('macOS fullscreen uses paired window channel instead of plugin restore',
      () async {
    const channel = MethodChannel('pilipala/desktop_window');
    final calls = <String>[];
    binding.defaultBinaryMessenger.setMockMethodCallHandler(channel,
        (call) async {
      calls.add(call.method);
      return null;
    });
    try {
      await enterFullScreen();
      await exitFullScreen();
      expect(calls, ['enterPlayerFullscreen', 'exitPlayerFullscreen']);
    } finally {
      binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, null);
    }
  }, skip: !Platform.isMacOS);
}
