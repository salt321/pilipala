import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:pilipala/http/black.dart';
import 'package:pilipala/models/dynamics/result.dart';
import 'package:pilipala/models/dynamics/up.dart';
import 'package:pilipala/models/follow/result.dart';
import 'package:pilipala/pages/dynamics/widgets/author_panel.dart';
import 'package:pilipala/pages/dynamics/widgets/up_panel.dart';
import 'package:pilipala/utils/storage.dart';

void main() {
  late Directory directory;
  setUpAll(() async {
    directory = await Directory.systemTemp.createTemp('dynamic-ui-');
    Hive.init(directory.path);
    GStrorage.setting = await Hive.openBox('settings');
    GStrorage.userInfo = await Hive.openBox('user');
  });
  tearDownAll(() async {
    await Hive.close();
    await directory.delete(recursive: true);
  });

  testWidgets('最常访问成功及空状态使用真实加载状态', (tester) async {
    final data = FollowUpModel()
      ..applyFrequentUsers([
        FollowItemModel(mid: 90, uname: '常访问用户', face: ''),
      ]);
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: CustomScrollView(slivers: [UpPanel(upData: data)]))));
    await tester.pumpAndSettle();
    expect(find.text('最常访问'), findsOneWidget);
    expect(find.text('常访问用户'), findsOneWidget);
    data.applyFrequentUsers([]);
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: CustomScrollView(slivers: [UpPanel(upData: data)]))));
    await tester.pumpAndSettle();
    expect(find.text('暂无可显示的最常访问用户'), findsOneWidget);
  });

  testWidgets('失败保留关注列表并明确提示下拉重试', (tester) async {
    final data =
        FollowUpModel(upList: [UpItem(mid: 91, uname: '关注用户', face: '')])
          ..frequentFailed = true;
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: CustomScrollView(slivers: [UpPanel(upData: data)]))));
    await tester.pumpAndSettle();
    expect(find.text('关注动态'), findsOneWidget);
    expect(find.text('最常访问'), findsNothing);
    expect(find.text('最常访问加载失败，暂显示关注动态；下拉可重试'), findsOneWidget);
  });

  testWidgets('文字动态也有底部菜单，取消不会改变关注', (tester) async {
    final author = ModuleAuthorModel(mid: 77, name: '测试用户', following: true);
    final item = DynamicItemModel(
        idStr: '123456',
        type: 'DYNAMIC_TYPE_WORD',
        modules: ItemModulesModel(moduleAuthor: author));
    await tester
        .pumpWidget(MaterialApp(home: Scaffold(body: AuthorPanel(item: item))));
    await tester.tap(find.byTooltip('更多操作'));
    await tester.pumpAndSettle();
    expect(find.text('分享'), findsOneWidget);
    expect(find.text('取消关注'), findsOneWidget);
    expect(find.text('屏蔽用户'), findsOneWidget);
    expect(find.text('稍后再看'), findsNothing);
    expect(find.text('打开动态网页举报'), findsOneWidget);
    await tester.tap(find.text('取消关注'));
    // 确认期间底层菜单保留忙碌动画，不等待其停止。
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('取消关注？'), findsOneWidget);
    await tester.tap(find.widgetWithText(TextButton, '取消'));
    await tester.pumpAndSettle();
    expect(author.following, true);
    expect(tester.takeException(), isNull);
  });

  testWidgets('双行头像区兼容大字和暗色，屏蔽后立即移除头像', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final data = FollowUpModel(
      upList: [UpItem(mid: 78, uname: '关注用户', face: '', hasUpdate: true)],
      liveList: [LiveUserItem(mid: 79, uname: '直播用户', face: '', roomId: 1)],
    );
    await tester.pumpWidget(MaterialApp(
        theme: ThemeData.dark(),
        home: MediaQuery(
            data: const MediaQueryData(textScaler: TextScaler.linear(1.6)),
            child: Scaffold(
                body: CustomScrollView(slivers: [UpPanel(upData: data)])))));
    await tester.pumpAndSettle();
    expect(find.text('关注动态'), findsOneWidget);
    expect(find.text('直播中'), findsOneWidget);
    expect(find.text('关注用户'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.runAsync(() => BlackHttp.setLocal(78, true));
    await tester.pumpAndSettle();
    expect(find.text('关注用户'), findsNothing);
    expect(find.text('直播用户'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
