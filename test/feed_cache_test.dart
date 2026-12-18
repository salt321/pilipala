import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:pilipala/http/black.dart';
import 'package:pilipala/models/home/rcmd/result.dart';
import 'package:pilipala/models/model_rec_video_item.dart';
import 'package:pilipala/models/user/info.dart';
import 'package:pilipala/pages/rcmd/feed_cache.dart';
import 'package:pilipala/utils/storage.dart';

void main() {
  late Directory directory;
  final video = RecVideoItemModel.fromJson({
    'goto': 'av',
    'id': 1,
    'cid': 2,
    'bvid': 'BV1',
    'title': 'test',
    'pic': 'cover',
    'pubdate': 1,
    'duration': 60,
    'owner': {'mid': 42, 'name': 'owner'},
    'stat': {'view': 11, 'like': 2, 'danmaku': 3},
  });
  setUpAll(() async {
    directory = await Directory.systemTemp.createTemp('feed-cache-');
    Hive.init(directory.path);
    GStrorage.regAdapter();
    GStrorage.setting = await Hive.openBox('settings');
    GStrorage.userInfo = await Hive.openBox('user');
    GStrorage.localCache = await Hive.openBox('local');
  });
  setUp(() async {
    await GStrorage.localCache.clear();
    await GStrorage.setting.clear();
    await GStrorage.userInfo.put('userInfoCache', UserInfoData(mid: 100));
    await GStrorage.setting.put('blacklist.v2.100', []);
  });
  tearDownAll(() async {
    await Hive.close();
    await directory.delete(recursive: true);
  });
  test('缓存限制数量，空结果不覆盖，模式和账号隔离', () async {
    await FeedCache.save('web', 100, List.filled(25, video));
    await FeedCache.save('web', 100, []);
    expect(FeedCache.read('web'), hasLength(20));
    expect(FeedCache.read('web').first.stat.danmu, 3);
    expect(FeedCache.read('app'), isEmpty);
    await GStrorage.userInfo.clear();
    expect(FeedCache.read('web'), isEmpty);
    await FeedCache.save('web', 100, [video]);
    expect(FeedCache.read('web'), isEmpty);
  });
  test('磁盘重读后嵌套作者和统计字段仍可解码', () async {
    await FeedCache.save('web', 100, [video]);
    final path = GStrorage.localCache.path!;
    final copy = File(path).parent.uri.resolve('reopened.hive');
    await GStrorage.localCache.flush();
    await File(path).copy(copy.toFilePath());
    final reopened = await Hive.openBox('reopened');
    final snapshot = reopened.get('home.feed.v1');
    await reopened.close();
    await GStrorage.localCache.put('home.feed.v1', snapshot);
    final item = FeedCache.read('web').single;
    expect(item.owner.mid, 42);
    expect(item.stat.view, 11);
  });
  test('重新检查过滤设置和黑名单基线', () async {
    await FeedCache.save('web', 100, [video]);
    await GStrorage.setting.put(SettingBoxKey.minDurationForRcmd, 61);
    expect(FeedCache.read('web'), isEmpty);
    await GStrorage.setting.delete(SettingBoxKey.minDurationForRcmd);
    await BlackHttp.setLocal(42, true);
    expect(FeedCache.read('web'), isEmpty);
    await BlackHttp.setLocal(42, false);
    expect(FeedCache.read('web'), hasLength(1));
    await GStrorage.setting.delete('blacklist.v2.100');
    expect(FeedCache.read('web'), isEmpty);
  });
  test('损坏或过期的快照不展示', () async {
    await FeedCache.save('web', 100, [video]);
    final box = GStrorage.localCache;
    final key = box.keys.single;
    final snapshot = box.get(key) as Map;
    await box.put(key, {...snapshot, 'time': 0});
    expect(FeedCache.read('web'), isEmpty);
    await box.put(key, {
      ...snapshot,
      'items': [null]
    });
    expect(FeedCache.read('web'), isEmpty);
  });
  test('App 推荐保留作者和关注状态', () async {
    final app = RecVideoItemAppModel.fromJson({
      'goto': 'av',
      'title': 'app',
      'cover': 'cover',
      'player_args': {'aid': 12345, 'cid': 2, 'duration': 30},
      'args': {'up_mid': 52, 'up_name': 'owner'},
      'top_rcmd_reason': '已关注',
    });
    await FeedCache.save('app', 100, [app]);
    final restored = FeedCache.read('app').single;
    expect(restored.owner.mid, 52);
    expect(restored.isFollowed, 1);
    expect(restored.bvid, app.bvid);
    expect(FeedCache.read('notLogin'), isEmpty);
  });
}
