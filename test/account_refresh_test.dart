import 'dart:async';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:pilipala/models/user/info.dart';
import 'package:pilipala/models/user/stat.dart';
import 'package:pilipala/pages/mine/controller.dart';
import 'package:pilipala/utils/storage.dart';

void main() {
  late Directory directory;
  final controllers = <MineController>[];
  setUpAll(() async {
    directory = await Directory.systemTemp.createTemp('account-refresh-');
    Hive.init(directory.path);
    Hive.registerAdapter(UserInfoDataAdapter());
    GStrorage.setting = await Hive.openBox('settings');
    GStrorage.userInfo = await Hive.openBox('user');
  });
  setUp(() async {
    await GStrorage.userInfo
        .put('userInfoCache', UserInfoData(mid: 1, uname: 'A', isLogin: true));
  });
  tearDown(() {
    for (final controller in controllers) {
      controller.onClose();
    }
    controllers.clear();
  });
  tearDownAll(() async {
    await Hive.close();
    await directory.delete(recursive: true);
  });
  MineController create(
      Future<dynamic> Function() info, Future<dynamic> Function() stat) {
    final controller = MineController(infoLoader: info, statLoader: stat);
    controllers.add(controller);
    controller.onInit();
    return controller;
  }

  test('切换账号后旧资料不得覆盖缓存或界面', () async {
    final old = Completer<dynamic>();
    final controller = create(() async {
      final user = GStrorage.userInfo.get('userInfoCache') as UserInfoData;
      return user.mid == 1 ? old.future : {'status': true, 'data': user};
    }, () async => {'status': true, 'data': UserStat(follower: 22)});
    final pending = controller.queryUserInfo();
    await GStrorage.userInfo
        .put('userInfoCache', UserInfoData(mid: 2, uname: 'B', isLogin: true));
    controller.syncStoredAccount();
    await controller.queryUserInfo();
    old.complete({
      'status': true,
      'data': UserInfoData(mid: 1, uname: '旧响应', isLogin: true)
    });
    expect((await pending)['stale'], true);
    expect(controller.userInfo.value.mid, 2);
    expect((GStrorage.userInfo.get('userInfoCache') as UserInfoData).mid, 2);
    expect(controller.userStat.value.follower, 22);
  });
  test('退出后旧统计不得恢复，重新登录同账号也不能接受旧响应', () async {
    final old = Completer<dynamic>();
    var calls = 0;
    final controller = create(
        () async => {
              'status': true,
              'data': GStrorage.userInfo.get('userInfoCache')
            }, () {
      calls++;
      return calls == 1
          ? old.future
          : Future.value({'status': true, 'data': UserStat(follower: 2)});
    });
    final pending = controller.queryUserStatOwner();
    await controller.resetUserInfo();
    expect(controller.userLogin.value, false);
    expect(controller.userStat.value.follower, isNull);
    await GStrorage.userInfo
        .put('userInfoCache', UserInfoData(mid: 1, isLogin: true));
    controller.syncStoredAccount();
    await controller.queryUserInfo();
    old.complete({'status': true, 'data': UserStat(follower: 999)});
    expect((await pending)['stale'], true);
    expect(controller.userStat.value.follower, 2);
  });
  test('同账号后发刷新优先，失败保留资料且不泄露原始错误', () async {
    final old = Completer<dynamic>();
    var calls = 0;
    var fail = false;
    final controller = create(() {
      if (fail) throw StateError('SECRET');
      calls++;
      return calls == 1
          ? old.future
          : Future.value({
              'status': true,
              'data': UserInfoData(mid: 1, uname: '最新', isLogin: true)
            });
    }, () async => {'status': true, 'data': UserStat(following: 3)});
    final pending = controller.queryUserInfo();
    await controller.queryUserInfo();
    old.complete({
      'status': true,
      'data': UserInfoData(mid: 1, uname: '过时', isLogin: true)
    });
    await pending;
    expect(controller.userInfo.value.uname, '最新');
    fail = true;
    await controller.queryUserInfo();
    expect(controller.userInfo.value.uname, '最新');
    expect(controller.refreshError.value, contains('刷新失败'));
    expect(controller.refreshError.value, isNot(contains('SECRET')));
  });
}
