import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:pilipala/models/offline_playlist.dart';
import 'package:pilipala/models/playlist_video.dart';
import 'package:pilipala/services/offline_playlist_service.dart';

void main() {
  test('共享缓存提示列出引用，移除后保留在线项目而删除纯缓存引用', () async {
    final dir = await Directory.systemTemp.createTemp('shared-cache-');
    addTearDown(() => dir.delete(recursive: true));
    final service =
        OfflinePlaylistService.forTesting(File('${dir.path}/lists.json'));
    const video = PlaylistVideo(bvid: 'BV1xx411c7mD', cid: 42, title: '视频');
    await service.create(name: '缓存列表', cacheKeys: [video.key]);
    final online = await service.create(name: '在线列表', cacheKeys: []);
    await service.addVideo(online.id, video);
    final impact = await service.cacheRemovalImpact([video.key]);
    expect(impact, contains('影响 2 个播放列表'));
    expect(impact, contains('缓存列表'));
    expect(impact, contains('在线列表'));
    await service.removeCacheKey(video.key);
    final lists = await service.listPlaylists();
    expect(lists.singleWhere((e) => e.name == '缓存列表').cacheKeys, isEmpty);
    expect(lists.singleWhere((e) => e.name == '在线列表').cacheKeys, [video.key]);
  });
  test('旧列表仍按原键和模式读取', () {
    final old = OfflinePlaylist.fromJson({
      'id': 'old',
      'name': 'old',
      'cacheKeys': ['legacy'],
      'playMode': 'shuffle'
    });
    expect(old.cacheKeys, ['legacy']);
    expect(old.playMode, OfflinePlayMode.shuffle);
    expect(old.videos, isEmpty);
  });
  test('在线视频持久化、去重、缓存优先和删除缓存后保留引用', () async {
    final dir = await Directory.systemTemp.createTemp('online-playlist-');
    addTearDown(() => dir.delete(recursive: true));
    final file = File('${dir.path}/playlists.json');
    final service = OfflinePlaylistService.forTesting(file);
    final list = await service.create(name: 'mixed', cacheKeys: ['legacy']);
    const video = PlaylistVideo(
        bvid: 'BV1xx411c7mD', cid: 42, title: '分P标题', durationSeconds: 60);
    await service.addVideo(list.id, video);
    await service.addVideo(list.id, video);
    await service.update(id: list.id, playMode: OfflinePlayMode.listRepeat);
    final loaded =
        (await OfflinePlaylistService.forTesting(file).listPlaylists()).single;
    expect(loaded.cacheKeys, ['legacy', video.key]);
    expect(loaded.playMode, OfflinePlayMode.listRepeat);
    final online = service.resolveItems(loaded, []).single;
    expect(online.cid, 42);
    expect(online.videoPath, isEmpty);
    expect(online.title, '分P标题');
    final cached = video.toMedia().copyWith(title: 'cached');
    expect(service.resolveItems(loaded, [cached]).single, same(cached));
    await service.removeCacheKey(video.key);
    expect(
        (await service.listPlaylists()).single.cacheKeys, contains(video.key));
    await service.update(id: list.id, cacheKeys: ['legacy']);
    expect(service.resolveItems((await service.listPlaylists()).single, []),
        isEmpty);
  });
  test('非法视频标识不能写入列表', () async {
    expect(() => PlaylistVideo.fromJson({'bvid': '../invalid', 'cid': 1}),
        throwsFormatException);
    expect(() => PlaylistVideo.fromJson({'bvid': 'BV1xx411c7mD', 'cid': 0}),
        throwsFormatException);
  });
}
