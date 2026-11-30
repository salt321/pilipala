import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:hive/hive.dart';
import 'package:pilipala/models/user/fav_folder.dart';
import 'package:pilipala/models/user/info.dart';
import 'package:pilipala/models/user/stat.dart';
import 'package:pilipala/pages/media/controller.dart';
import 'package:pilipala/pages/media/view.dart';
import 'package:pilipala/pages/mine/controller.dart';
import 'package:pilipala/utils/storage.dart';

class TestMediaController extends MediaController {
  @override
  void onInit() {}
  @override
  Future<dynamic> queryFavFolder() async {
    return {'status': true, 'data': favFolderData.value};
  }
}

class TestMineController extends MineController {
  @override
  void onInit() {}
  @override
  Future queryUserInfo() async => {'status': true};
}

void main() {
  late Directory directory;
  late TestMediaController media;
  late TestMineController account;
  setUpAll(() async {
    directory = await Directory.systemTemp.createTemp('my-page-');
    Hive.init(directory.path);
    GStrorage.setting = await Hive.openBox('settings');
    GStrorage.userInfo = await Hive.openBox('user');
  });
  setUp(() {
    media = TestMediaController();
    account = TestMineController();
    Get.put<MediaController>(media);
    Get.put<MineController>(account);
  });
  tearDown(() {
    Get.reset();
    media.scrollController.dispose();
  });
  tearDownAll(() async {
    await Hive.close();
    await directory.delete(recursive: true);
  });

  testWidgets('访客保留本地功能，无商业入口，底部只有设置', (tester) async {
    await tester.pumpWidget(GetMaterialApp(home: const MediaPage(), getPages: [
      GetPage(
          name: '/offlineMedia',
          page: () => const Scaffold(body: Text('本地缓存测试页'))),
    ]));
    await tester.pumpAndSettle();
    expect(find.text('点击登录'), findsOneWidget);
    for (final label in [
      '离线缓存',
      '历史记录',
      '我的收藏',
      '稍后再看',
      '我的订阅',
      '暂未开放',
      '设置'
    ]) {
      expect(find.text(label), findsOneWidget);
    }
    for (final label in ['游戏中心', '我的服务', '大会员中心', '联系客服', '发布']) {
      expect(find.text(label), findsNothing);
    }
    await tester.tap(find.text('离线缓存'));
    await tester.pumpAndSettle();
    expect(find.text('本地缓存测试页'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('账号资料和统计在窄屏大字体下无溢出', (tester) async {
    tester.view.physicalSize = const Size(320, 760);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    account.userLogin.value = true;
    account.userInfo.value =
        UserInfoData(mid: 1, uname: '一个很长很长的用户昵称', money: 42);
    account.userStat.value =
        UserStat(dynamicCount: 12, following: 34, follower: 56);
    media.userLogin.value = true;
    media.favFolderData.value = FavFolderData(count: 0, list: []);
    await tester.pumpWidget(GetMaterialApp(
        home: MediaQuery(
            data: const MediaQueryData(textScaler: TextScaler.linear(1.6)),
            child: const MediaPage())));
    await tester.pumpAndSettle();
    expect(find.text('12'), findsOneWidget);
    expect(find.text('34'), findsOneWidget);
    expect(find.text('56'), findsOneWidget);
    await tester.ensureVisible(find.text('设置'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });
}
