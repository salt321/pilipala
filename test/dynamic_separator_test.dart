import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/rendering.dart';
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
      final colors = Theme.of(tester.element(gap)).colorScheme;
      expect(
          box.color,
          Color.alphaBlend(
              colors.onSurface.withValues(alpha: 0.12), colors.surface));
      expect(box.color, isNot(colors.surface));
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('真实Sliver列表中灰色主题下分隔被绘制且未被相邻卡片覆盖', (tester) async {
    final boundaryKey = GlobalKey();
    final theme = ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.blue).copyWith(
            surface: const Color(0xFFF1F2F3), onSurface: Colors.black));
    await tester.pumpWidget(MaterialApp(
        theme: theme,
        home: Scaffold(
            body: RepaintBoundary(
                key: boundaryKey,
                child: CustomScrollView(slivers: [
                  SliverList(
                      delegate: SliverChildBuilderDelegate(
                          (context, index) => DynamicPanel(
                              item: DynamicItemModel(), showActions: false),
                          childCount: 2)),
                ])))));
    await tester.pumpAndSettle();
    final gaps = find.byKey(const ValueKey('dynamic-card-gap'));
    expect(gaps, findsNWidgets(2));
    final gap = tester.getRect(gaps.first);
    final boundary =
        boundaryKey.currentContext!.findRenderObject() as RenderRepaintBoundary;
    final local = boundary.globalToLocal(gap.center);
    final image =
        (await tester.runAsync(() => boundary.toImage(pixelRatio: 1)))!;
    final bytes = await tester
        .runAsync(() => image.toByteData(format: ui.ImageByteFormat.rawRgba));
    final offset = (local.dy.floor() * image.width + local.dx.floor()) * 4;
    final pixel = Color.fromARGB(
        bytes!.getUint8(offset + 3),
        bytes.getUint8(offset),
        bytes.getUint8(offset + 1),
        bytes.getUint8(offset + 2));
    final expected = Color.alphaBlend(
        Colors.black.withValues(alpha: 0.12), theme.colorScheme.surface);
    expect(pixel.value, expected.value);
    expect(pixel, isNot(theme.colorScheme.surface));
    image.dispose();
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
