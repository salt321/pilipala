import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pilipala/common/widgets/desktop_mascot.dart';

void main() {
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
