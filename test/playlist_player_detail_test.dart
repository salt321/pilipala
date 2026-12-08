import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:pilipala/models/offline_media.dart';
import 'package:pilipala/models/offline_playback_queue.dart';
import 'package:pilipala/models/offline_playlist.dart';
import 'package:pilipala/pages/offline_media/detail_panel.dart';
import 'package:pilipala/pages/video/detail/controller.dart';

// Presentation seam: no real player, file access, or network requests.
class _PanelController extends Fake implements VideoDetailController {
  @override
  bool get isClosed => false;
  @override
  String? get offlinePlaylistId => 'saved-list';
  bool? savedOrder;
  @override
  Future<void> reorderPlaybackQueue(List<int> order, int revision,
      {required int currentPosition, required bool save}) async {
    savedOrder = save;
    displayOrder = order;
    queueRevision.value++;
  }

  @override
  final offlineQueue = OfflinePlaybackQueue(
      length: 1000, startIndex: 0, mode: OfflinePlayMode.sequential);
  int rerolls = 0;
  @override
  void reshufflePlaylist() {
    rerolls++;
  }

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
  final queueExpanded = true.obs;
  @override
  final queueBusy = false.obs;
  List<int>? displayOrder;
  int? removed;
  @override
  ({List<int> indices, int currentPosition}) get queueDisplayOrder {
    final indices = displayOrder ?? List.generate(queueLength, (i) => i);
    return (
      indices: indices,
      currentPosition: indices.indexOf(offlineCurrentIndex)
    );
  }

  @override
  Future<void> removeOfflineQueueItem(int index,
      {required bool deleteCache}) async {
    removed = index;
  }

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
  testWidgets(
      'shuffle allows current and past rows to move without save prompt',
      (tester) async {
    final controller = _PanelController()..displayOrder = [0, 1, 2, 3];
    controller.offlineQueue.changeMode(OfflinePlayMode.shuffle);
    controller.offlineCurrentIndex = 1;
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: CustomScrollView(
      slivers: [OfflineVideoDetailPanel(controller: controller)],
    ))));
    for (final handle in tester.widgetList<ReorderableDragStartListener>(
        find.byType(ReorderableDragStartListener))) {
      expect(handle.enabled, true);
    }
    tester
        .widget<ReorderableListView>(find.byType(ReorderableListView))
        .onReorder(0, 4);
    await tester.pumpAndSettle();
    expect(controller.displayOrder, [1, 2, 3, 0]);
    expect(controller.savedOrder, false);
    expect(find.text('保存调整后的顺序？'), findsNothing);
    tester
        .widget<ReorderableListView>(find.byType(ReorderableListView))
        .onReorder(0, 3);
    await tester.pumpAndSettle();
    expect(controller.displayOrder, [2, 3, 1, 0]);
    expect(controller.savedOrder, false);
    expect(find.text('保存调整后的顺序？'), findsNothing);
    expect(controller.selected, isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
      'pending drag asks before saving and long press reuses removal choice',
      (tester) async {
    final controller = _PanelController()..displayOrder = [0, 1, 2, 3];
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: CustomScrollView(
      slivers: [OfflineVideoDetailPanel(controller: controller)],
    ))));
    expect(find.text('保存调整后的顺序？'), findsNothing);
    tester
        .widget<ReorderableListView>(find.byType(ReorderableListView))
        .onReorder(1, 3);
    await tester.pumpAndSettle();
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
    expect(controller.savedOrder, isNull);
    expect(controller.displayOrder, [0, 1, 2, 3]);
    tester
        .widget<ReorderableListView>(find.byType(ReorderableListView))
        .onReorder(1, 3);
    await tester.pumpAndSettle();
    await tester.tap(find.text('仅本次播放'));
    await tester.pumpAndSettle();
    expect(controller.savedOrder, false);
    expect(controller.displayOrder, [0, 2, 1, 3]);
    tester
        .widget<ReorderableListView>(find.byType(ReorderableListView))
        .onReorder(1, 3);
    await tester.pumpAndSettle();
    await tester.tap(find.text('保存到播放列表'));
    await tester.pumpAndSettle();
    expect(controller.savedOrder, true);
    await tester.longPress(find.text('视频 1'));
    await tester.pumpAndSettle();
    expect(find.text('重命名（昵称）'), findsOneWidget);
    await tester.tap(find.text('移除'));
    await tester.pumpAndSettle();
    expect(find.text('仅移除'), findsOneWidget);
    await tester.tap(find.text('仅移除'));
    await tester.pumpAndSettle();
    expect(controller.removed, 1);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('随机按钮只在随机模式出现，标题不含多余顺序说明', (tester) async {
    final controller = _PanelController();
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: CustomScrollView(
      slivers: [OfflineVideoDetailPanel(controller: controller)],
    ))));
    expect(find.textContaining('实际播放顺序'), findsNothing);
    expect(find.byTooltip('重新随机'), findsNothing);
    controller.offlineQueue.changeMode(OfflinePlayMode.shuffle);
    controller.queueRevision.value++;
    await tester.pump();
    await tester.tap(find.byTooltip('重新随机'));
    expect(controller.rerolls, 1);
    controller.queueBusy.value = true;
    await tester.pump();
    await tester.tap(find.byTooltip('重新随机'));
    expect(controller.rerolls, 1);
    await tester.pump();
    expect(find.text('正在切换或更新队列，请稍后重试'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });
  testWidgets('真实顺序映射和折叠保持可用，队列不显示三点菜单', (tester) async {
    final controller = _PanelController()..displayOrder = [2, 0, 1];
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: CustomScrollView(
      slivers: [OfflineVideoDetailPanel(controller: controller)],
    ))));
    expect(find.text('加入播放列表'), findsNothing);
    expect(tester.getTopLeft(find.text('视频 2')).dy,
        lessThan(tester.getTopLeft(find.text('视频 1')).dy));
    await tester.tap(find.text('视频 2'));
    await tester.pump();
    expect(controller.selected, 2);
    await tester.tap(find.text('测试队列'));
    await tester.pump();
    expect(find.byType(ListView), findsNothing);
    await tester.tap(find.text('测试队列'));
    await tester.pump();
    expect(find.byType(PopupMenuButton<String>), findsNothing);
    expect(find.byTooltip('视频操作'), findsNothing);
    expect(find.text('加入播放列表'), findsNothing);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });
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
    expect(find.text('正在播放'), findsOneWidget);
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
