import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:get/get.dart';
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

  testWidgets('常访直播之间为细线，信息流保持灰带，头像布局紧凑', (tester) async {
    final data = FollowUpModel(
      upList: [UpItem(mid: 801, uname: '常访用户', face: '')],
      liveList: [LiveUserItem(mid: 802, uname: '直播用户', face: '', roomId: 1)],
    )..frequentLoaded = true;
    for (final brightness in Brightness.values) {
      await tester.pumpWidget(MaterialApp(
          theme: ThemeData(brightness: brightness),
          home: Scaffold(
              body: CustomScrollView(slivers: [UpPanel(upData: data)]))));
      await tester.pumpAndSettle();
      expect(find.text('最常访问'), findsOneWidget);
      expect(find.text('关注直播'), findsOneWidget);
      expect(find.text('最新动态'), findsOneWidget);
      expect(tester.widget<Text>(find.text('最常访问')).style,
          tester.widget<Text>(find.text('关注直播')).style);
      expect(tester.widget<Text>(find.text('更多 ›')).style,
          tester.widget<Text>(find.text('1人直播中')).style);
      final visitIcon = tester.widget<Icon>(find.byIcon(Icons.history_rounded));
      final liveIcon = tester.widget<Icon>(find.byIcon(Icons.live_tv_rounded));
      expect(visitIcon.size, liveIcon.size);
      expect(visitIcon.color, liveIcon.color);
      expect(tester.getTopLeft(find.text('最常访问')).dx,
          tester.getTopLeft(find.text('关注直播')).dx);
      for (final key in ['frequent-live-gap', 'header-feed-gap']) {
        final gap = find.byKey(ValueKey(key));
        expect(tester.getSize(gap).height, key == 'frequent-live-gap' ? 1 : 10);
        final box = tester.widget<ColoredBox>(
            find.descendant(of: gap, matching: find.byType(ColoredBox)));
        expect(box.color,
            isNot(Theme.of(tester.element(gap)).colorScheme.surface));
        if (key == 'frequent-live-gap') {
          expect(box.color.a, closeTo(0.08, 0.01));
        }
      }
      expect(tester.getSize(find.byType(CircleAvatar).first).width, 48);
      expect(
          tester.getTopLeft(find.text('关注直播')).dy,
          greaterThan(tester
              .getBottomLeft(find.byKey(const ValueKey('frequent-live-gap')))
              .dy));
      expect(
          tester.getTopLeft(find.text('最新动态')).dy,
          greaterThan(tester
              .getBottomLeft(find.byKey(const ValueKey('header-feed-gap')))
              .dy));
      expect(tester.takeException(), isNull);
    }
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

  testWidgets('头像水平对齐，单击进主页且返回后没有变淡选中状态', (tester) async {
    final data = FollowUpModel(upList: [
      UpItem(mid: 501, uname: '短名', face: ''),
      UpItem(mid: 502, uname: '一个很长的用户昵称', face: ''),
    ]);
    await tester.pumpWidget(GetMaterialApp(
      home: Scaffold(body: CustomScrollView(slivers: [UpPanel(upData: data)])),
      getPages: [
        GetPage(
            name: '/member', page: () => const Scaffold(body: Text('用户主页测试')))
      ],
    ));
    await tester.pumpAndSettle();
    final avatars = find.byType(CircleAvatar);
    expect(avatars, findsNWidgets(2));
    expect(
        tester.getCenter(avatars.first).dy, tester.getCenter(avatars.last).dy);
    final row = find.byType(UpPanel);
    expect(find.descendant(of: row, matching: find.byType(AnimatedOpacity)),
        findsNothing);
    for (final ink in tester.widgetList<InkWell>(
        find.descendant(of: row, matching: find.byType(InkWell)))) {
      expect(ink.onLongPress, isNull);
    }
    await tester.tap(avatars.first);
    await tester.pumpAndSettle();
    expect(find.text('用户主页测试'), findsOneWidget);
    expect(Get.parameters['mid'], '501');
    Get.back();
    await tester.pumpAndSettle();
    expect(find.byType(UpPanel), findsOneWidget);
    expect(
        find.descendant(
            of: find.byType(UpPanel), matching: find.byType(AnimatedOpacity)),
        findsNothing);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    Get.reset();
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
