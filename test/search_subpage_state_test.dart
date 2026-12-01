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
import 'package:pilipala/pages/history_search/view.dart';
import 'package:pilipala/pages/fav_search/view.dart';
import 'package:pilipala/utils/storage.dart';
import 'package:pilipala/utils/global_data_cache.dart';

void main() {
  late Directory directory;
  setUpAll(() async {
    directory = await Directory.systemTemp.createTemp('search-subpage-');
    Hive.init(directory.path);
    Hive.registerAdapter(UserInfoDataAdapter());
    GStrorage.setting = await Hive.openBox('settings');
    GStrorage.userInfo = await Hive.openBox('user');
    GStrorage.localCache = await Hive.openBox('cache');
    GlobalDataCache().imgQuality = 10;
    await GStrorage.userInfo.put('userInfoCache', UserInfoData(mid: 1));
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
    testWidgets('${history ? "历史" : "收藏"}搜索多层返回保留词、列表和位置', (tester) async {
      Request();
      Request.dio.interceptors.clear();
      var requests = 0;
      Request.dio.interceptors.add(InterceptorsWrapper(onRequest: (o, h) {
        requests++;
        final items = List.generate(
            30,
            (i) => <String, dynamic>{
                  'id': i + 1,
                  'kid': i + 1,
                  'title': 'result $i',
                  'cover': 'https://example.invalid/img',
                  'duration': 60,
                  'progress': 0,
                  'videos': 1,
                  'view_at': 1,
                  'fav_time': 1,
                  'author_name': 'test',
                  'badge': '',
                  'tag_name': '',
                  'history': {
                    'oid': i + 1,
                    'business': 'archive',
                    'bvid': 'BV1xx411c7mD'
                  },
                  'upper': {'mid': 2, 'name': 'test', 'face': ''},
                  'cnt_info': {'play': 1, 'danmaku': 0},
                  'page': 1,
                  'type': 2,
                });
        h.resolve(Response(requestOptions: o, data: {
          'code': 0,
          'data': {
            'list': items,
            'page': {'total': 30},
            'medias': items,
            'has_more': false,
          },
        }));
      }));
      const route = '/search?searchType=0&mediaId=1';
      await tester.pumpWidget(GetMaterialApp(initialRoute: route, getPages: [
        GetPage(
            name: '/search',
            page: () =>
                history ? const HistorySearchPage() : const FavSearchPage())
      ]));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'first');
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await tester.pumpAndSettle();
      expect(find.textContaining('result '), findsWidgets);
      final field =
          tester.widget<TextField>(find.byType(TextField)).controller!;
      final first = tester.widget<ListView>(find.byType(ListView)).controller!;
      first.jumpTo(350);
      await tester.pumpAndSettle();
      final offset = first.offset;
      expect(offset, greaterThan(0));
      expect(requests, 1);
      Get.toNamed(route, preventDuplicates: false);
      await tester.pumpAndSettle();
      expect(tester.widget<TextField>(find.byType(TextField)).controller,
          isNot(same(field)));
      expect(tester.widget<TextField>(find.byType(TextField)).controller!.text,
          isEmpty);
      await tester.enterText(find.byType(TextField), 'second');
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await tester.pumpAndSettle();
      expect(tester.widget<ListView>(find.byType(ListView)).controller,
          isNot(same(first)));
      Get.back();
      await tester.pumpAndSettle();
      expect(tester.widget<TextField>(find.byType(TextField)).controller,
          same(field));
      expect(field.text, 'first');
      expect(tester.widget<ListView>(find.byType(ListView)).controller,
          same(first));
      expect(first.offset, offset);
      expect(requests, 2);
      expect(find.textContaining('result '), findsWidgets);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    });
  }
}
