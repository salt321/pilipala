import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:pilipala/http/black.dart';
import 'package:pilipala/models/user/info.dart';
import 'package:pilipala/models/user/black.dart';
import 'package:pilipala/utils/storage.dart';

void main() {
  test('本地与服务器独立，过滤并集，账号隔离', () async {
    final dir = await Directory.systemTemp.createTemp('local-blacklist-');
    try {
      Hive.init(dir.path);
      GStrorage.regAdapter();
      GStrorage.setting = await Hive.openBox('settings');
      GStrorage.userInfo = await Hive.openBox('user');
      await BlackHttp.setLocal(14, true);
      expect(BlackHttp.localIds, {14});
      await GStrorage.userInfo.put('userInfoCache', UserInfoData(mid: 1));
      expect(BlackHttp.localIds, isEmpty);
      await BlackHttp.setLocal(12, true);
      await BlackHttp.recordRelation(1, 13, true);
      expect(BlackHttp.serverIds, {13});
      expect(BlackHttp.blockedIds, {12, 13});
      await BlackHttp.ensureSynced(
          force: true,
          pageLoader: (_) async =>
              {'status': true, 'data': BlackListDataModel(list: [], total: 0)});
      expect(BlackHttp.blockedIds, {12});
      await BlackHttp.recordRelation(1, 12, true);
      await BlackHttp.setLocal(12, false);
      expect(BlackHttp.isBlocked(12), true);
      await GStrorage.userInfo.put('userInfoCache', UserInfoData(mid: 2));
      expect(BlackHttp.blockedIds, isEmpty);
      await GStrorage.userInfo.delete('userInfoCache');
      expect(BlackHttp.localIds, {14});
      expect(BlackHttp.serverIds, isEmpty);
    } finally {
      await Hive.close();
      await dir.delete(recursive: true);
    }
  });
}
