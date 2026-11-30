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
    directory = await Directory.systemTemp.createTemp('dynamic-gap-');
    Hive.init(directory.path);
    GStrorage.setting = await Hive.openBox('settings');
    GStrorage.userInfo = await Hive.openBox('user');
  });
  tearDownAll(() async {
    await Hive.close();
    await directory.delete(recursive: true);
  });

  testWidgets('浅色和深色列表均显示10px中性灰分隔', (tester) async {
    for (final brightness in Brightness.values) {
      await tester.pumpWidget(MaterialApp(
          theme: ThemeData(brightness: brightness),
          home: Scaffold(
              body:
                  DynamicPanel(item: DynamicItemModel(), showActions: false))));
      await tester.pumpAndSettle();
      final gap = find.byKey(const ValueKey('dynamic-card-gap'));
      expect(gap, findsOneWidget);
      expect(tester.getSize(gap).height, 10);
      final box = tester.widget<ColoredBox>(
          find.descendant(of: gap, matching: find.byType(ColoredBox)));
      expect(
          box.color,
          brightness == Brightness.dark
              ? const Color(0xFF121212)
              : const Color(0xFFF1F2F3));
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('详情页与嵌套转发不重复显示列表分隔', (tester) async {
    for (final nested in [false, true]) {
      await tester.pumpWidget(MaterialApp(
          home: Scaffold(
              body: DynamicPanel(
                  item: DynamicItemModel(),
                  source: nested ? null : 'detail',
                  nested: nested,
                  showActions: false))));
      expect(find.byKey(const ValueKey('dynamic-card-gap')), findsNothing);
    }
  });
}
