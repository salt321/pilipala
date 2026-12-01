import 'dart:async';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:pilipala/http/black.dart';
import 'package:pilipala/models/user/black.dart';
import 'package:pilipala/models/user/info.dart';
import 'package:pilipala/utils/storage.dart';

Map<String, dynamic> page(List<int> ids, int total) => {
      'status': true,
      'data': BlackListDataModel(
          list: ids.map((id) => BlackListItem(mid: id)).toList(), total: total),
    };

void main() {
  late Directory directory;
  var account = 100;
  setUpAll(() async {
    directory = await Directory.systemTemp.createTemp('blacklist-test-');
    Hive.init(directory.path);
    GStrorage.regAdapter();
    GStrorage.setting = await Hive.openBox('settings');
    GStrorage.userInfo = await Hive.openBox('user');
  });
  setUp(() async {
    await GStrorage.userInfo.put('userInfoCache', UserInfoData(mid: ++account));
  });
  tearDownAll(() async {
    await Hive.close();
    await directory.delete(recursive: true);
  });
  test('完整分页合并，未拉到末页不发布', () async {
    expect(
        await BlackHttp.ensureSynced(
            force: true,
            pageLoader: (pn) async {
              if (pn == 1) return page([1, 2], 3);
              expect(BlackHttp.blockedIds, isEmpty);
              return page([3], 3);
            }),
        true);
    expect(BlackHttp.blockedIds, {1, 2, 3});
  });
  test('失败与重复页保留原缓存，成功空名单清理', () async {
    await BlackHttp.recordRelation(account, 9, true);
    expect(
        await BlackHttp.ensureSynced(
            force: true,
            pageLoader: (pn) async =>
                pn == 1 ? page([1], 2) : {'status': false}),
        false);
    expect(BlackHttp.blockedIds, {9});
    expect(
        await BlackHttp.ensureSynced(
            force: true, pageLoader: (_) async => page([1], 2)),
        false);
    expect(BlackHttp.blockedIds, {9});
    expect(
        await BlackHttp.ensureSynced(
            force: true, pageLoader: (_) async => page([], 0)),
        true);
    expect(BlackHttp.blockedIds, isEmpty);
  });
  test('账号切换丢弃旧请求，旧缓存不串号', () async {
    final pending = Completer<Map<String, dynamic>>();
    final work =
        BlackHttp.ensureSynced(force: true, pageLoader: (_) => pending.future);
    await GStrorage.userInfo.put('userInfoCache', UserInfoData(mid: ++account));
    pending.complete(page([7], 1));
    expect(await work, false);
    expect(BlackHttp.blockedIds, isEmpty);
  });
  test('同步期间关系修改不被旧分页覆盖', () async {
    final pending = Completer<Map<String, dynamic>>();
    final work =
        BlackHttp.ensureSynced(force: true, pageLoader: (_) => pending.future);
    await BlackHttp.recordRelation(account, 99, true);
    pending.complete(page([], 0));
    expect(await work, false);
    expect(BlackHttp.isBlocked('99'), true);
    await BlackHttp.recordRelation(account, 99, false);
    expect(BlackHttp.isBlocked(99), false);
  });
  test('切换账号再切回仍丢弃旧黑名单同步响应', () async {
    final original = account;
    await BlackHttp.recordRelation(original, 90, true);
    final pending = Completer<Map<String, dynamic>>();
    final work =
        BlackHttp.ensureSynced(force: true, pageLoader: (_) => pending.future);
    await GStrorage.userInfo
        .put('userInfoCache', UserInfoData(mid: original + 1000));
    await GStrorage.userInfo.put('userInfoCache', UserInfoData(mid: original));
    pending.complete(page([91], 1));
    expect(await work, false);
    expect(BlackHttp.serverIds, {90});
  });
}
