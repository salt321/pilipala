import 'dart:async';
import 'storage.dart';

enum RemovalTarget { history, watchLater }

/// 删除成功后的瞬时通知；null key 表示清空或需要重新核对已看项目。
class ListRemoval {
  const ListRemoval(this.account, this.target, {this.key, this.clear = false});
  final int account;
  final RemovalTarget target;
  final String? key;
  final bool clear;
}

class ListRemovalBus {
  static final _events = StreamController<ListRemoval>.broadcast(sync: true);
  static Stream<ListRemoval> get events => _events.stream;
  static int get account => GStrorage.userInfo.get('userInfoCache')?.mid ?? 0;

  static void publish(ListRemoval event) {
    if (event.account > 0 && event.account == account) _events.add(event);
  }

  static String historyKey(dynamic kid, String? business) {
    final type = business == 'live'
        ? 'live'
        : (business?.contains('article') == true ? 'article' : 'archive');
    return '${type}_$kid';
  }
}
