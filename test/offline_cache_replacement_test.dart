import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:pilipala/models/offline_media.dart';
import 'package:pilipala/services/offline_cache_service.dart';
import 'package:pilipala/utils/storage.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory root;
  late HttpServer server;
  late OfflineCacheService cache;
  late Directory storage;
  final previousOverrides = HttpOverrides.current;
  setUpAll(() async {
    HttpOverrides.global = null;
    storage = await Directory.systemTemp.createTemp('cache-test-hive-');
    Hive.init(storage.path);
    GStrorage.userInfo = await Hive.openBox('user');
  });
  tearDownAll(() async {
    await Hive.close();
    await storage.delete(recursive: true);
    HttpOverrides.global = previousOverrides;
  });
  setUp(() async {
    root = await Directory.systemTemp.createTemp('cache-replace-');
    cache = OfflineCacheService.forTesting(root);
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((request) async {
      if (request.uri.path != '/empty') {
        request.response
            .write(request.uri.path == '/audio' ? 'audio' : 'video');
      }
      await request.response.close();
    });
  });
  tearDown(() async {
    await server.close(force: true);
    await root.delete(recursive: true);
  });
  Future<bool> download(
      {bool audio = false, bool cancel = false, bool empty = false}) {
    final base = 'http://127.0.0.1:${server.port}';
    return cache.download(
      bvid: 'BV1xx411c7mD',
      cid: 42,
      title: '视频',
      ownerName: '',
      coverUrl: '',
      videoUrl: empty ? '$base/empty' : '$base/video',
      audioUrl: '$base/audio',
      qualityLabel: audio ? '仅音频' : '1080P',
      durationSeconds: 60,
      audioOnly: audio,
      replaceExisting: true,
      onStarted: cancel ? () => cache.cancel('BV1xx411c7mD_42') : null,
    );
  }

  test('取消替换保留旧文件，成功音频替换只保留一个版本', () async {
    expect(await download(), true);
    final old = (await cache.listMedia()).single;
    expect(await File(old.videoPath).readAsString(), 'video');
    expect(await download(audio: true, cancel: true), false);
    expect(await File(old.videoPath).readAsString(), 'video');
    expect((await cache.listMedia()).single.audioOnly, false);
    expect(await download(audio: true), true);
    final updated = (await cache.listMedia()).single;
    expect((await cache.findCachedMedia(updated.cacheKey))!.audioOnly, true);
    expect(updated.audioOnly, true);
    expect(updated.audioPath, isEmpty);
    expect(await File(updated.videoPath).readAsString(), 'audio');
    expect(await Directory('${root.path}/BV1xx411c7mD_42.previous').exists(),
        false);
  });
  test('启动恢复替换中断留下的旧版本', () async {
    await download();
    final directory = Directory('${root.path}/BV1xx411c7mD_42');
    await directory.rename('${directory.path}.previous');
    final recovered = OfflineCacheService.forTesting(root);
    final item = (await recovered.listMedia()).single;
    expect(await File(item.videoPath).readAsString(), 'video');
  });
  test('下载得到空文件时保留旧缓存且不提交新清单', () async {
    await download();
    final before = (await cache.listMedia()).single;
    await expectLater(download(empty: true), throwsStateError);
    final after = (await cache.listMedia()).single;
    expect(after.createdAt, before.createdAt);
    expect(await File(after.videoPath).readAsString(), 'video');
  });
  test('旧清单兼容视频类型，新类型可往返序列化', () {
    final old = OfflineMediaItem.fromJson({'cacheKey': 'old'});
    expect(old.audioOnly, false);
    final audio = OfflineMediaItem.fromJson({'audioOnly': true});
    expect(
        OfflineMediaItem.fromJson(audio.copyWith(title: '新标题').toJson())
            .audioOnly,
        true);
  });
}
