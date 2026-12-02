import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pilipala/common/widgets/desktop_mascot.dart';

void main() {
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
