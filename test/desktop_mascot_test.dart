import 'dart:ui' show ViewFocusEvent, ViewFocusState, ViewFocusDirection;
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pilipala/common/widgets/desktop_mascot.dart';

void main() {
  testWidgets('eyes follow distant window pointer and reset when it leaves',
      (tester) async {
    await tester.pumpWidget(const MaterialApp(
        home: Scaffold(body: Center(child: DesktopMascot()))));
    final paint = find.descendant(
        of: find.byType(DesktopMascot), matching: find.byType(CustomPaint));
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: const Offset(700, 500));
    await mouse.moveTo(const Offset(750, 550));
    await tester.pump();
    expect(
        paint,
        paints
          ..something((method, args) =>
              method == #drawOval &&
              (args.first as Rect).center.dx > 43.5 &&
              (args.first as Rect).center.dy > 27));
    await mouse.moveTo(const Offset(50, 50));
    await tester.pump();
    expect(
        paint,
        paints
          ..something((method, args) =>
              method == #drawOval &&
              (args.first as Rect).center.dx < 26.5 &&
              (args.first as Rect).center.dy < 27));
    await mouse.removePointer();
    await tester.pump();
    expect(
        paint,
        paints
          ..something((method, args) =>
              method == #drawOval &&
              (args.first as Rect).center == const Offset(27, 27)));
    await tester.pumpWidget(const SizedBox());
    expect(tester.takeException(), isNull);
  });

  testWidgets('login event jumps once, does not replay on mount or rebuild',
      (tester) async {
    Widget page(int version, {bool offline = false, bool reduced = false}) =>
        MaterialApp(
            home: MediaQuery(
          data: MediaQueryData(disableAnimations: reduced),
          child: Scaffold(
              body: DesktopMascot(
                  loginSuccessVersion: version,
                  loading: true,
                  disconnected: offline)),
        ));
    Finder status(String value) => find.byWidgetPredicate(
        (w) => w is Semantics && w.properties.value == value);
    double height() => tester
        .widget<Transform>(find.byKey(const ValueKey('mascot-settle')))
        .transform
        .getTranslation()
        .y;
    await tester.pumpWidget(page(4));
    expect(status('登录成功'), findsNothing);
    expect(height(), 0);
    await tester.pumpWidget(page(5));
    expect(status('登录成功'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 450));
    expect(height(), closeTo(-5, .01));
    await tester.pumpWidget(page(5));
    await tester.pump(const Duration(milliseconds: 451));
    expect(status('正在加载'), findsOneWidget);
    expect(height(), 0);
    await tester.pumpWidget(page(6));
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pumpWidget(page(6, offline: true));
    expect(status('网络已断开'), findsOneWidget);
    await tester.pumpWidget(page(7, reduced: true));
    expect(status('登录成功'), findsNothing);
    await tester.pumpWidget(const SizedBox());
    expect(tester.takeException(), isNull);
  });

  testWidgets('disconnected overrides loading and recovers without stale pause',
      (tester) async {
    Widget page(bool offline) => MaterialApp(
        home: Scaffold(
            body: DesktopMascot(
                disconnected: offline, loading: true, playing: true)));
    await tester.pumpWidget(page(true));
    final paint = find.descendant(
        of: find.byType(DesktopMascot), matching: find.byType(CustomPaint));
    expect(
        find.byWidgetPredicate(
            (w) => w is Semantics && w.properties.value == '网络已断开'),
        findsOneWidget);
    expect(
        paint,
        paints
          ..something((method, args) =>
              method == #drawLine &&
              args[0] == const Offset(30, 44) &&
              args[1] == const Offset(46, 58)));
    await tester.pumpWidget(page(false));
    await tester.pump(const Duration(milliseconds: 200));
    expect(
        find.byWidgetPredicate(
            (w) => w is Semantics && w.properties.value == '正在加载'),
        findsOneWidget);
    expect(
        paint,
        isNot(paints
          ..something((method, args) =>
              method == #drawLine && args[0] == const Offset(30, 44))));
    await tester.pumpWidget(const SizedBox());
    expect(tester.takeException(), isNull);
  });

  testWidgets('loading takes priority and moves a dot without moving the body',
      (tester) async {
    Widget page(bool loading) => MaterialApp(
        home: Scaffold(
            body: DesktopMascot(
                loading: loading,
                playing: loading,
                paused: true,
                playbackIdentity: 'video')));
    await tester.pumpWidget(page(true));
    await tester.pump();
    final paint = find.descendant(
        of: find.byType(DesktopMascot), matching: find.byType(CustomPaint));
    expect(
        find.byWidgetPredicate((widget) =>
            widget is Semantics && widget.properties.value == '正在加载'),
        findsOneWidget);
    expect(
        paint,
        paints
          ..something((method, args) =>
              method == #drawCircle &&
              args[1] == 1.8 &&
              (args[0] as Offset).dx > 42));
    await tester.pump(const Duration(milliseconds: 500));
    expect(
        paint,
        paints
          ..something((method, args) =>
              method == #drawCircle &&
              args[1] == 1.8 &&
              (args[0] as Offset).dy > 55));
    expect(
        tester
            .widget<Transform>(find.byKey(const ValueKey('mascot-settle')))
            .transform
            .getTranslation()
            .y,
        0);
    await tester.pumpWidget(page(false));
    await tester.pump(const Duration(milliseconds: 448));
    expect(
        find.byWidgetPredicate((widget) =>
            widget is Semantics && widget.properties.value == '已暂停'),
        findsOneWidget);
    expect(
        paint,
        isNot(paints
          ..something(
              (method, args) => method == #drawCircle && args[1] == 1.8)));
    expect(
        paint,
        isNot(paints
          ..something((method, args) =>
              method == #drawOval &&
              (args.first as Rect).width == 4 &&
              (args.first as Rect).height < 1)));
    expect(tester.binding.hasScheduledFrame, isFalse);
    await tester.pumpWidget(const SizedBox());
    expect(tester.takeException(), isNull);
  });

  testWidgets('loading respects reduced motion and window focus',
      (tester) async {
    Widget page(bool reduced) => MaterialApp(
        home: MediaQuery(
            data: MediaQueryData(disableAnimations: reduced),
            child: const Scaffold(body: DesktopMascot(loading: true))));
    await tester.pumpWidget(page(true));
    await tester.pump(const Duration(seconds: 10));
    expect(tester.binding.hasScheduledFrame, isFalse);
    await tester.pumpWidget(page(false));
    await tester.pump(const Duration(milliseconds: 200));
    expect(tester.binding.hasScheduledFrame, isTrue);
    tester.binding.handleViewFocusChanged(ViewFocusEvent(
        viewId: tester.view.viewId,
        state: ViewFocusState.unfocused,
        direction: ViewFocusDirection.undefined));
    await tester.pump();
    await tester.pump(const Duration(seconds: 10));
    expect(tester.binding.hasScheduledFrame, isFalse);
    tester.binding.handleViewFocusChanged(ViewFocusEvent(
        viewId: tester.view.viewId,
        state: ViewFocusState.focused,
        direction: ViewFocusDirection.undefined));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    expect(tester.binding.hasScheduledFrame, isTrue);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 10));
    expect(tester.takeException(), isNull);
  });
  testWidgets('pause settles and blinks exactly once, then remains quiet',
      (tester) async {
    Widget page(bool playing, bool paused) => MaterialApp(
        home: Scaffold(
            body: DesktopMascot(
                playing: playing,
                paused: paused,
                playbackIdentity: 'video-1')));
    final paint = find.descendant(
        of: find.byType(DesktopMascot), matching: find.byType(CustomPaint));
    final closedEyes = paints
      ..something((method, args) =>
          method == #drawOval &&
          (args.first as Rect).width == 4 &&
          (args.first as Rect).height < 1);
    await tester.pumpWidget(page(true, false));
    await tester.pumpWidget(page(false, true));
    await tester.pump(const Duration(milliseconds: 448));
    expect(paint, closedEyes);
    expect(
        find.byWidgetPredicate((widget) =>
            widget is Semantics && widget.properties.value == '已暂停'),
        findsOneWidget);
    await tester.pump(const Duration(milliseconds: 192));
    expect(paint, isNot(closedEyes));
    final settled = tester
        .widget<Transform>(find.byKey(const ValueKey('mascot-settle')))
        .transform;
    expect(settled.getTranslation().y, closeTo(0, .001));
    await tester.pump(const Duration(seconds: 10));
    expect(tester.binding.hasScheduledFrame, isFalse);
    await tester.pumpWidget(page(false, true));
    await tester.pump(const Duration(milliseconds: 448));
    expect(paint, isNot(closedEyes));
    expect(tester.binding.hasScheduledFrame, isFalse);
    await tester.pumpWidget(page(true, false));
    await tester.pumpWidget(page(false, true));
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pumpWidget(page(true, false));
    await tester.pump(const Duration(milliseconds: 348));
    expect(paint, isNot(closedEyes));
    await tester.pumpWidget(const SizedBox());
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'initial pause, source replacement and reduced motion do not blink',
      (tester) async {
    Widget page(bool playing, bool paused, String source,
            {bool reduced = false}) =>
        MaterialApp(
            home: MediaQuery(
                data: MediaQueryData(disableAnimations: reduced),
                child: Scaffold(
                    body: DesktopMascot(
                        playing: playing,
                        paused: paused,
                        playbackIdentity: source))));
    final paint = find.descendant(
        of: find.byType(DesktopMascot), matching: find.byType(CustomPaint));
    final closedEyes = paints
      ..something((method, args) =>
          method == #drawOval &&
          (args.first as Rect).width == 4 &&
          (args.first as Rect).height < 1);
    await tester.pumpWidget(page(false, true, 'first'));
    await tester.pump(const Duration(milliseconds: 448));
    expect(paint, isNot(closedEyes));
    await tester.pumpWidget(page(true, false, 'first'));
    await tester.pumpWidget(page(false, true, 'second'));
    await tester.pump(const Duration(milliseconds: 448));
    expect(paint, isNot(closedEyes));
    await tester.pumpWidget(page(true, false, 'second', reduced: true));
    await tester.pumpWidget(page(false, true, 'second', reduced: true));
    await tester.pump(const Duration(milliseconds: 448));
    expect(paint, isNot(closedEyes));
    expect(tester.binding.hasScheduledFrame, isFalse);
    await tester.pumpWidget(page(true, false, 'second'));
    await tester
        .pumpWidget(page(false, false, 'second')); // Buffering/end, not paused.
    await tester.pump(const Duration(milliseconds: 448));
    expect(paint, isNot(closedEyes));
    await tester.pumpWidget(const SizedBox());
    expect(tester.takeException(), isNull);
  });
  testWidgets(
      'playing changes expression and starts motion, pause restores idle',
      (tester) async {
    final playing = ValueNotifier(false);
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: ValueListenableBuilder<bool>(
                valueListenable: playing,
                builder: (_, value, __) =>
                    Center(child: DesktopMascot(playing: value))))));
    final paint = find.descendant(
        of: find.byType(DesktopMascot), matching: find.byType(CustomPaint));
    final idlePainter = tester.widget<CustomPaint>(paint).painter!;
    playing.value = true;
    await tester.pump();
    expect(
        find.byWidgetPredicate((widget) =>
            widget is Semantics && widget.properties.value == '正在播放'),
        findsOneWidget);
    final happyPainter = tester.widget<CustomPaint>(paint).painter!;
    expect(happyPainter.shouldRepaint(idlePainter), isTrue);
    await tester.pump(const Duration(milliseconds: 500));
    expect(
        tester.widget<CustomPaint>(paint).painter!.shouldRepaint(happyPainter),
        isTrue);
    playing.value = false;
    await tester.pump();
    expect(
        find.byWidgetPredicate(
            (widget) => widget is Semantics && widget.properties.value == '待机'),
        findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    playing.dispose();
    await tester.pump(const Duration(seconds: 8));
    expect(tester.takeException(), isNull);
  });

  testWidgets('playing expression stays static with reduced motion',
      (tester) async {
    await tester.pumpWidget(const MaterialApp(
        home: MediaQuery(
            data: MediaQueryData(disableAnimations: true),
            child: Scaffold(body: DesktopMascot(playing: true)))));
    expect(
        find.byWidgetPredicate((widget) =>
            widget is Semantics && widget.properties.value == '正在播放'),
        findsOneWidget);
    await tester.pump(const Duration(seconds: 10));
    expect(tester.binding.hasScheduledFrame, isFalse);
    await tester.pumpWidget(const SizedBox());
  });
  testWidgets('mascot greets pointer and releases animation on disposal',
      (tester) async {
    await tester.pumpWidget(const MaterialApp(
        home: Scaffold(body: Center(child: DesktopMascot()))));
    final tilt = find.byKey(const ValueKey('mascot-tilt'));
    expect(find.byType(Image), findsNothing);
    expect(find.byType(CustomPaint), findsWidgets);
    final initial = tester.widget<Transform>(tilt).transform.clone();
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    await mouse.moveTo(tester.getCenter(find.byType(DesktopMascot)));
    await tester.pumpAndSettle();
    expect(tester.widget<Transform>(tilt).transform, isNot(initial));
    await mouse.moveTo(Offset.zero);
    await tester.pumpAndSettle();
    expect(tester.widget<Transform>(tilt).transform, initial);
    await tester.pump(const Duration(seconds: 4));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 8));
    expect(tester.takeException(), isNull);
    await mouse.removePointer();
  });
  testWidgets('reduce motion keeps greeting still', (tester) async {
    await tester.pumpWidget(const MaterialApp(
        home: MediaQuery(
            data: MediaQueryData(disableAnimations: true),
            child: Scaffold(body: Center(child: DesktopMascot())))));
    final tilt = find.byKey(const ValueKey('mascot-tilt'));
    final initial = tester.widget<Transform>(tilt).transform.clone();
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    await mouse.moveTo(tester.getCenter(find.byType(DesktopMascot)));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 8));
    expect(tester.widget<Transform>(tilt).transform, initial);
    expect(tester.binding.hasScheduledFrame, isFalse);
    await tester.pumpWidget(const SizedBox());
    await mouse.removePointer();
  });
}
