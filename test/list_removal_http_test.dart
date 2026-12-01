import 'dart:io';
import 'package:cookie_jar/cookie_jar.dart';
import 'package:dio/dio.dart';
import 'package:dio_cookie_manager/dio_cookie_manager.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:pilipala/http/index.dart';
import 'package:pilipala/http/user.dart';
import 'package:pilipala/models/user/info.dart';
import 'package:pilipala/utils/list_removal.dart';
import 'package:pilipala/utils/storage.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory directory;
  setUpAll(() async {
    directory = await Directory.systemTemp.createTemp('removal-http-');
    Hive.init(directory.path);
    Hive.registerAdapter(UserInfoDataAdapter());
    GStrorage.setting = await Hive.openBox('settings');
    GStrorage.userInfo = await Hive.openBox('user');
    GStrorage.localCache = await Hive.openBox('cache');
    Request();
    Request.cookieManager = CookieManager(CookieJar());
    Request.dio.interceptors.clear();
  });
  tearDownAll(() async {
    await Hive.close();
    await directory.delete(recursive: true);
  });

  test('删除失败不广播，成功广播准确目标，账号切换丢弃通知', () async {
    await GStrorage.userInfo.put('userInfoCache', UserInfoData(mid: 1));
    final events = <ListRemoval>[];
    final subscription = ListRemovalBus.events.listen(events.add);
    addTearDown(subscription.cancel);
    var code = -1;
    var switchAccount = false;
    Request.dio.interceptors.add(InterceptorsWrapper(onRequest: (o, h) async {
      if (switchAccount) {
        await GStrorage.userInfo.put('userInfoCache', UserInfoData(mid: 2));
      }
      h.resolve(
          Response(requestOptions: o, data: {'code': code, 'message': 'test'}));
    }));
    final operations = <Future Function()>[
      () => UserHttp.delHistory('live_7'),
      () => UserHttp.clearHistory(),
      () => UserHttp.toViewDel(aid: 9),
      () => UserHttp.toViewClear(),
      () => UserHttp.toViewDel(),
    ];
    for (final operation in operations) {
      await operation();
    }
    expect(events, isEmpty);
    code = 0;
    for (final operation in operations) {
      await operation();
    }
    expect(events.length, 5);
    expect(events[0].key, 'live_7');
    expect(events[0].target, RemovalTarget.history);
    expect(events[1].clear, true);
    expect(events[2].key, '9');
    expect(events[2].target, RemovalTarget.watchLater);
    expect(events[3].clear, true);
    expect(events[4].key, isNull);
    expect(events[4].clear, false);
    switchAccount = true;
    await UserHttp.delHistory('archive_10');
    expect(events.length, 5);
  });
}
