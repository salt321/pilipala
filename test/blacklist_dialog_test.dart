import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:pilipala/common/widgets/blacklist_dialog.dart';
import 'package:pilipala/utils/storage.dart';

void main() {
  late Directory directory;
  setUpAll(() async {
    directory = await Directory.systemTemp.createTemp('blacklist-dialog-');
    Hive.init(directory.path);
    GStrorage.userInfo = await Hive.openBox('user');
  });
  tearDownAll(() async {
    await Hive.close();
    await directory.delete(recursive: true);
  });

  testWidgets('默认仅本地屏蔽，三个范围可以切换', (tester) async {
    await tester.pumpWidget(const MaterialApp(
        home: Scaffold(body: BlacklistDialog(mid: 123, name: '测试用户'))));
    final radios = find.byType(RadioListTile<int>);
    expect(radios, findsNWidgets(3));
    expect(tester.widget<RadioListTile<int>>(radios.first).groupValue, 0);
    await tester.tap(find.text('仅 B站拉黑'));
    await tester.pump();
    expect(tester.widget<RadioListTile<int>>(radios.first).groupValue, 1);
    await tester.tap(find.text('本地屏蔽 + B站拉黑'));
    await tester.pump();
    expect(tester.widget<RadioListTile<int>>(radios.first).groupValue, 2);
    expect(find.text('确认屏蔽'), findsOneWidget);
  });

  testWidgets('解除弹窗明确说明解除范围', (tester) async {
    await tester.pumpWidget(const MaterialApp(
        home: Scaffold(
            body: BlacklistDialog(mid: 123, name: '测试用户', removing: true))));
    expect(find.text('解除本地屏蔽'), findsOneWidget);
    expect(find.text('解除 B站拉黑'), findsOneWidget);
    expect(find.text('同时解除两种屏蔽'), findsOneWidget);
    expect(find.text('确认解除'), findsOneWidget);
  });
}
