import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pilipala/models/offline_media.dart';
import 'package:pilipala/models/offline_playlist.dart';
import 'package:pilipala/pages/offline_media/playlist_editor.dart';

OfflineMediaItem media(String key) => OfflineMediaItem.fromJson({
      'cacheKey': key,
      'title': key,
    });

Future<void> openEditor(
  WidgetTester tester,
  Future<void> Function(List<OfflineMediaItem>) onSave, {
  OfflinePlayMode mode = OfflinePlayMode.sequential,
  Future<void> Function(OfflinePlayMode)? onModeChanged,
}) async {
  await tester.pumpWidget(MaterialApp(
    theme: ThemeData(platform: TargetPlatform.macOS),
    home: Scaffold(
      body: OfflinePlaylistEditorSheet(
        playlist: OfflinePlaylist.fromJson({'id': 'test', 'name': '测试列表'})
            .copyWith(playMode: mode),
        items: [media('A'), media('B')],
        availableItems: [media('A'), media('B'), media('C')],
        onSave: onSave,
        onPlay: (_, __, ___) {},
        onModeChanged: onModeChanged ?? (_) async {},
      ),
    ),
  ));
}

Future<void> selectAll(WidgetTester tester, String action) async {
  await tester.tap(find.text(action));
  await tester.pumpAndSettle();
  await tester.tap(find.text('全选结果'));
  await tester.pump();
  await tester.tap(find.text('确认选择'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('外部点击可关闭列表，保存过程中仍受 PopScope 保护', (tester) async {
    final save = Completer<void>();
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: Builder(
      builder: (context) => TextButton(
        child: const Text('打开列表'),
        onPressed: () => showModalBottomSheet<void>(
          context: context,
          isScrollControlled: true,
          isDismissible: true,
          enableDrag: false,
          builder: (_) => OfflinePlaylistEditorSheet(
            playlist:
                OfflinePlaylist.fromJson({'id': 'dismiss', 'name': '弹层列表'}),
            items: [media('A'), media('B')],
            onSave: (_) async {},
            onPlay: (_, __, ___) {},
            onModeChanged: (_) => save.future,
          ),
        ),
      ),
    ))));
    await tester.tap(find.text('打开列表'));
    await tester.pumpAndSettle();
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();
    expect(find.text('弹层列表'), findsNothing);
    await tester.tap(find.text('打开列表'));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(DropdownButton<OfflinePlayMode>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('随机播放').last);
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tapAt(const Offset(10, 10));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('弹层列表'), findsOneWidget);
    save.complete();
    await tester.pumpAndSettle();
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();
    expect(find.text('弹层列表'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  Future<void> openMobile(WidgetTester tester,
      {required Future<void> Function(List<OfflineMediaItem>) save,
      bool cached = false,
      Future<void> Function(OfflineMediaItem)? delete,
      void Function(bool)? play}) async {
    await tester.pumpWidget(MaterialApp(
        theme: ThemeData(platform: TargetPlatform.android),
        home: Scaffold(
            body: OfflinePlaylistEditorSheet(
          playlist: OfflinePlaylist.fromJson({'id': 'mobile', 'name': '手机列表'}),
          items: [
            OfflineMediaItem.fromJson({
              'cacheKey': 'A',
              'title': 'A',
              'videoPath': cached ? '/tmp/cache.mp4' : ''
            })
          ],
          onSave: save,
          onDeleteCache: delete,
          readCacheRemovalImpact: (_) async => '影响其他引用列表此缓存。',
          onModeChanged: (_) async {},
          onPlay: (_, __, ___) {},
          onPlayWithProgress: (_, __, ___, inherit) => play?.call(inherit),
        ))));
  }

  testWidgets('手机使用加号且移除可取消，不暴露缓存删除给在线项目', (tester) async {
    var saves = 0;
    await openMobile(tester, save: (_) async {
      saves++;
    });
    expect(find.byTooltip('添加视频'), findsOneWidget);
    expect(find.byTooltip('分享播放列表'), findsOneWidget);
    expect(find.byTooltip('关闭'), findsNothing);
    expect(tester.getCenter(find.byTooltip('分享播放列表')).dx,
        lessThan(tester.getCenter(find.byTooltip('添加视频')).dx));
    expect(find.text('添加'), findsNothing);
    expect(find.text('删除'), findsNothing);
    expect(find.text('移除并删除缓存'), findsNothing);
    expect(find.byType(SwitchListTile), findsNothing);
    expect(find.byTooltip('从列表移除'), findsNothing);
    await tester.longPress(find.text('A'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('移除'));
    await tester.pumpAndSettle();
    expect(find.text('删除缓存'), findsNothing);
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
    expect(saves, 0);
    expect(find.byTooltip('从列表移除'), findsNothing);
    await tester.longPress(find.text('A'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('移除'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('仅移除'));
    await tester.pumpAndSettle();
    expect(saves, 1);
    expect(find.text('播放列表为空'), findsOneWidget);
  });

  testWidgets('手机删除缓存先保存列表，保存失败取消不删除文件', (tester) async {
    var deletes = 0;
    await openMobile(tester,
        cached: true,
        save: (_) async => throw StateError('disk'),
        delete: (_) async {
          deletes++;
        });
    expect(find.byTooltip('从列表移除'), findsNothing);
    await tester.longPress(find.text('A'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('移除'));
    await tester.pumpAndSettle();
    expect(find.textContaining('影响其他引用列表'), findsOneWidget);
    expect(tester.getCenter(find.text('仅移除')).dy,
        tester.getCenter(find.text('删除缓存')).dy);
    await tester.tap(find.text('删除缓存'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
    expect(deletes, 0);
    expect(find.text('A'), findsOneWidget);
  });

  testWidgets('手机每次开始播放询问历史进度，取消不播放', (tester) async {
    final choices = <bool>[];
    await openMobile(tester, save: (_) async {}, play: choices.add);
    await tester.tap(find.text('播放第 1 项'));
    await tester.pumpAndSettle();
    expect(find.text('播放进度'), findsOneWidget);
    expect(tester.getCenter(find.text('从头播放')).dy,
        tester.getCenter(find.text('继续播放')).dy);
    expect(find.textContaining('仅对本次播放队列生效'), findsNothing);
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
    expect(choices, isEmpty);
    await tester.tap(find.text('播放第 1 项'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('从头播放'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('播放第 1 项'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('继续播放'));
    await tester.pumpAndSettle();
    expect(choices, [false, true]);
  });
  testWidgets('播放模式自动保存并在重新打开时显示', (tester) async {
    var saved = OfflinePlayMode.sequential;
    await openEditor(tester, (_) async {}, onModeChanged: (mode) async {
      saved = mode;
    });
    await tester.tap(find.byType(DropdownButton<OfflinePlayMode>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('随机播放').last);
    await tester.pumpAndSettle();
    expect(saved, OfflinePlayMode.shuffle);
    await tester.pumpWidget(const SizedBox());
    await openEditor(tester, (_) async {}, mode: saved);
    expect(
        tester
            .widget<DropdownButton<OfflinePlayMode>>(
                find.byType(DropdownButton<OfflinePlayMode>))
            .value,
        saved);
  });

  testWidgets('模式保存失败不显示成功状态', (tester) async {
    await openEditor(tester, (_) async {}, onModeChanged: (_) async {
      throw StateError('write failed');
    });
    await tester.tap(find.byType(DropdownButton<OfflinePlayMode>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('列表循环').last);
    await tester.pumpAndSettle();
    expect(find.text('播放模式保存失败，请重新打开列表检查'), findsOneWidget);
    expect(
        tester
            .widget<DropdownButton<OfflinePlayMode>>(
                find.byType(DropdownButton<OfflinePlayMode>))
            .value,
        OfflinePlayMode.sequential);
  });
  testWidgets('添加后自动保存且不关闭编辑器', (tester) async {
    List<String>? saved;
    await openEditor(tester, (items) async {
      saved = items.map((e) => e.cacheKey).toList();
    });
    expect(find.text('保存修改'), findsNothing);
    expect(find.text('批量添加'), findsNothing);
    await selectAll(tester, '添加');
    expect(saved, ['A', 'B', 'C']);
    expect(find.text('C'), findsOneWidget);
    expect(find.text('测试列表'), findsOneWidget);
  });

  testWidgets('多项删除必须确认，取消不保存', (tester) async {
    var saves = 0;
    await openEditor(tester, (_) async {
      saves++;
    });
    await selectAll(tester, '删除');
    expect(find.text('删除 2 个列表项目？'), findsOneWidget);
    expect(saves, 0);
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
    expect(find.text('A'), findsOneWidget);
    expect(saves, 0);
    await selectAll(tester, '删除');
    await tester.tap(find.text('确认删除'));
    await tester.pumpAndSettle();
    expect(saves, 1);
    expect(find.text('播放列表为空'), findsOneWidget);
  });

  testWidgets('单项移除和排序分别自动保存', (tester) async {
    final snapshots = <List<String>>[];
    await openEditor(tester, (items) async {
      snapshots.add(items.map((e) => e.cacheKey).toList());
    });
    tester
        .widget<ReorderableListView>(find.byType(ReorderableListView))
        .onReorder(0, 2);
    await tester.pumpAndSettle();
    expect(snapshots.last, ['B', 'A']);
    await tester.longPress(find.text('B'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('移除'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('仅移除'));
    await tester.pumpAndSettle();
    expect(snapshots.last, ['A']);
    expect(snapshots.length, 2);
  });

  testWidgets('保存期间禁止重复修改，失败显示提示并保留可见列表', (tester) async {
    final pending = Completer<void>();
    var saves = 0;
    await openEditor(tester, (_) {
      saves++;
      return pending.future;
    });
    final reorder = tester
        .widget<ReorderableListView>(find.byType(ReorderableListView))
        .onReorder;
    reorder(0, 2);
    reorder(0, 2);
    await tester.pump();
    expect(saves, 1);
    expect(find.byType(LinearProgressIndicator), findsOneWidget);
    pending.completeError(StateError('write failed'));
    await tester.pumpAndSettle();
    expect(find.text('自动保存失败，请重新打开列表检查'), findsOneWidget);
    expect(find.byType(LinearProgressIndicator), findsNothing);
    expect(find.text('A'), findsOneWidget);
    expect(find.text('B'), findsOneWidget);
  });
}
