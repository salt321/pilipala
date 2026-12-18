import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:hive/hive.dart';
import 'package:pilipala/common/widgets/video_card_v.dart';
import 'package:pilipala/models/model_rec_video_item.dart';
import 'package:pilipala/models/user/info.dart';
import 'package:pilipala/pages/home/controller.dart';
import 'package:pilipala/pages/home/view.dart' as home;
import 'package:pilipala/utils/storage.dart';

void main() {
  late Directory directory;
  setUpAll(() async {
    directory = await Directory.systemTemp.createTemp('home-header-');
    Hive.init(directory.path);
    GStrorage.regAdapter();
    GStrorage.setting = await Hive.openBox('settings');
    GStrorage.userInfo = await Hive.openBox('user');
  });
  tearDownAll(() async {
    await Hive.close();
    await directory.delete(recursive: true);
  });

  testWidgets('账号在左消息在右，长搜索词在窄屏大字下不溢出', (tester) async {
    tester.view.physicalSize = const Size(320, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final controller = HomeController();
    controller.defaultSearch.value = '一个非常非常长的搜索词用于检查搜索框宽度限制';
    var accountOpens = 0;
    await tester.pumpWidget(GetMaterialApp(
        home: Scaffold(
            body: MediaQuery(
      data: const MediaQueryData(textScaler: TextScaler.linear(1.6)),
      child: home.UserInfoWidget(
          top: 0,
          userLogin: controller.userLogin,
          userFace: '',
          callback: () => accountOpens++,
          ctr: controller),
    ))));
    expect(tester.getCenter(find.byType(home.DefaultUser)).dx,
        lessThan(tester.getCenter(find.byType(home.SearchBar)).dx));
    expect(tester.getCenter(find.byType(home.SearchBar)).dx,
        lessThan(tester.getCenter(find.byIcon(Icons.mail_outline)).dx));
    expect(find.byIcon(Icons.notifications_none), findsNothing);
    expect(tester.takeException(), isNull);
    await tester.tap(find.byTooltip('登录查看消息'));
    expect(accountOpens, 1);
    controller.userLogin.value = true;
    await tester.pump();
    expect(find.byTooltip('消息'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('缓存首帧暂缓绘制统计，显示后标题和作者位置不变', (tester) async {
    final video = RecVideoItemModel.fromJson({
      'title': '标题',
      'goto': 'av',
      'owner': {'name': '作者'},
      'stat': {'view': 123, 'danmaku': 45},
      'pubdate': 1700000000,
    });
    for (final columns in [1, 2]) {
      Rect? author;
      Rect? title;
      for (final deferred in [true, false]) {
        await tester.pumpWidget(MaterialApp(
          home: Scaffold(
            body: MediaQuery(
              data: const MediaQueryData(textScaler: TextScaler.linear(1.4)),
              child: VideoContent(
                videoItem: video,
                crossAxisCount: columns,
                deferStats: deferred,
              ),
            ),
          ),
        ));
        author ??= tester.getRect(find.text('作者'));
        title ??= tester.getRect(find.text('标题'));
        expect(tester.getRect(find.text('作者')), author);
        expect(tester.getRect(find.text('标题')), title);
        expect(find.text('123'), findsOneWidget);
        final hidden = find.ancestor(
          of: find.byType(VideoStat),
          matching: find.byWidgetPredicate((w) => w is Opacity && w.opacity == 0),
        );
        expect(hidden, deferred ? findsOneWidget : findsNothing);
        expect(tester.takeException(), isNull);
      }
    }
  });

  test('登录状态更新同时更新头像', () async {
    final controller = HomeController();
    await GStrorage.userInfo
        .put('userInfoCache', UserInfoData(mid: 1, face: 'avatar'));
    controller.updateLoginStatus(true);
    expect(controller.userLogin.value, true);
    expect(controller.userFace.value, 'avatar');
    await GStrorage.userInfo.delete('userInfoCache');
    controller.updateLoginStatus(false);
    expect(controller.userLogin.value, false);
    expect(controller.userFace.value, '');
  });
}
