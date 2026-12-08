import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pilipala/common/widgets/playback_options_sheet.dart';

void main() {
  testWidgets('long player options keep cancel visible on a small screen',
      (tester) async {
    tester.view.physicalSize = const Size(360, 400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    var completed = false;
    String? result = 'pending';
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: Builder(
                builder: (context) => TextButton(
                      onPressed: () async {
                        result = await showPlaybackOptionsSheet<String>(
                            context: context,
                            builder: (context) =>
                                const SizedBox(height: 580, child: Text('选项')));
                        completed = true;
                      },
                      child: const Text('打开'),
                    )))));
    await tester.tap(find.text('打开'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(tester.getRect(find.text('取消')).bottom, lessThanOrEqualTo(400));
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
    expect(completed, true);
    expect(result, isNull);
    expect(find.text('选项'), findsNothing);
  });
}
