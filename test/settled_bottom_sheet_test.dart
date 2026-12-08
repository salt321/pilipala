import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pilipala/common/widgets/settled_bottom_sheet.dart';

void main() {
  testWidgets('返回结果在退出动画完成后交付', (tester) async {
    var finished = false;
    int? result;
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: Builder(
      builder: (context) => TextButton(
          onPressed: () async {
            result = await showSettledBottomSheet<int>(
                context: context,
                builder: (context) => SizedBox(
                    height: 200,
                    child: TextButton(
                        onPressed: () => Navigator.pop(context, 7),
                        child: const Text('选择'))));
            finished = true;
          },
          child: const Text('打开')),
    ))));
    await tester.tap(find.text('打开'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('选择'));
    await tester.pump();
    expect(finished, false);
    await tester.pump(const Duration(milliseconds: 50));
    expect(finished, false);
    await tester.pumpAndSettle();
    expect(finished, true);
    expect(result, 7);
    expect(tester.takeException(), isNull);
  });
}
