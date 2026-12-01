import 'dart:io';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart' hide Response;
import 'package:hive/hive.dart';
import 'package:pilipala/http/index.dart';
import 'package:pilipala/models/user/info.dart';
import 'package:pilipala/pages/follow/view.dart';
import 'package:pilipala/utils/storage.dart';

void main() {
  late Directory directory;
  setUpAll(() async {
    directory = await Directory.systemTemp.createTemp('follow-state-');
    Hive.init(directory.path);
    Hive.registerAdapter(UserInfoDataAdapter());
    GStrorage.setting = await Hive.openBox('settings');
    GStrorage.userInfo = await Hive.openBox('user');
    GStrorage.localCache = await Hive.openBox('cache');
    await GStrorage.userInfo
        .put('userInfoCache', UserInfoData(mid: 1, uname: 'test'));
  });
  tearDownAll(() async {
    Get.reset();
    await Hive.close();
    await directory.delete(recursive: true);
  });

  testWidgets('关注页重建不重新获取分组或重置选中的标签', (tester) async {
    Request();
    Request.dio.interceptors.clear();
    var tagRequests = 0;
    Request.dio.interceptors.add(InterceptorsWrapper(
      onRequest: (options, handler) {
        final tags = options.path == Api.followUpTag;
        if (tags) tagRequests++;
        handler.resolve(Response(requestOptions: options, data: {
          'code': 0,
          'data': tags
              ? [
                  {'tagid': 0, 'name': '全部', 'count': 0},
                  {'tagid': 1, 'name': '分组', 'count': 0},
                ]
              : [],
        }));
      },
    ));
    Widget host(Brightness brightness) => GetMaterialApp(
          theme: ThemeData(brightness: brightness),
          initialRoute: '/follow?mid=1',
          getPages: [GetPage(name: '/follow', page: () => const FollowPage())],
        );
    await tester.pumpWidget(host(Brightness.light));
    await tester.pumpAndSettle();
    expect(tagRequests, 1);
    await tester.tap(find.text('分组'));
    await tester.pumpAndSettle();
    final controller = tester.widget<TabBar>(find.byType(TabBar)).controller!;
    expect(controller.index, 1);
    await tester.pumpWidget(host(Brightness.dark));
    await tester.pumpAndSettle();
    expect(tagRequests, 1);
    expect(tester.widget<TabBar>(find.byType(TabBar)).controller,
        same(controller));
    expect(controller.index, 1);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });
}
