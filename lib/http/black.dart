import 'dart:async';
import 'dart:developer' show log;
import '../models/user/black.dart';
import 'index.dart';
import 'package:get/get.dart';
import '../utils/storage.dart';
import '../utils/blacklist_filter.dart';

class BlackHttp {
  static final revision = 0.obs;
  static final Map<int, Set<int>> _cache = {};
  static final Map<int, Future<bool>> _pending = {};
  static final Map<int, DateTime> _synced = {};
  static final Map<int, DateTime> _retryAfter = {};
  static final Map<int, int> _versions = {};
  static final Map<int, Set<int>> _local = {};
  static Future<void> _localTail = Future.value();
  static int get account => GStrorage.userInfo.get('userInfoCache')?.mid ?? 0;

  static Set<int> get serverIds {
    final id = account;
    if (id <= 0) return <int>{};
    return _cache.putIfAbsent(id, () {
      final raw = GStrorage.setting.get('blacklist.v2.$id', defaultValue: []);
      return raw is List
          ? raw
              .map(BlacklistFilter.uid)
              .whereType<int>()
              .where((id) => id > 0)
              .toSet()
          : <int>{};
    });
  }

  static Set<int> get localIds => _local.putIfAbsent(account, () {
        final raw = GStrorage.setting
            .get('blacklist.local.v1.$account', defaultValue: []);
        return raw is List
            ? raw
                .map(BlacklistFilter.uid)
                .whereType<int>()
                .where((id) => id > 0)
                .toSet()
            : <int>{};
      });

  static Set<int> get blockedIds => {...serverIds, ...localIds};

  static Future<void> setLocal(int mid, bool blocked) {
    final id = account;
    final operation = _localTail.then((_) async {
      if (mid <= 0 || account != id) throw StateError('Invalid account or UID');
      final next = Set<int>.of(localIds);
      if (blocked) {
        next.add(mid);
      } else {
        next.remove(mid);
      }
      await GStrorage.setting.put('blacklist.local.v1.$id', next.toList());
      _local[id] = next;
      revision.value++;
    });
    _localTail =
        operation.then<void>((_) {}, onError: (Object _, StackTrace __) {});
    return operation;
  }

  static bool isBlocked(Object? mid) {
    revision.value;
    final uid = BlacklistFilter.uid(mid);
    return serverIds.contains(uid) || localIds.contains(uid);
  }

  /// An empty cached list is valid. Without a baseline, wait for the first
  /// complete sync so a new account never briefly shows blocked content.
  static Future<bool> prepareContentFilter(
      {Future<Map<String, dynamic>> Function(int)? pageLoader}) async {
    final id = account;
    if (id <= 0) return true;
    if (GStrorage.setting.get('blacklist.v2.$id') is! List) {
      return ensureSynced(pageLoader: pageLoader);
    }
    final retry = _retryAfter[id];
    if (!_pending.containsKey(id) &&
        (retry == null || !DateTime.now().isBefore(retry))) {
      final version = _versions[id];
      unawaited(ensureSynced(pageLoader: pageLoader).then((ok) {
        if (!ok && account == id && _versions[id] == version) {
          _retryAfter[id] = DateTime.now().add(const Duration(seconds: 15));
          log('Blacklist refresh failed; keeping cached filters');
        }
      }));
    }
    return true;
  }

  static Future<bool> ensureSynced(
      {bool force = false,
      Future<Map<String, dynamic>> Function(int)? pageLoader}) async {
    final id = account;
    if (id <= 0) return true;
    if (!force &&
        _synced[id] != null &&
        DateTime.now().difference(_synced[id]!) < const Duration(minutes: 1)) {
      return true;
    }
    if (_pending[id] != null) return _pending[id]!;
    final task = _sync(id, pageLoader);
    _pending[id] = task;
    try {
      final success = await task;
      if (success) _retryAfter.remove(id);
      return success;
    } catch (error) {
      log('Blacklist sync failed: ${error.runtimeType}');
      return false;
    } finally {
      _pending.remove(id);
    }
  }

  static Future<bool> _sync(
      int id, Future<Map<String, dynamic>> Function(int)? pageLoader) async {
    final version = _versions[id] ?? 0;
    final collected = <int>{};
    var invalidated = false;
    final subscription =
        GStrorage.userInfo.watch(key: 'userInfoCache').listen((event) {
      if (event.value?.mid != id) invalidated = true;
    });
    try {
      for (var page = 1; page <= 1000; page++) {
        final result = pageLoader == null
            ? await blackList(pn: page, ps: 50)
            : await pageLoader(page);
        if (invalidated || account != id || result['status'] != true) {
          return false;
        }
        final data = result['data'] as BlackListDataModel;
        final items = data.list ?? [];
        final before = collected.length;
        collected.addAll(items.map((item) => item.mid).whereType<int>());
        if (collected.length >= (data.total ?? 0)) {
          if ((_versions[id] ?? 0) != version) return false;
          await GStrorage.setting.put('blacklist.v2.$id', collected.toList());
          if (invalidated || account != id || (_versions[id] ?? 0) != version) {
            return false;
          }
          _cache[id] = collected;
          _synced[id] = DateTime.now();
          revision.value++;
          return true;
        }
        if (items.isEmpty || collected.length == before) return false;
      }
    } catch (_) {
      // Caller reports failure; a partial page set is never published.
      return false;
    } finally {
      await subscription.cancel();
    }
    return false;
  }

  static Future<void> recordRelation(
      int accountId, int mid, bool blocked) async {
    if (account != accountId) throw StateError('Account changed');
    final next = Set<int>.of(serverIds);
    if (blocked) {
      next.add(mid);
    } else {
      next.remove(mid);
    }
    _versions[accountId] = (_versions[accountId] ?? 0) + 1;
    _cache[accountId] = next;
    _synced.remove(accountId);
    _retryAfter.remove(accountId);
    revision.value++;
    await GStrorage.setting.put('blacklist.v2.$accountId', next.toList());
  }

  static Future blackList({required int pn, int? ps}) async {
    try {
      var res = await Request().get(Api.blackLst, data: {
        'pn': pn,
        'ps': ps ?? 50,
        're_version': 0,
        'jsonp': 'jsonp',
        'csrf': await Request.getCsrf(),
      });
      if (res.data is Map && res.data['code'] == 0 && res.data['data'] is Map) {
        final raw = res.data['data'];
        if (raw['total'] == 0 && raw['list'] == null) raw['list'] = [];
        if (raw['list'] is! List || raw['total'] is! int) {
          throw const FormatException('Invalid blacklist page');
        }
        return {
          'status': true,
          'data': BlackListDataModel.fromJson(res.data['data'])
        };
      } else {
        return {
          'status': false,
          'data': [],
          'msg': '黑名单同步失败，请检查登录状态后重试',
        };
      }
    } catch (_) {
      return {'status': false, 'msg': '黑名单请求异常，请稍后重试'};
    }
  }

  // 移除黑名单
  static Future removeBlack({required int fid}) async {
    final id = account;
    try {
      var res = await Request().post(
        Api.removeBlack,
        data: {
          'act': 6,
          'csrf': await Request.getCsrf(),
          'fid': fid,
          'jsonp': 'jsonp',
          're_src': 116,
        },
      );
      if (res.data['code'] == 0) {
        await recordRelation(id, fid, false);
        return {
          'status': true,
          'data': [],
          'msg': '操作成功',
        };
      } else {
        return {
          'status': false,
          'data': [],
          'msg': res.data['message'],
        };
      }
    } catch (_) {
      return {'status': false, 'msg': '解除拉黑状态未确认，请刷新后重试'};
    }
  }
}
