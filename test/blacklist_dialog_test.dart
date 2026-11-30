import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:pilipala/common/widgets/blacklist_dialog.dart';
import 'package:pilipala/utils/storage.dart';
import 'package:pilipala/http/black.dart';
import 'package:pilipala/models/user/info.dart';

void main() {
  late Directory directory;
  setUpAll(() async {
    directory = await Directory.systemTemp.createTemp('blacklist-dialog-');
    Hive.init(directory.path);
    GStrorage.regAdapter();
    GStrorage.setting = await Hive.openBox('settings');
    GStrorage.userInfo = await Hive.openBox('user');
    await GStrorage.userInfo.put('userInfoCache', UserInfoData(mid: 1));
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

  testWidgets('解除默认范围匹配本地、服务器和双来源', (tester) async {
    for (final entry in {201: 0, 202: 1, 203: 2}.entries) {
      await tester.runAsync(() async {
        if (entry.value != 1) await BlackHttp.setLocal(entry.key, true);
        if (entry.value != 0) await BlackHttp.recordRelation(1, entry.key, true);
      });
      await tester.pumpWidget(MaterialApp(
          home: Scaffold(
              body: BlacklistDialog(
                  key: ValueKey(entry.key),
                  mid: entry.key,
                  name: '测试',
                  removing: true))));
      expect(
          tester
              .widget<RadioListTile<int>>(find.byType(RadioListTile<int>).first)
              .groupValue,
          entry.value);
    }
  });

  testWidgets('确认前取消不会修改名单', (tester) async {
    final before = BlackHttp.blockedIds;
    await tester.pumpWidget(MaterialApp(
        home: Builder(
            builder: (context) => Scaffold(
                body: TextButton(
                    onPressed: () => showDialog<void>(
                        context: context,
                        builder: (_) =>
                            const BlacklistDialog(mid: 999, name: '测试')),
                    child: const Text('打开'))))));
    await tester.tap(find.text('打开'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
    expect(find.byType(BlacklistDialog), findsNothing);
    expect(BlackHttp.blockedIds, before);
  });
}
