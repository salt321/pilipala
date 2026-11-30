import 'package:flutter_test/flutter_test.dart';
import 'package:pilipala/http/live.dart';
import 'package:pilipala/models/live/item.dart';

void main() {
  test('公开列表解析房间并过滤无效ID', () {
    final result = LiveHttp.parseLiveList({
      'code': 0,
      'data': {
        'list': [
          {'roomid': 123, 'uid': 456, 'title': '直播', 'uname': '主播'},
          {'room_id': '789'},
          {'roomid': 0},
        ]
      }
    });
    expect(result['status'], true);
    expect((result['data'] as List<LiveItemModel>).map((item) => item.roomId),
        [123, 789]);
  });
  test('风控与结构错误不伪装成成功空列表', () {
    expect(LiveHttp.parseLiveList({'code': -352})['status'], false);
    expect(LiveHttp.parseLiveList({'code': 0, 'data': {}})['status'], false);
    expect(LiveHttp.parseLiveList(null)['status'], false);
  });
  test('合法空列表保留空状态', () {
    final result = LiveHttp.parseLiveList({
      'code': 0,
      'data': {'list': []}
    });
    expect(result['status'], true);
    expect(result['data'], isEmpty);
  });
}
