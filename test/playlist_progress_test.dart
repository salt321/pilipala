import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:pilipala/models/user/info.dart';
import 'package:pilipala/models/offline_playlist.dart';
import 'package:pilipala/pages/offline_media/playlist_editor.dart';
import 'package:pilipala/services/playlist_progress.dart';
import 'package:pilipala/utils/storage.dart';

void main() {
  late Directory directory;
  setUpAll(() async {
    directory = await Directory.systemTemp.createTemp('playlist-progress-');
    Hive.init(directory.path);
    Hive.registerAdapter(UserInfoDataAdapter());
    GStrorage.setting = await Hive.openBox('settings');
    GStrorage.localCache = await Hive.openBox('cache');
    GStrorage.userInfo = await Hive.openBox('user');
  });
  setUp(() async {
    await GStrorage.localCache.clear();
    await GStrorage.setting.clear();
    await GStrorage.userInfo.clear();
    PlaylistProgress.initialize();
  });
  tearDownAll(() async {
    await Hive.close();
    await directory.delete(recursive: true);
  });
  test('在线和缓存同BV/CID共用，关闭从头但继续记录，开关持久化', () async {
    expect(PlaylistProgress.enabled.value, true);
    await PlaylistProgress.save(
        bvid: 'BV1', cid: 1, positionMs: 30000, durationMs: 90000);
    expect(
        PlaylistProgress.resolve(
            bvid: 'BV1', cid: 1, durationMs: 90000, serverMs: 1000),
        30000);
    expect(
        PlaylistProgress.resolve(
            bvid: 'BV1', cid: 2, durationMs: 90000, serverMs: 1000),
        1000);
    await PlaylistProgress.setEnabled(false);
    await PlaylistProgress.save(
        bvid: 'BV1', cid: 1, positionMs: 40000, durationMs: 90000);
    expect(PlaylistProgress.resolve(bvid: 'BV1', cid: 1, durationMs: 90000), 0);
    PlaylistProgress.enabled.value = true;
    PlaylistProgress.initialize();
    expect(PlaylistProgress.enabled.value, false);
    await PlaylistProgress.setEnabled(true);
    expect(PlaylistProgress.resolve(bvid: 'BV1', cid: 1, durationMs: 90000),
        40000);
  });
  test('完播、越界、强制从头及账号隔离', () async {
    await PlaylistProgress.save(
        bvid: 'BV1', cid: 1, positionMs: 30000, durationMs: 90000);
    expect(
        PlaylistProgress.resolve(
            bvid: 'BV1', cid: 1, durationMs: 90000, inherit: false),
        0);
    expect(PlaylistProgress.resolve(bvid: 'BV1', cid: 1, durationMs: 20000), 0);
    await GStrorage.userInfo.put('userInfoCache', UserInfoData(mid: 2));
    expect(PlaylistProgress.resolve(bvid: 'BV1', cid: 1, durationMs: 90000), 0);
    await GStrorage.userInfo.clear();
    await PlaylistProgress.save(
        bvid: 'BV1',
        cid: 1,
        positionMs: 90000,
        durationMs: 90000,
        completed: true);
    expect(
        PlaylistProgress.resolve(
            bvid: 'BV1', cid: 1, durationMs: 90000, serverMs: 30000),
        0);
  });
  test('最多保留300项，访问新进度淘汰旧项', () async {
    for (var cid = 1; cid <= 301; cid++) {
      await PlaylistProgress.save(
          bvid: 'BV1', cid: cid, positionMs: 10000, durationMs: 90000);
    }
    expect((GStrorage.localCache.get('playlist.progress.v1.0') as Map).length,
        300);
    expect(PlaylistProgress.resolve(bvid: 'BV1', cid: 1, durationMs: 90000), 0);
    expect(PlaylistProgress.resolve(bvid: 'BV1', cid: 301, durationMs: 90000),
        10000);
  });
  testWidgets('桌面列表编辑器显示统一开关并回调', (tester) async {
    bool? changed;
    await tester.pumpWidget(MaterialApp(
        theme: ThemeData(platform: TargetPlatform.macOS),
        home: Scaffold(
            body: OfflinePlaylistEditorSheet(
      playlist: OfflinePlaylist.fromJson({'id': 'test', 'name': '列表'}),
      items: const [],
      onSave: (_) async {},
      onPlay: (_, __, ___) {},
      onModeChanged: (_) async {},
      resumeProgress: PlaylistProgress.enabled,
      onResumeProgressChanged: (value) async {
        changed = value;
        PlaylistProgress.enabled.value = value;
      },
    ))));
    await tester.tap(find.byType(SwitchListTile));
    await tester.pumpAndSettle();
    expect(changed, false);
    expect(tester.widget<SwitchListTile>(find.byType(SwitchListTile)).value,
        false);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });
}
