import 'dart:io';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:pilipala/http/index.dart';
import 'package:pilipala/models/user/info.dart';
import 'package:pilipala/models/user/fav_folder.dart';
import 'package:pilipala/pages/fav/controller.dart';
import 'package:pilipala/utils/storage.dart';

void main() {
  late Directory directory;
  setUpAll(() async {
    directory = await Directory.systemTemp.createTemp('fav-loading-');
    Hive.init(directory.path);
    Hive.registerAdapter(UserInfoDataAdapter());
    GStrorage.setting = await Hive.openBox('settings');
    GStrorage.userInfo = await Hive.openBox('user');
    GStrorage.localCache = await Hive.openBox('cache');
    await GStrorage.userInfo.put('userInfoCache', UserInfoData(mid: 1));
  });
  tearDownAll(() async {
    await Hive.close();
    await directory.delete(recursive: true);
  });
  test('收藏刷新失败保留旧列表及页码，重试恢复', () async {
    Request();
    Request.dio.interceptors.clear();
    var fail = true;
    Request.dio.interceptors
        .add(InterceptorsWrapper(onRequest: (options, handler) {
      handler.resolve(Response(
          requestOptions: options,
          data: fail
              ? {'code': -1, 'message': '模拟失败'}
              : {
                  'code': 0,
                  'data': {'count': 0, 'list': [], 'has_more': false}
                }));
    }));
    final controller = FavController()..mid = -1;
    controller.currentPage = 3;
    controller.favFolderList.add(FavFolderItemData(id: 123));
    final first = controller.queryFavFolder();
    expect(identical(first, controller.queryFavFolder()), true);
    await first;
    expect(controller.favFolderList.single.id, 123);
    expect(controller.currentPage, 3);
    expect(controller.loadError.value, isNotEmpty);
    fail = false;
    await controller.queryFavFolder();
    expect(controller.favFolderList, isEmpty);
    expect(controller.currentPage, 2);
    expect(controller.loading.value, false);
    controller.scrollController.dispose();
  });
}
