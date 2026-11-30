import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:pilipala/models/dynamics/result.dart';
import 'package:pilipala/pages/dynamics/widgets/dynamic_panel.dart';
import 'package:pilipala/utils/storage.dart';

void main() {
  late Directory directory;
  setUpAll(() async {
    directory = await Directory.systemTemp.createTemp('quoted-dynamic-');
    Hive.init(directory.path);
    GStrorage.setting = await Hive.openBox('settings');
    GStrorage.userInfo = await Hive.openBox('user');
  });
  tearDownAll(() async {
    await Hive.close();
    await directory.delete(recursive: true);
  });
  testWidgets('再次转发保留最底层正文并启用原文点击', (tester) async {
    final item = DynamicItemModel.fromJson({
      'type': 'DYNAMIC_TYPE_FORWARD',
      'modules': {},
      'orig': {
        'id_str': '11',
        'type': 'DYNAMIC_TYPE_FORWARD',
        'modules': {},
        'orig': {
          'id_str': '12',
          'type': 'DYNAMIC_TYPE_WORD',
          'modules': {
            'module_dynamic': {
              'desc': {'text': '最底层原文', 'rich_text_nodes': []}
            },
          }
        },
      },
    });
    expect(item.orig?.orig?.isStr, '12');
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: SingleChildScrollView(
                child: DynamicPanel(item: item, showActions: false)))));
    expect(find.text('最底层原文'), findsOneWidget);
    final panels = tester.widgetList<DynamicPanel>(find.byType(DynamicPanel));
    expect(
        panels
            .where((panel) => panel.nested)
            .every((panel) => panel.openDetailOnTap),
        true);
    expect(tester.takeException(), isNull);
  });
  testWidgets('缺失引用明确提示而非空白', (tester) async {
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: DynamicPanel(
                item: DynamicItemModel(type: 'DYNAMIC_TYPE_FORWARD'),
                showActions: false))));
    expect(find.textContaining('原动态暂不可用'), findsOneWidget);
  });
  test('引用深度有界', () {
    Map<String, dynamic> json = {'type': 'DYNAMIC_TYPE_WORD', 'modules': {}};
    for (var i = 0; i < 30; i++) {
      json = {'type': 'DYNAMIC_TYPE_FORWARD', 'modules': {}, 'orig': json};
    }
    var original = ItemOrigModel.fromJson(json);
    var depth = 1;
    while (original.orig != null) {
      depth++;
      original = original.orig!;
    }
    expect(depth, 8);
  });
}
