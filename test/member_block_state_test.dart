import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:hive/hive.dart';
import 'package:pilipala/http/black.dart';
import 'package:pilipala/pages/member/controller.dart';
import 'package:pilipala/utils/storage.dart';

void main() {
  late Directory directory;
  setUpAll(() async {
    directory = await Directory.systemTemp.createTemp('member-block-state-');
    Hive.init(directory.path);
    GStrorage.userInfo = await Hive.openBox('user');
    GStrorage.setting = await Hive.openBox('settings');
  });
  tearDownAll(() async {
    await Hive.close();
    await directory.delete(recursive: true);
  });

  testWidgets('本地屏蔽响应式切换按钮，解除后恢复真实关注状态', (tester) async {
    final controller = MemberController()..mid = 456;
    controller.attribute.value = 2;
    controller.attributeText.value = '已关注';
    await tester.pumpWidget(
        MaterialApp(home: Obx(() => Text(controller.relationButtonText))));
    expect(find.text('已关注'), findsOneWidget);
    await tester.runAsync(() => BlackHttp.setLocal(456, true));
    await tester.pump();
    expect(find.text('解除屏蔽'), findsOneWidget);
    expect(controller.attribute.value, 2);
    await tester.runAsync(() => BlackHttp.setLocal(456, false));
    await tester.pump();
    expect(find.text('已关注'), findsOneWidget);
    controller.attribute.value = 128;
    await tester.pump();
    expect(find.text('解除屏蔽'), findsOneWidget);
  });
}
