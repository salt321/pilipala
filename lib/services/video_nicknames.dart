import 'package:get/get.dart';
import 'package:hive/hive.dart';

/// Device-local, per-part aliases. Original metadata and shared playlists stay unchanged.
class VideoNicknames {
  static final revision = 0.obs;
  static String _key(String bvid, int cid) => 'videoNickname.v1.$bvid.$cid';

  static String? read(String bvid, int cid) {
    if (!Hive.isBoxOpen('localCache')) return null;
    final value = Hive.box<dynamic>('localCache').get(_key(bvid, cid));
    return value is String && value.isNotEmpty ? value : null;
  }

  static Future<void> save(String bvid, int cid, String value) async {
    final name = value.trim();
    if (bvid.isEmpty ||
        cid <= 0 ||
        name.length > 100 ||
        name.contains(RegExp(r'[\x00-\x1F]'))) {
      throw const FormatException('Invalid video nickname');
    }
    final box = Hive.box<dynamic>('localCache');
    if (name.isEmpty) {
      await box.delete(_key(bvid, cid));
    } else {
      await box.put(_key(bvid, cid), name);
    }
    revision.value++;
  }
}
