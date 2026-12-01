import 'dart:io';
import 'package:dio/dio.dart';
import 'package:hive/hive.dart';
import 'package:pilipala/http/index.dart';
import 'package:pilipala/utils/storage.dart';
import 'package:pilipala/pages/live/controller.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pilipala/http/live.dart';
import 'package:pilipala/models/live/item.dart';

void main() {
  late Directory directory;
  setUpAll(() async {
    directory = await Directory.systemTemp.createTemp('live-loading-');
    Hive.init(directory.path);
    GStrorage.setting = await Hive.openBox('settings');
    GStrorage.userInfo = await Hive.openBox('user');
    GStrorage.localCache = await Hive.openBox('cache');
  });
  tearDownAll(() async {
    await Hive.close();
    await directory.delete(recursive: true);
  });
  test('直播失败保留内容、合并请求并允许恢复', () async {
    Request();
    Request.dio.interceptors.clear();
    var fail = true;
    Request.dio.interceptors
        .add(InterceptorsWrapper(onRequest: (options, handler) {
      handler.resolve(Response(
          requestOptions: options,
          data: fail
              ? {'code': -1}
              : {
                  'code': 0,
                  'data': {
                    'list': [
                      {'roomid': 123}
                    ]
                  }
                }));
    }));
    final controller = LiveController();
    controller.liveList.add(LiveItemModel.fromJson({'roomid': 456}));
    final first = controller.queryLiveList('init');
    expect(identical(first, controller.queryLiveList('init')), true);
    await first;
    expect(controller.liveList.single.roomId, 456);
    expect(controller.loadError.value, isNotEmpty);
    expect(controller.loading.value, false);
    fail = false;
    await controller.queryLiveList('init');
    expect(controller.liveList.single.roomId, 123);
    expect(controller.loadError.value, isEmpty);
    controller.scrollController.dispose();
  });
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
