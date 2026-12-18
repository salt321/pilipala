import 'dart:developer' show log;

import 'package:pilipala/http/black.dart';
import 'package:pilipala/models/home/rcmd/result.dart';
import 'package:pilipala/models/model_rec_video_item.dart';
import 'package:pilipala/utils/recommend_filter.dart';
import 'package:pilipala/utils/storage.dart';

/// One bounded snapshot, not a history of the account's recommendations.
class FeedCache {
  static const _key = 'home.feed.v1';
  static const _limit = 20;

  static List<dynamic> read(String mode) {
    final items =
        mode == 'web' ? <RecVideoItemModel>[] : <RecVideoItemAppModel>[];
    try {
      final account = BlackHttp.account;
      final snapshot = GStrorage.localCache.get(_key);
      if (snapshot is! Map ||
          snapshot['account'] != account ||
          snapshot['mode'] != mode ||
          (account > 0 &&
              GStrorage.setting.get('blacklist.v2.$account') is! List)) {
        return items;
      }
      final age =
          DateTime.now().millisecondsSinceEpoch - (snapshot['time'] as int);
      if (age < 0 || age >= const Duration(days: 1).inMilliseconds) {
        return items;
      }
      // GetMaterialApp.onReady can run after the first grid build.
      RecommendFilter.update();
      for (final row in (snapshot['items'] as List).take(_limit)) {
        final json = Map<String, dynamic>.from(row as Map);
        // Hive restores nested maps as Map<dynamic, dynamic> on disk reads.
        if (mode == 'web') {
          for (final field in ['owner', 'stat']) {
            json[field] = Map<String, dynamic>.from(json[field] as Map);
          }
        }
        final dynamic item = mode == 'web'
            ? RecVideoItemModel.fromJson(json)
            : RecVideoItemAppModel.fromJson(json);
        if (_valid(item) &&
            !BlackHttp.isBlocked(item.owner.mid) &&
            !RecommendFilter.filter(item)) {
          items.add(item);
        }
      }
    } catch (_) {
      items.clear();
      log('Invalid recommendation cache; waiting for network');
    }
    return items;
  }

  static bool _valid(dynamic item) =>
      item.goto == 'av' &&
      (item.id ?? 0) > 0 &&
      (item.cid ?? 0) > 0 &&
      (item.owner?.mid ?? 0) > 0 &&
      item.owner.name != null &&
      item.title != null &&
      item.pic != null &&
      item.duration != null &&
      item.bvid != null &&
      item.bvid.isNotEmpty &&
      (item is! RecVideoItemModel || item.pubdate != null);

  // Only persist fields consumed by video cards, never raw responses or URIs.
  static Map<String, dynamic> _encode(dynamic item) => {
        'goto': 'av',
        'title': item.title,
        if (item is RecVideoItemModel) ...{
          'id': item.id,
          'cid': item.cid,
          'bvid': item.bvid,
          'pic': item.pic,
          'duration': item.duration,
          'pubdate': item.pubdate,
          'owner': {'mid': item.owner!.mid, 'name': item.owner!.name},
          'stat': {
            'view': item.stat!.view,
            'like': item.stat!.like,
            'danmaku': item.stat!.danmu
          },
          'is_followed': item.isFollowed,
          'rcmd_reason': {'content': item.rcmdReason},
        } else ...{
          'player_args': {
            'aid': item.id,
            'cid': item.cid,
            'duration': item.duration
          },
          'args': {'up_id': item.owner.mid, 'up_name': item.owner.name},
          'cover': item.pic,
          'cover_left_text_1': item.stat.view,
          'cover_left_text_2': item.stat.danmu,
          'bottom_rcmd_reason': item.isFollowed == 1 ? '已关注' : item.rcmdReason,
        }
      };

  static Future<void> save(
      String mode, int account, List<dynamic> videos) async {
    if (account != BlackHttp.account) return;
    try {
      final rows = videos.where(_valid).take(_limit).map(_encode).toList();
      if (rows.isEmpty) return;
      await GStrorage.localCache.put(_key, {
        'account': account,
        'mode': mode,
        'time': DateTime.now().millisecondsSinceEpoch,
        'items': rows,
      });
    } catch (_) {
      log('Could not persist recommendation cache');
    }
  }
}
