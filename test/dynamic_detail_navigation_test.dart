import 'dart:io';
import 'package:dio/dio.dart';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart' hide Response;
import 'package:pilipala/http/index.dart';
import 'package:hive/hive.dart';
import 'package:pilipala/models/dynamics/result.dart';
import 'package:pilipala/pages/dynamics/detail/view.dart';
import 'package:pilipala/pages/dynamics/detail/controller.dart';
import 'package:pilipala/models/video/reply/item.dart';
import 'package:pilipala/utils/storage.dart';

void main() {
  late Directory directory;
  setUpAll(() async {
    directory = await Directory.systemTemp.createTemp('dynamic-detail-');
    Hive.init(directory.path);
    GStrorage.setting = await Hive.openBox('settings');
    GStrorage.userInfo = await Hive.openBox('user');
    GStrorage.localCache = await Hive.openBox('cache');
  });
  tearDownAll(() async {
    await Hive.close();
    await directory.delete(recursive: true);
  });
  tearDown(() => Get.reset());

  testWidgets('同一原文连续打开的路由不共享滚动位置，返回保留父页', (tester) async {
    final item = DynamicItemModel.fromJson({
      'id_str': 'same-original',
      'type': 'DYNAMIC_TYPE_WORD',
      'modules': {
        'module_dynamic': {
          'desc': {'text': List.filled(50, '原文正文').join('\n')}
        }
      },
    });
    await tester.pumpWidget(GetMaterialApp(
      home: const Scaffold(),
      getPages: [
        GetPage(name: '/dynamicDetail', page: () => const DynamicDetailPage())
      ],
    ));
    Get.toNamed('/dynamicDetail', arguments: {'item': item, 'floor': 1});
    await tester.pumpAndSettle();
    final parent = tester
        .widget<CustomScrollView>(find.byType(CustomScrollView))
        .controller!;
    parent.jumpTo(400);
    await tester.pumpAndSettle();
    final savedOffset = parent.offset;
    Get.toNamed('/dynamicDetail',
        arguments: {'item': item, 'floor': 1}, preventDuplicates: false);
    await tester.pumpAndSettle();
    final child = tester
        .widget<CustomScrollView>(find.byType(CustomScrollView))
        .controller!;
    expect(identical(child, parent), false);
    expect(child.offset, 0);
    Get.back();
    await tester.pumpAndSettle();
    expect(
        tester
            .widget<CustomScrollView>(find.byType(CustomScrollView))
            .controller,
        same(parent));
    expect(parent.offset, savedOffset);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  test('分页失败停止自动请求，手动重试同页，去重后结束分页', () async {
    Request();
    Request.dio.interceptors.clear();
    final pages = <int>[];
    Request.dio.interceptors
        .add(InterceptorsWrapper(onRequest: (options, handler) {
      pages.add(options.queryParameters['pn'] as int);
      if (pages.length == 1) {
        handler.resolve(Response(requestOptions: options, data: {'code': -1}));
      } else if (pages.length == 2) {
        handler.resolve(
            Response(requestOptions: options, data: {'code': 0, 'data': null}));
      } else {
        handler.resolve(Response(requestOptions: options, data: {
          'code': 0,
          'data': {
            'page': {'acount': 21},
            'config': <String, dynamic>{},
            'upper': {'mid': 0},
            'top_replies': [],
            'replies': [
              for (final id in [1, 21, 21])
                {
                  'rpid': id,
                  'member': {
                    'mid': '1',
                    'level_info': {'current_level': 0},
                    'pendant': <String, dynamic>{}
                  },
                  'content': {'message': '测试评论'},
                  'up_action': <String, dynamic>{},
                }
            ],
          },
        }));
      }
    }));
    final controller = DynamicDetailController(123, 17);
    await controller.queryReplyList(reqType: 'onLoad');
    expect(pages, isEmpty); // 首页未成功，不允许跳到下一页。
    controller.currentPage = 1;
    controller.replyList
        .addAll(List.generate(20, (i) => ReplyItemModel(rpid: i + 1)));
    await controller.queryReplyList(reqType: 'onLoad');
    expect(controller.currentPage, 1);
    expect(controller.replyList, hasLength(20));
    expect(controller.loadMoreError.value, isNotEmpty);
    expect(controller.canLoadMore, false);
    await controller.queryReplyList(reqType: 'onLoad');
    expect(pages, [2]);
    await controller.retryLoadMore();
    expect(controller.currentPage, 1);
    expect(controller.loadingNextPage.value, false);
    final first = controller.retryLoadMore();
    final repeated = controller.retryLoadMore();
    expect(identical(first, repeated), true);
    await first;
    expect(pages, [2, 2, 2]);
    expect(controller.currentPage, 2);
    expect(controller.replyList, hasLength(21));
    expect(controller.loadMoreError.value, isEmpty);
    expect(controller.noMore.value, '没有更多了');
    await controller.queryReplyList(reqType: 'onLoad');
    expect(pages, hasLength(3));
    controller.scrollController.dispose();
  });

  test('评论异常保留已有数据与页码，重复请求合并并释放加载状态', () async {
    Request();
    Request.dio.interceptors.clear();
    var requests = 0;
    Request.dio.interceptors
        .add(InterceptorsWrapper(onRequest: (options, handler) {
      requests++;
      handler.resolve(
          Response(requestOptions: options, data: {'code': 0, 'data': null}));
    }));
    final controller = DynamicDetailController(123, 17);
    controller.currentPage = 2;
    controller.replyList.add(ReplyItemModel(rpid: 1));
    final first = controller.queryReplyList();
    final second = controller.queryReplyList();
    expect(identical(first, second), true);
    final result = await first;
    expect(result['status'], false);
    expect(requests, 1);
    expect(controller.replyList.single.rpid, 1);
    expect(controller.currentPage, 2);
    expect(controller.isLoadingMore, false);
    await controller.queryReplyList();
    expect(requests, 2);
    controller.scrollController.dispose();
  });

  testWidgets('首次评论失败后下拉刷新恢复，正文不被错误遮住', (tester) async {
    Request();
    Request.dio.interceptors.clear();
    var requests = 0;
    Request.dio.interceptors
        .add(InterceptorsWrapper(onRequest: (options, handler) {
      requests++;
      handler.resolve(Response(
          requestOptions: options,
          data: requests == 1
              ? {'code': -1, 'message': '模拟评论失败'}
              : {
                  'code': 0,
                  'data': {
                    'page': {'acount': 0},
                    'config': <String, dynamic>{},
                    'upper': {'mid': 0},
                    'replies': [],
                    'top_replies': [],
                  }
                }));
    }));
    final item = DynamicItemModel.fromJson({
      'id_str': 'reload-test',
      'type': 'DYNAMIC_TYPE_WORD',
      'basic': {'comment_id_str': '123', 'comment_type': 17},
      'modules': {
        'module_dynamic': {
          'desc': {'text': '正文始终保留'}
        }
      },
    });
    await tester.pumpWidget(GetMaterialApp(
      home: Scaffold(
          body: TextButton(
              onPressed: () => Get.toNamed('/dynamicDetail',
                  arguments: {'item': item, 'floor': 1}),
              child: const Text('打开'))),
      getPages: [
        GetPage(name: '/dynamicDetail', page: () => const DynamicDetailPage())
      ],
    ));
    await tester.tap(find.text('打开'));
    await tester.pumpAndSettle();
    expect(find.textContaining('接口状态码 -1'), findsOneWidget);
    expect(find.text('正文始终保留'), findsOneWidget);
    final refresh = tester
        .widget<RefreshIndicator>(find.byType(RefreshIndicator))
        .onRefresh();
    await tester.pumpAndSettle();
    await refresh;
    expect(requests, 2);
    expect(find.textContaining('接口状态码 -1'), findsNothing);
    expect(find.text('还没有评论'), findsOneWidget);
    expect(find.text('正文始终保留'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('引用原文无评论标识时详情仍显示正文且不触发 Obx 错误', (tester) async {
    final item = DynamicItemModel.fromJson({
      'id_str': 'quoted-no-comment',
      'type': 'DYNAMIC_TYPE_WORD',
      'modules': {
        'module_dynamic': {
          'desc': {'text': '引用原文应当可见'},
        },
      },
    });
    await tester.pumpWidget(GetMaterialApp(
      home: Scaffold(
          body: TextButton(
        onPressed: () => Get.toNamed('/dynamicDetail', arguments: {
          'item': item,
          'floor': 1,
        }),
        child: const Text('打开原文'),
      )),
      getPages: [
        GetPage(name: '/dynamicDetail', page: () => const DynamicDetailPage())
      ],
    ));
    await tester.tap(find.text('打开原文'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('引用原文应当可见'), findsOneWidget);
    expect(find.text('该动态没有可用的评论标识'), findsOneWidget);
    expect(find.byType(FloatingActionButton), findsNothing);
    expect(find.text('点击重试'), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
