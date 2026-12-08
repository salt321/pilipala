import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:pilipala/models/offline_media.dart';
import 'package:pilipala/pages/offline_media/detail_panel.dart';
import 'package:pilipala/pages/video/detail/controller.dart';

// Presentation seam: no real player, file access, or network requests.
class _PanelController extends Fake implements VideoDetailController {
  @override
  final offlineItems = List.generate(
      1000,
      (index) => OfflineMediaItem.fromJson({
            'cacheKey': 'panel-$index',
            'title': '视频 $index',
            'qualityLabel': '1080P',
            'sizeBytes': 1048576,
            'durationSeconds': 60,
          }));
  @override
  late final offlineCurrentItem = Rxn<OfflineMediaItem>(offlineItems.first);
  @override
  final playingLocalFile = true.obs;
  @override
  final offlineSourceReady = true.obs;
  @override
  final queueRevision = 0.obs;
  @override
  final watchLaterTitle = '测试队列'.obs;
  @override
  int offlineCurrentIndex = 0;
  @override
  int get queueLength => offlineItems.length;
  int? selected;
  @override
  Future<void> playQueueItem(int index) async {
    selected = index;
    offlineCurrentIndex = index;
    offlineCurrentItem.value = offlineItems[index];
    queueRevision.value++;
  }

  @override
  Future<void> cacheCurrentQueueVideo() async {}
}

void main() {
  testWidgets('缓存详情隐藏保存和参数，队列可直接切换且懒构建', (tester) async {
    final controller = _PanelController();
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: CustomScrollView(slivers: [
          OfflineVideoDetailPanel(controller: controller),
        ]),
      ),
    ));
    expect(find.text('本地缓存'), findsOneWidget);
    expect(find.text('保存到本地'), findsNothing);
    expect(find.text('1080P'), findsNothing);
    expect(find.text('视频 999'), findsNothing);
    expect(find.byType(ListTile).evaluate().length, lessThan(20));
    await tester.tap(find.text('视频 1'));
    await tester.pump();
    expect(controller.selected, 1);
    expect(find.text('2/1000'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('实际播放源切换时更新在线保存按钮，加载中不允许保存', (tester) async {
    final controller = _PanelController();
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: CustomScrollView(slivers: [
          OfflineVideoDetailPanel(controller: controller),
        ]),
      ),
    ));
    controller.playingLocalFile.value = false;
    await tester.pump();
    expect(find.text('在线播放'), findsOneWidget);
    expect(find.text('保存到本地'), findsOneWidget);
    controller.offlineSourceReady.value = false;
    await tester.pump();
    expect(find.text('正在加载'), findsOneWidget);
    expect(find.text('保存到本地'), findsNothing);
    controller.playingLocalFile.value = true;
    controller.offlineSourceReady.value = true;
    await tester.pump();
    expect(find.text('本地缓存'), findsOneWidget);
    expect(find.text('保存到本地'), findsNothing);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });
}
