import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:hive/hive.dart';
import 'package:pilipala/pages/media/controller.dart';
import 'package:pilipala/pages/offline_media/playlist_editor.dart';
import 'package:pilipala/router/app_pages.dart';
import 'package:pilipala/services/offline_cache_service.dart';
import 'package:pilipala/services/offline_playlist_service.dart';
import 'package:pilipala/utils/storage.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory directory;
  const channel = MethodChannel('plugins.flutter.io/path_provider');
  setUpAll(() async {
    directory = await Directory.systemTemp.createTemp('playlist-entry-');
    Hive.init(directory.path);
    GStrorage.setting = await Hive.openBox('settings');
    GStrorage.userInfo = await Hive.openBox('user');
    GStrorage.localCache = await Hive.openBox('cache');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (_) async => directory.path);
    await OfflineCacheService.instance.ensureInitialized();
    await OfflinePlaylistService.instance
        .create(name: '原有列表', cacheKeys: ['BV1xx411c7mD_1', 'BV1xx411c7mD_2']);
  });
  tearDownAll(() async {
    Get.reset();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
    await Hive.close();
    await directory.delete(recursive: true);
  });

  testWidgets('我的入口打开原列表界面，缓存页不含列表标签，返回保留原列表', (tester) async {
    final media = MediaController();
    final entry = media.list.singleWhere((item) => item['title'] == '播放列表');
    await tester.pumpWidget(GetMaterialApp(
      home: Scaffold(
          body: TextButton(
              onPressed: () => entry['onTap'](), child: const Text('入口'))),
      getPages: Routes.getPages
          .where((page) =>
              page.name == '/playlists' || page.name == '/offlineMedia')
          .toList(),
    ));
    await tester.tap(find.text('入口'));
    await tester.pump();
    await tester
        .runAsync(() => OfflinePlaylistService.instance.listPlaylists());
    await tester.pumpAndSettle();
    expect(Get.currentRoute, '/playlists');
    expect(find.text('播放列表'), findsOneWidget);
    expect(find.text('原有列表'), findsOneWidget);
    // Legacy membership must not depend on cache scan completion or files.
    expect(find.text('2 个视频 · 缓存优先播放'), findsOneWidget);
    expect(find.byType(TabBar), findsNothing);
    await tester.tap(find.text('原有列表'));
    await tester.pumpAndSettle();
    expect(find.byType(OfflinePlaylistEditorSheet), findsOneWidget);
    Get.back();
    await tester.pumpAndSettle();
    Get.toNamed('/offlineMedia');
    await tester.pump();
    await tester.runAsync(() => OfflineCacheService.instance.listMedia());
    await tester.pumpAndSettle();
    expect(find.text('离线缓存'), findsOneWidget);
    expect(find.byTooltip('新建播放列表'), findsNothing);
    expect(find.byType(TabBar), findsNothing);
    Get.back();
    await tester.pumpAndSettle();
    expect(find.text('原有列表'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    media.scrollController.dispose();
  });
}
