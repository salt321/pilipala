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
  testWidgets('空 desc 不遮住引用 OPUS，数字 rid 与坏节点不丢弃图片', (tester) async {
    final item = DynamicItemModel.fromJson({
      'type': 'DYNAMIC_TYPE_FORWARD',
      'modules': {},
      'orig': {
        'type': 'DYNAMIC_TYPE_WORD',
        'modules': {
          'module_dynamic': {
            'desc': {'text': '', 'rich_text_nodes': []},
            'major': {
              'type': 'MAJOR_TYPE_OPUS',
              'opus': {
                'summary': {
                  'text': '引用正文',
                  'rich_text_nodes': [
                    {
                      'type': 'RICH_TEXT_NODE_TYPE_TEXT',
                      'text': '引用正文',
                      'rid': 123
                    },
                    {
                      'type': 'RICH_TEXT_NODE_TYPE_EMOJI',
                      'text': '[表情]',
                      'emoji': 'invalid'
                    },
                    {'type': 'NEW_NODE_TYPE', 'text': '新类型文字'},
                  ],
                },
                'pics': [
                  {'url': '', 'width': 100, 'height': 100}
                ],
              },
            },
          },
        },
      },
    });
    final opus = item.orig!.modules!.moduleDynamic!.major!.opus!;
    expect(opus.pics, hasLength(1));
    expect(opus.summary!.richTextNodes!.first.rid, '123');
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
      body: DynamicPanel(item: item, showActions: false),
    )));
    expect(find.textContaining('引用正文', findRichText: true), findsOneWidget);
    expect(find.textContaining('[表情]', findRichText: true), findsOneWidget);
    expect(find.textContaining('新类型文字', findRichText: true), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
