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
  test('缓存命中不等待联网，并发请求共用同步，完成后更新过滤', () async {
    await GStrorage.setting.put('blacklist.v2.$account', [8]);
    await BlackHttp.setLocal(9, true);
    final pending = Completer<Map<String, dynamic>>();
    var calls = 0;
    final revision = BlackHttp.revision.value;
    for (var i = 0; i < 3; i++) {
      expect(
          await BlackHttp.prepareContentFilter(pageLoader: (_) {
            calls++;
            return pending.future;
          }).timeout(const Duration(seconds: 1)),
          true);
    }
    expect(calls, 1);
    expect(BlackHttp.blockedIds, {8, 9});
    final sync = BlackHttp.ensureSynced();
    pending.complete(page([10], 1));
    expect(await sync, true);
    expect(BlackHttp.blockedIds, {9, 10});
    expect(BlackHttp.revision.value, greaterThan(revision));
    await BlackHttp.prepareContentFilter(pageLoader: (_) async {
      calls++;
      return page([], 0);
    });
    expect(calls, 1);
  });

  test('空缓存可直接使用，失败后限频，手动刷新不受限', () async {
    await GStrorage.setting.put('blacklist.v2.$account', <int>[]);
    final pending = Completer<Map<String, dynamic>>();
    expect(
        await BlackHttp.prepareContentFilter(pageLoader: (_) => pending.future)
            .timeout(const Duration(seconds: 1)),
        true);
    final sync = BlackHttp.ensureSynced();
    pending.complete({'status': false});
    expect(await sync, false);
    var calls = 0;
    await BlackHttp.prepareContentFilter(pageLoader: (_) async {
      calls++;
      return page([], 0);
    });
    expect(calls, 0);
    expect(
        await BlackHttp.ensureSynced(
            force: true, pageLoader: (_) async => page([7], 1)),
        true);
    expect(BlackHttp.blockedIds, {7});
  });

  test('未缓存账号不沿用旧账号名单，首次同步失败不放行', () async {
    await GStrorage.setting.put('blacklist.v2.$account', [8]);
    final pending = Completer<Map<String, dynamic>>();
    await BlackHttp.prepareContentFilter(pageLoader: (_) => pending.future);
    final sync = BlackHttp.ensureSynced();
    await GStrorage.userInfo.put('userInfoCache', UserInfoData(mid: ++account));
    pending.complete(page([10], 1));
    expect(await sync, false);
    expect(BlackHttp.blockedIds, isEmpty);
    expect(
        await BlackHttp.prepareContentFilter(
            pageLoader: (_) async => {'status': false}),
        false);
    expect(
        await BlackHttp.prepareContentFilter(
            pageLoader: (_) async => page([11], 1)),
        true);
    expect(BlackHttp.blockedIds, {11});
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
