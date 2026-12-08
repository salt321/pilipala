import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:pilipala/models/pilist.dart';
import 'package:pilipala/models/offline_playlist.dart';
import 'package:pilipala/models/offline_media.dart';
import 'package:pilipala/services/offline_playlist_service.dart';

void main() {
  Pilist fixture() => Pilist.fromPlaylist(
          OfflinePlaylist.fromJson({
            'id': 'private-id',
            'name': '测试列表',
            'playMode': 'shuffle',
            'cacheKeys': ['key'],
          }),
          [
            OfflineMediaItem.fromJson({
              'cacheKey': 'key',
              'bvid': 'BV1xx411c7mD',
              'cid': 42,
              'title': '视频',
              'videoPath': '/private/file',
              'audioOnly': true,
            })
          ]);
  test('离线转在线仅导出允许字段，并保留模式与顺序', () {
    final document = fixture();
    final text = utf8.decode(document.encode());
    expect(text, isNot(contains('/private')));
    expect(text, isNot(contains('private-id')));
    expect(text, isNot(contains('audioOnly')));
    expect(document.mode, OfflinePlayMode.shuffle);
    expect(document.videos.single.toMedia().videoPath, isEmpty);
  });
  test('格式、大小、标识校验以及按首次出现去重', () {
    final data = jsonDecode(utf8.decode(fixture().encode())) as Map;
    data['videos'].add(Map.from(data['videos'].first));
    expect(Pilist.decode(utf8.encode(jsonEncode(data))).videos.length, 1);
    data['version'] = 2;
    expect(() => Pilist.decode(utf8.encode(jsonEncode(data))),
        throwsFormatException);
    expect(() => Pilist.decode(List.filled(Pilist.maxBytes + 1, 0)),
        throwsFormatException);
    data['version'] = 1;
    data['videos'][0]['bvid'] = '../bad';
    expect(() => Pilist.decode(utf8.encode(jsonEncode(data))),
        throwsFormatException);
  });
  test('重复导入创建独立新列表，失败不留下半个列表', () async {
    final dir = await Directory.systemTemp.createTemp('pilist-');
    addTearDown(() => dir.delete(recursive: true));
    var fail = false;
    final service = OfflinePlaylistService.forTesting(
        File('${dir.path}/lists.json'), replaceFile: (temporary, target) async {
      if (fail) throw const FileSystemException('test');
      await temporary.rename(target);
    });
    final first = await service.importPilist(fixture());
    final second = await service.importPilist(fixture());
    expect(first.id, isNot(second.id));
    fail = true;
    await expectLater(
        service.importPilist(fixture()), throwsA(isA<FileSystemException>()));
    expect((await service.listPlaylists()).length, 2);
  });
}
