import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:hive/hive.dart';
import 'package:pilipala/models/dynamics/result.dart';
import 'package:pilipala/pages/dynamics/detail/view.dart';
import 'package:pilipala/utils/storage.dart';

void main() {
  late Directory directory;
  setUpAll(() async {
    directory = await Directory.systemTemp.createTemp('dynamic-detail-');
    Hive.init(directory.path);
    GStrorage.setting = await Hive.openBox('settings');
    GStrorage.userInfo = await Hive.openBox('user');
  });
  tearDownAll(() async {
    await Hive.close();
    await directory.delete(recursive: true);
  });
  tearDown(() => Get.reset());

  testWidgets('引用原文无评论标识时详情仍显示正文且不触发 Obx 错误', (tester) async {
    final item = DynamicItemModel.fromJson({
      'id_str': 'quoted-no-comment',
      'type': 'DYNAMIC_TYPE_WORD',
      'modules': {
        'module_dynamic': {
          'desc': {'text': '引用原文应当可见'},
        },
      },
    });
    await tester.pumpWidget(GetMaterialApp(
      home: Scaffold(
          body: TextButton(
        onPressed: () => Get.toNamed('/dynamicDetail', arguments: {
          'item': item,
          'floor': 1,
        }),
        child: const Text('打开原文'),
      )),
      getPages: [
        GetPage(name: '/dynamicDetail', page: () => const DynamicDetailPage())
      ],
    ));
    await tester.tap(find.text('打开原文'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('引用原文应当可见'), findsOneWidget);
    expect(find.text('该动态没有可用的评论标识'), findsOneWidget);
    expect(find.byType(FloatingActionButton), findsNothing);
    expect(find.text('点击重试'), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
