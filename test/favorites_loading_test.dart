import 'dart:io';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:pilipala/http/index.dart';
import 'package:pilipala/models/user/info.dart';
import 'package:pilipala/models/user/fav_folder.dart';
import 'package:pilipala/pages/fav/controller.dart';
import 'package:pilipala/pages/fav_detail/controller.dart';
import 'package:pilipala/models/user/fav_detail.dart';
import 'package:pilipala/utils/storage.dart';
import 'package:pilipala/utils/load_diagnostics.dart';

void main() {
  tearDown(() => LoadDiagnostics.setEnabled(false));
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
    LoadDiagnostics.setEnabled(true);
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
    expect(LoadDiagnostics.entries.single.operation,
        DiagnosticOperation.favoriteFolders);
    expect(LoadDiagnostics.entries.single.apiCode, -1);
    fail = false;
    await controller.queryFavFolder();
    expect(controller.favFolderList, isEmpty);
    expect(controller.currentPage, 2);
    expect(controller.loading.value, false);
    controller.scrollController.dispose();
  });
  test('传输错误经 GET 分类后记录，不包含请求参数与异常原文', () async {
    Request();
    Request.dio.interceptors.clear();
    LoadDiagnostics.setEnabled(true);
    Request.dio.interceptors
        .add(InterceptorsWrapper(onRequest: (options, handler) {
      handler.reject(DioException(
          requestOptions: options,
          type: DioExceptionType.connectionTimeout,
          message: 'SECRET'));
    }));
    await Request().get(Api.replyList, data: {'private': 'SECRET'});
    expect(LoadDiagnostics.entries.single.kind, 'timeout');
    expect(
        LoadDiagnostics.entries.single.operation, DiagnosticOperation.comments);
    expect(LoadDiagnostics.exportReport(), isNot(contains('SECRET')));
  });
  test('收藏视频分页失败不跳页，重试原页并保留已有视频', () async {
    // 本测试只验证分页状态，访客模式避免触发账号黑名单同步。
    await GStrorage.userInfo.delete('userInfoCache');
    Request();
    Request.dio.interceptors.clear();
    final pages = <int>[];
    Request.dio.interceptors
        .add(InterceptorsWrapper(onRequest: (options, handler) {
      // 过滤层黑名单同步不属于本测试。
      if (options.path.contains('black')) {
        handler.resolve(Response(requestOptions: options, data: {
          'code': 0,
          'data': {'list': [], 'total': 0}
        }));
        return;
      }
      pages.add(options.queryParameters['pn'] as int);
      handler.resolve(Response(
          requestOptions: options,
          data: pages.length == 1
              ? {'code': -1, 'message': '模拟分页失败'}
              : {
                  'code': 0,
                  'data': {
                    'info': {'media_count': 1},
                    'medias': [],
                    'has_more': false
                  }
                }));
    }));
    final controller = FavDetailController()..mediaId = 123;
    controller.currentPage = 2;
    controller.favList.add(FavDetailItemData(id: 1));
    controller.mediaCount.value = 2;
    await controller.queryUserFavFolderDetail(type: 'onLoad');
    expect(controller.currentPage, 2);
    expect(controller.favList, hasLength(1));
    expect(controller.loadError.value, isNotEmpty);
    await controller.retryContents();
    expect(pages, [2, 2]);
    expect(controller.currentPage, 3);
    expect(controller.favList, hasLength(1));
    expect(controller.loading.value, false);
  });
}
