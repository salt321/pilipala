import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pilipala/common/widgets/add_to_playlist.dart';
import 'package:pilipala/models/playlist_video.dart';
import 'package:pilipala/services/offline_playlist_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory directory;
  const channel = MethodChannel('plugins.flutter.io/path_provider');
  const video = PlaylistVideo(bvid: 'BV1xx411c7mD', cid: 7, title: '当前分P');
  final service = OfflinePlaylistService.instance;
  setUpAll(() async {
    directory = await Directory.systemTemp.createTemp('add-playlist-');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (_) async => directory.path);
    final existing = await service.create(name: '已经加入', cacheKeys: []);
    await service.addVideo(existing.id, video);
    await service.create(name: '目标列表', cacheKeys: []);
  });
  tearDownAll(() async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
    await directory.delete(recursive: true);
  });
  testWidgets('加入面板显示视频、已加入状态，支持搜索与保存', (tester) async {
    Future<void>? operation;
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: Builder(
      builder: (context) => TextButton(
        onPressed: () {
          operation = addVideoToPlaylist(context, video);
        },
        child: const Text('打开'),
      ),
    ))));
    await tester.runAsync(() async {
      await tester.tap(find.text('打开'));
      await service.listPlaylists();
    });
    await tester.pumpAndSettle();
    expect(find.text('当前分P'), findsOneWidget);
    expect(find.text('已加入'), findsOneWidget);
    final tile = tester.widget<ListTile>(
        find.ancestor(of: find.text('已经加入'), matching: find.byType(ListTile)));
    expect(tile.enabled, false);
    await tester.enterText(find.byType(TextField), '目标');
    await tester.pumpAndSettle();
    expect(find.text('已经加入'), findsNothing);
    await tester.runAsync(() async {
      await tester.tap(find.text('目标列表'));
      await operation;
      final lists = await service.listPlaylists();
      expect(lists.singleWhere((e) => e.name == '目标列表').cacheKeys, [video.key]);
    });
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
