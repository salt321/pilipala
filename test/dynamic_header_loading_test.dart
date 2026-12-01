import 'dart:async';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:pilipala/models/dynamics/up.dart';
import 'package:pilipala/models/dynamics/result.dart';
import 'package:pilipala/models/follow/result.dart';
import 'package:pilipala/models/live/follow.dart';
import 'package:pilipala/models/user/info.dart';
import 'package:pilipala/pages/dynamics/controller.dart';
import 'package:pilipala/utils/storage.dart';

void main() {
  late Directory directory;
  late DynamicsController controller;
  setUpAll(() async {
    directory = await Directory.systemTemp.createTemp('dynamic-header-');
    Hive.init(directory.path);
    GStrorage.regAdapter();
    GStrorage.setting = await Hive.openBox('settings');
    GStrorage.userInfo = await Hive.openBox('user');
  });
  setUp(() async {
    await GStrorage.userInfo.put('userInfoCache', UserInfoData(mid: 1));
    controller = DynamicsController();
    controller.userLogin.value = true;
  });
  tearDown(() => controller.scrollController.dispose());
  tearDownAll(() async {
    await Hive.close();
    await directory.delete(recursive: true);
  });

  test('已有动态仅同账号可复用，检查不重置筛选及内容', () async {
    controller.userInfo = GStrorage.userInfo.get('userInfoCache');
    controller.initialValue.value = 1;
    controller.dynamicsList.add(DynamicItemModel(idStr: 'cached'));
    expect(controller.hasReusableFeed, true);
    expect(controller.initialValue.value, 1);
    expect(controller.dynamicsList.single.idStr, 'cached');
    await GStrorage.userInfo.put('userInfoCache', UserInfoData(mid: 2));
    expect(controller.hasReusableFeed, false);
    controller.userLogin.value = false;
    expect(controller.hasReusableFeed, false);
  });

  test('portal失败不能阻止最常访问与直播加载', () async {
    await controller.queryFollowUp(
      portalLoader: () async => throw StateError('portal failed'),
      frequentLoader: () async => {
        'status': true,
        'data': FollowDataModel(list: [FollowItemModel(mid: 12)])
      },
      liveLoader: () async => {
        'status': true,
        'data': LiveFollowingModel(list: [
          LiveFollowingItemModel(uid: 13, roomId: 100, liveStatus: 1),
          LiveFollowingItemModel(uid: 14, roomId: 101, liveStatus: 0),
        ])
      },
    );
    expect(controller.upData.value.frequentLoaded, true);
    expect(controller.upData.value.upList!.single.mid, 12);
    expect(controller.upData.value.liveList!.single.mid, 13);
    expect(controller.headerError.value, isEmpty);
  });

  test('部分失败显示错误，重试成功清除错误并发布新数据', () async {
    await controller.queryFollowUp(
      portalLoader: () async => {
        'status': true,
        'data': FollowUpModel(upList: [UpItem(mid: 15)])
      },
      frequentLoader: () async => {'status': false},
      liveLoader: () async => {'status': false},
    );
    expect(controller.upData.value.upList!.single.mid, 15);
    expect(controller.headerError.value, contains('关注直播加载失败'));
    await controller.queryFollowUp(
      portalLoader: () async => {'status': false},
      frequentLoader: () async =>
          {'status': true, 'data': FollowDataModel(list: [])},
      liveLoader: () async =>
          {'status': true, 'data': LiveFollowingModel(list: [])},
    );
    expect(controller.headerError.value, isEmpty);
    expect(controller.upData.value.frequentLoaded, true);
    expect(controller.upData.value.upList, isEmpty);
  });

  test('账号切换后旧请求结果不发布', () async {
    final pending = Completer<dynamic>();
    final task = controller.queryFollowUp(
      portalLoader: () => pending.future,
      frequentLoader: () async => {
        'status': true,
        'data': FollowDataModel(list: [FollowItemModel(mid: 16)])
      },
      liveLoader: () async =>
          {'status': true, 'data': LiveFollowingModel(list: [])},
    );
    await GStrorage.userInfo.put('userInfoCache', UserInfoData(mid: 2));
    pending.complete({'status': false});
    final result = await task;
    expect(result['status'], false);
    expect(controller.upData.value.upList, isNull);
  });
}
