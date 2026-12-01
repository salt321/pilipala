import 'dart:io';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart' hide Response;
import 'package:hive/hive.dart';
import 'package:pilipala/http/index.dart';
import 'package:pilipala/http/black.dart';
import 'package:pilipala/models/user/black.dart';
import 'package:pilipala/models/user/info.dart';
import 'package:pilipala/pages/history/view.dart';
import 'package:pilipala/pages/later/view.dart';
import 'package:pilipala/utils/storage.dart';
import 'package:pilipala/utils/list_removal.dart';
import 'package:pilipala/utils/global_data_cache.dart';

void main() {
  late Directory directory;
  setUpAll(() async {
    directory = await Directory.systemTemp.createTemp('history-later-state-');
    Hive.init(directory.path);
    Hive.registerAdapter(UserInfoDataAdapter());
    GStrorage.setting = await Hive.openBox('settings');
    GStrorage.userInfo = await Hive.openBox('user');
    GStrorage.localCache = await Hive.openBox('cache');
    GlobalDataCache().imgQuality = 10;
    await GStrorage.userInfo.put('userInfoCache', UserInfoData(mid: 1));
    // 本测试验证列表状态，不依赖真实 Cookie 或黑名单网络同步。
    await BlackHttp.ensureSynced(
        force: true,
        pageLoader: (_) async => {
              'status': true,
              'data': BlackListDataModel.fromJson({'total': 0, 'list': []}),
            });
  });
  tearDown(() => Get.reset());
  tearDownAll(() async {
    await Hive.close();
    await directory.delete(recursive: true);
  });

  for (final history in [true, false]) {
    testWidgets('${history ? "历史记录" : "稍后再看"}多层路由返回保留内容与滚动位置', (tester) async {
      Request();
      Request.dio.interceptors.clear();
      var requests = 0;
      Request.dio.interceptors.add(InterceptorsWrapper(onRequest: (o, h) {
        if (o.path == Api.blackLst) {
          h.resolve(Response(requestOptions: o, data: {
            'code': 0,
            'data': {'total': 0, 'list': []},
          }));
          return;
        }
        if (o.path == Api.historyStatus) {
          h.resolve(
              Response(requestOptions: o, data: {'code': -1, 'data': false}));
          return;
        }
        requests++;
        final items = List.generate(
            30,
            (i) => <String, dynamic>{
                  'aid': i + 1,
                  'kid': i + 1,
                  'cid': i + 1,
                  'bvid': 'BV1xx411c7mD',
                  'title': 'item $i',
                  'pic': '',
                  'cover': 'https://example.invalid/img',
                  'duration': 60,
                  'progress': 0,
                  'videos': 1,
                  'view_at': 1,
                  'author_name': 'test',
                  'author_mid': 2,
                  'badge': '',
                  'tag_name': '',
                  'history': {
                    'oid': i + 1,
                    'business': 'archive',
                    'bvid': 'BV1xx411c7mD'
                  },
                  'owner': {'mid': 2, 'name': 'test', 'face': ''},
                  'stat': {'view': 1, 'danmaku': 0},
                  'dimension': <String, dynamic>{},
                });
        h.resolve(Response(requestOptions: o, data: {
          'code': 0,
          'data': {'count': 30, 'list': items},
        }));
      }));
      await tester.pumpWidget(GetMaterialApp(
        initialRoute: '/list',
        getPages: [
          GetPage(
              name: '/list',
              page: () => history ? const HistoryPage() : const LaterPage())
        ],
      ));
      await tester.pumpAndSettle();
      expect(find.textContaining('item '), findsWidgets,
          reason: tester
              .widgetList<Text>(find.byType(Text))
              .map((e) => e.data)
              .join('|'));
      final first = tester
          .widget<CustomScrollView>(find.byType(CustomScrollView))
          .controller!;
      first.jumpTo(350);
      await tester.pumpAndSettle();
      final offset = first.offset;
      expect(offset, greaterThan(0));
      expect(requests, 1);
      Get.toNamed('/list', preventDuplicates: false);
      await tester.pumpAndSettle();
      final second = tester
          .widget<CustomScrollView>(find.byType(CustomScrollView))
          .controller!;
      expect(identical(first, second), false);
      expect(second.offset, 0);
      expect(requests, 2);
      final target = history ? RemovalTarget.history : RemovalTarget.watchLater;
      final key = history ? 'archive_30' : '30';
      ListRemovalBus.publish(ListRemoval(2, target, key: key));
      await tester.pumpAndSettle();
      expect(
          tester
              .widget<SliverList>(find.byType(SliverList))
              .delegate
              .estimatedChildCount,
          30);
      ListRemovalBus.publish(ListRemoval(1, target, key: key));
      await tester.pumpAndSettle();
      expect(
          tester
              .widget<SliverList>(find.byType(SliverList))
              .delegate
              .estimatedChildCount,
          29);
      Get.back();
      await tester.pumpAndSettle();
      expect(
          tester
              .widget<CustomScrollView>(find.byType(CustomScrollView))
              .controller,
          same(first));
      expect(first.offset, offset);
      expect(
          tester
              .widget<SliverList>(find.byType(SliverList))
              .delegate
              .estimatedChildCount,
          29);
      expect(requests, 2);
      expect(find.textContaining('item '), findsWidgets);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    });
  }
}
