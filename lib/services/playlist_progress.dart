import 'package:get/get.dart';
import '../utils/storage.dart';

/// Shared resume policy for local queues, regardless of the media source.
class PlaylistProgress {
  static final enabled = true.obs;
  static const _settingKey = 'playlist.resume.v1';
  static int get account => GStrorage.userInfo.get('userInfoCache')?.mid ?? 0;
  static String get _progressKey => 'playlist.progress.v1.$account';

  static void initialize() {
    enabled.value =
        GStrorage.setting.get(_settingKey, defaultValue: true) == true;
  }

  static Future<void> setEnabled(bool value) async {
    await GStrorage.setting.put(_settingKey, value);
    enabled.value = value;
  }

  static int resolve(
      {required String bvid,
      required int cid,
      required int durationMs,
      int serverMs = 0,
      bool? inherit}) {
    if (!(inherit ?? enabled.value)) return 0;
    final raw = GStrorage.localCache.get(_progressKey);
    final saved = raw is Map ? raw['${bvid}_$cid'] : null;
    final position = saved is int ? saved : serverMs;
    if (position <= 0 || (durationMs > 0 && position >= durationMs - 1000)) {
      return 0;
    }
    return position;
  }

  static Future<void> save(
      {required String bvid,
      required int cid,
      required int positionMs,
      required int durationMs,
      bool completed = false}) async {
    if (bvid.isEmpty || cid <= 0 || (!completed && positionMs <= 0)) return;
    final storageKey = _progressKey;
    final raw = GStrorage.localCache.get(storageKey);
    final entries = <String, int>{
      if (raw is Map)
        for (final entry in raw.entries)
          if (entry.key is String && entry.value is int)
            entry.key as String: entry.value as int,
    };
    final key = '${bvid}_$cid';
    entries.remove(key);
    entries[key] =
        completed || (durationMs > 0 && positionMs >= durationMs - 1000)
            ? 0
            : positionMs;
    while (entries.length > 300) {
      entries.remove(entries.keys.first);
    }
    await GStrorage.localCache.put(storageKey, entries);
  }
}
