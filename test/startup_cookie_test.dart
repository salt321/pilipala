import 'dart:async';
import 'dart:io';
import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:pilipala/http/init.dart';
import 'package:pilipala/models/user/info.dart';
import 'package:pilipala/utils/storage.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('local startup needs no network and stale warm-up skips activation',
      () async {
    final dir = await Directory.systemTemp.createTemp('session-start-');
    const channel = MethodChannel('plugins.flutter.io/path_provider');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (_) async => dir.path);
    addTearDown(() async {
      messenger.setMockMethodCallHandler(channel, null);
      await Hive.close();
      await dir.delete(recursive: true);
    });
    // Seed all five files via the old path before the real cold-start open.
    await Hive.initFlutter('${dir.path}/hive');
    for (final name in [
      'userInfo',
      'localCache',
      'setting',
      'historyWord',
      'video'
    ]) {
      final box = await Hive.openBox(name);
      await box.put('origin', name);
    }
    await Hive.close();
    await GStrorage.init();
    expect(GStrorage.userInfo.get('origin'), 'userInfo');
    expect(GStrorage.localCache.get('origin'), 'localCache');
    expect(GStrorage.setting.get('origin'), 'setting');
    expect(GStrorage.historyword.get('origin'), 'historyWord');
    expect(GStrorage.video.get('origin'), 'video');
    await GStrorage.userInfo.put('userInfoCache', UserInfoData(mid: 123456));
    Request();
    final started = Completer<void>();
    final release = Completer<void>();
    var calls = 0;
    Request.dio.interceptors.clear();
    Request.dio.interceptors
        .add(InterceptorsWrapper(onRequest: (options, handler) async {
      calls++;
      if (!started.isCompleted) started.complete();
      await release.future;
      handler.resolve(Response(requestOptions: options, data: ''));
    }));
    await Request.setCookie(warmUp: false).timeout(const Duration(seconds: 3));
    expect(calls, 0);
    expect(Request.dio.options.headers['x-bili-mid'], '123456');
    final warmUp = Request.warmUpSession();
    await started.future.timeout(const Duration(seconds: 3));
    await GStrorage.userInfo.delete('userInfoCache');
    release.complete();
    await warmUp;
    expect(calls, 1);
  });
}
