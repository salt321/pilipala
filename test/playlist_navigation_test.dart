import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:pilipala/models/offline_media.dart';
import 'package:pilipala/models/offline_playlist.dart';
import 'package:pilipala/pages/offline_media/controller.dart';

void main() {
  testWidgets('播放后返回保留列表详情，重复播放不丢失详情路由', (tester) async {
    final controller = OfflineMediaController();
    final playlist = OfflinePlaylist.fromJson({'id': 'test', 'name': '列表'});
    final item = OfflineMediaItem.fromJson({
      'cacheKey': 'video',
      'bvid': 'BV1xx411c7mD',
      'cid': 42,
      'title': '视频',
    });
    await tester.pumpWidget(GetMaterialApp(
      getPages: [
        GetPage(
          name: '/video',
          page: () => const Scaffold(body: Text('播放器')),
        ),
      ],
      home: Scaffold(body: Builder(builder: (context) {
        return TextButton(
          onPressed: () => showModalBottomSheet<void>(
            context: context,
            builder: (_) => const SizedBox(
              height: 200,
              child: Text('列表详情'),
            ),
          ),
          child: const Text('所有列表'),
        );
      })),
    ));
    await tester.tap(find.text('所有列表'));
    await tester.pumpAndSettle();
    final detailElement = tester.element(find.text('列表详情'));
    for (final inherit in [false, true]) {
      controller.playPlaylist(playlist, [item], resumeProgress: inherit);
      await tester.pumpAndSettle();
      expect(find.text('播放器'), findsOneWidget);
      expect(Get.arguments['playlistResumeProgress'], inherit);
      expect(Get.arguments['playlistId'], playlist.id);
      Get.back<void>();
      await tester.pumpAndSettle();
      expect(find.text('列表详情'), findsOneWidget);
      expect(tester.element(find.text('列表详情')), same(detailElement));
    }
    Get.back<void>();
    await tester.pumpAndSettle();
    expect(find.text('列表详情'), findsNothing);
    expect(find.text('所有列表'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    Get.reset();
  });
}
