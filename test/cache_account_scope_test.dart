import 'dart:async';
import 'dart:io';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:pilipala/models/user/info.dart';
import 'package:pilipala/services/offline_cache_service.dart';
import 'package:pilipala/services/offline_playlist_service.dart';
import 'package:pilipala/utils/storage.dart';

class _LocalHttpBinding extends AutomatedTestWidgetsFlutterBinding {
  @override
  bool get overrideHttpClient => false;
}

void main() {
  _LocalHttpBinding();
  late Directory directory;
  late HttpServer server;
  final requested = Completer<void>();
  final release = Completer<void>();
  const channel = MethodChannel('plugins.flutter.io/path_provider');
  setUpAll(() async {
    directory = await Directory.systemTemp.createTemp('cache-account-');
    Hive.init(directory.path);
    Hive.registerAdapter(UserInfoDataAdapter());
    GStrorage.userInfo = await Hive.openBox('user');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (_) async => directory.path);
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((request) async {
      try {
        if (request.uri.path == '/slow') {
          request.response.contentLength = 4096;
          request.response.add(List.filled(32, 1));
          await request.response.flush();
          requested.complete();
          await release.future;
          request.response.add(List.filled(4064, 1));
        } else {
          request.response.add(List.filled(64, 1));
        }
        await request.response.close();
      } on SocketException {
        // The slow request is deliberately disconnected by account cancellation.
      } on HttpException {
        // The response can be closed before this fixture releases its body.
      }
    });
  });
  tearDownAll(() async {
    if (!release.isCompleted) release.complete();
    await server.close(force: true);
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
    await Hive.close();
    await directory.delete(recursive: true);
  });
  test('账号切换取消在途下载，已完成缓存及列表对访客与新账号仍可用', () async {
    final cache = OfflineCacheService.instance;
    Future<bool> download(int cid, String path) => cache.download(
          bvid: 'BV1xx411c7mD',
          cid: cid,
          title: '视频',
          ownerName: '',
          coverUrl: '',
          videoUrl: 'http://127.0.0.1:${server.port}/$path',
          audioUrl: '',
          qualityLabel: '测试',
          durationSeconds: 1,
        );
    await GStrorage.userInfo.put('userInfoCache', UserInfoData(mid: 1));
    expect(await download(1, 'done'), true);
    final list = await OfflinePlaylistService.instance
        .create(name: '本机共享', cacheKeys: ['BV1xx411c7mD_1']);
    final pending = download(2, 'slow');
    await requested.future.timeout(const Duration(seconds: 10));
    await GStrorage.userInfo.put('userInfoCache', UserInfoData(mid: 2));
    expect(await pending.timeout(const Duration(seconds: 10)), false);
    release.complete();
    expect(cache.isDownloaded('BV1xx411c7mD_2'), false);
    expect(cache.isDownloading('BV1xx411c7mD_2'), false);
    expect((await cache.listMedia()).single.cid, 1);
    expect((await OfflinePlaylistService.instance.listPlaylists()).single.id,
        list.id);
    await GStrorage.userInfo.delete('userInfoCache');
    expect((await cache.listMedia()).single.cid, 1);
    expect((await OfflinePlaylistService.instance.listPlaylists()).single.id,
        list.id);
    expect(await download(3, 'done'), true);
    expect((await cache.listMedia()).length, 2);
  });
}
