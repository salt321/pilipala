import 'package:pilipala/models/live/follow.dart';

import '../models/live/item.dart';
import '../models/live/room_info.dart';
import '../models/live/room_info_h5.dart';
import 'api.dart';
import 'init.dart';
import 'load_failure.dart';

class LiveHttp {
  static Map<String, dynamic> parseLiveList(dynamic body) {
    if (body is! Map || body['code'] != 0) {
      return {
        'status': false,
        'code': body is Map ? body['code'] : null,
        'failure_kind': body is Map ? body['failure_kind'] : 'invalid',
        'msg': body is Map && body['message'] is String
            ? body['message']
            : LoadFailure.fromApi(body is Map ? body['code'] : null).message,
      };
    }
    final rows = body['data'] is Map ? body['data']['list'] : null;
    if (rows is! List) return {'status': false, 'msg': '直播列表结构异常'};
    try {
      return {
        'status': true,
        'data': rows
            .whereType<Map>()
            .map(
                (row) => LiveItemModel.fromJson(Map<String, dynamic>.from(row)))
            .where((item) => item.roomId != null && item.roomId! > 0)
            .toList()
      };
    } catch (_) {
      return {'status': false, 'msg': '直播房间数据解析失败'};
    }
  }

  static Future liveList(
      {int? vmid,
      int? pn,
      int? ps,
      String? orderType,
      bool publicOnly = false}) async {
    if (!publicOnly) {
      try {
        final response = await Request().get(Api.liveList,
            data: {'page': pn ?? 1, 'page_size': ps ?? 30, 'platform': 'web'});
        final result = parseLiveList(response.data);
        if (result['status'] == true && (result['data'] as List).isNotEmpty) {
          return result;
        }
      } catch (_) {
        // 推荐失败继续请求公开列表；兜底失败必须反馈到页面。
      }
    }
    try {
      final response = await Request()
          .get('https://api.live.bilibili.com/room/v3/area/getRoomList', data: {
        'platform': 'web',
        'parent_area_id': 0,
        'area_id': 0,
        'sort_type': 'online',
        'page': pn ?? 1,
        'page_size': ps ?? 30
      });
      final result = parseLiveList(response.data);
      return {...result, 'publicFallback': true};
    } catch (_) {
      return {'status': false, 'msg': '推荐与公开直播列表均加载失败，请检查网络后重试'};
    }
  }

  static Future liveRoomInfo({roomId, qn}) async {
    var res = await Request().get(Api.liveRoomInfo, data: {
      'room_id': roomId,
      'protocol': '0,1',
      'format': '0,1,2',
      'codec': '0,1',
      'qn': qn,
      'platform': 'web',
      'ptype': 8,
      'dolby': 5,
      'panorama': 1,
    });
    if (res.data['code'] == 0) {
      return {'status': true, 'data': RoomInfoModel.fromJson(res.data['data'])};
    } else {
      return {
        'status': false,
        'data': [],
        'msg': res.data['message'],
        'code': res.data['code'],
        'failure_kind': res.data['failure_kind'],
      };
    }
  }

  static Future liveRoomInfoH5({roomId, qn}) async {
    var res = await Request().get(Api.liveRoomInfoH5, data: {
      'room_id': roomId,
    });
    if (res.data['code'] == 0) {
      return {
        'status': true,
        'data': RoomInfoH5Model.fromJson(res.data['data'])
      };
    } else {
      return {
        'status': false,
        'data': [],
        'msg': res.data['message'],
      };
    }
  }

  // 获取弹幕信息
  static Future liveDanmakuInfo({roomId}) async {
    var res = await Request().get(Api.getDanmuInfo, data: {
      'id': roomId,
    });
    if (res.data['code'] == 0) {
      return {
        'status': true,
        'data': res.data['data'],
      };
    } else {
      return {
        'status': false,
        'data': [],
        'msg': res.data['message'],
      };
    }
  }

  // 发送弹幕
  static Future sendDanmaku({roomId, msg}) async {
    var res = await Request().post(
      Api.sendLiveMsg,
      data: {
        'bubble': 0,
        'msg': msg,
        'color': 16777215, // 颜色
        'mode': 1, // 模式
        'room_type': 0,
        'jumpfrom': 71001, // 直播间来源
        'reply_mid': 0,
        'reply_attr': 0,
        'replay_dmid': '',
        'statistics': {"appId": 100, "platform": 5},
        'fontsize': 25, // 字体大小
        'rnd': DateTime.now().millisecondsSinceEpoch ~/ 1000, // 时间戳
        'roomid': roomId,
        'csrf': await Request.getCsrf(),
        'csrf_token': await Request.getCsrf(),
      },
    );
    if (res.data['code'] == 0) {
      return {
        'status': true,
        'data': res.data['data'],
      };
    } else {
      return {
        'status': false,
        'data': [],
        'msg': res.data['message'],
      };
    }
  }

  // 我的关注 正在直播
  static Future liveFollowing({int? pn, int? ps}) async {
    var res = await Request().get(Api.getFollowingLive, data: {
      'page': pn,
      'page_size': ps,
      'platform': 'web',
      'ignoreRecord': 1,
      'hit_ab': true,
    });
    if (res.data['code'] == 0) {
      return {
        'status': true,
        'data': LiveFollowingModel.fromJson(res.data['data'])
      };
    } else {
      return {
        'status': false,
        'data': [],
        'msg': res.data['message'],
      };
    }
  }

  // 直播历史记录
  static Future liveRoomEntry({required int roomId}) async {
    await Request().post(
      Api.liveRoomEntry,
      data: {
        'room_id': roomId,
        'platform': 'pc',
        'csrf_token': await Request.getCsrf(),
        'csrf': await Request.getCsrf(),
        'visit_id': '',
      },
    );
  }
}
