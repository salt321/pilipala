import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pilipala/models/playlist_video.dart';
import 'package:pilipala/models/video/play/url.dart';
import 'package:pilipala/services/playlist_cache_task.dart';
import 'package:pilipala/services/offline_cache_service.dart';
import 'package:pilipala/pages/offline_media/cache_dialog.dart';

void main() {
  test('账号变化立即停止在途批次，切回后也不能恢复旧任务', () async {
    final changes = StreamController<void>.broadcast(sync: true);
    final pending = Completer<bool>();
    var started = 0;
    final task = PlaylistCacheTask(
      items: [
        const PlaylistVideo(bvid: 'BV1xx411c7mD', cid: 1, title: '视频').toMedia()
      ],
      isCached: (_) => false,
      isBusy: (_) => false,
      cancelDownload: (_) {},
      accountChanges: changes.stream,
      downloadOne: (_, __) {
        started++;
        return pending.future;
      },
    );
    final run = task.run();
    changes.add(null);
    expect(task.cancelled, true);
    pending.complete(false);
    await run;
    await task.retryUnfinished();
    expect(started, 1);
    expect(task.failures.single, contains('账号已变化'));
    await changes.close();
  });
  test('空间不足停止后续下载并提示，不误判其他文件错误', () async {
    expect(
        OfflineCacheService.isStorageFull(
            const FileSystemException('full', '', OSError('full', 28))),
        true);
    expect(
        OfflineCacheService.isStorageFull(
            const FileSystemException('denied', '', OSError('denied', 13))),
        false);
    var calls = 0;
    final task = PlaylistCacheTask(
        items: List.generate(
            2,
            (i) => PlaylistVideo(bvid: 'BV1xx411c7mD', cid: i + 1, title: '视频')
                .toMedia()),
        isCached: (_) => false,
        isBusy: (_) => false,
        cancelDownload: (_) {},
        downloadOne: (_, __) async {
          calls++;
          throw const OfflineStorageFullException();
        });
    await task.run();
    expect(calls, 1);
    expect(task.cancelled, true);
    expect(task.failures.single, contains('存储空间不足'));
  });
  final items = List.generate(
      5,
      (i) => PlaylistVideo(bvid: 'BV1xx411c7mD', cid: i + 1, title: 'item $i')
          .toMedia());

  test('串行、去重、缓存跳过、占用和单项失败继续', () async {
    final started = <int>[];
    var active = 0;
    final task = PlaylistCacheTask(
        items: [...items, items.first],
        isCached: (key) => key == items[0].cacheKey,
        isBusy: (key) => key == items[2].cacheKey,
        cancelDownload: (_) => fail('不应取消其他任务'),
        downloadOne: (item, _) async {
          active++;
          expect(active, 1);
          started.add(item.cid);
          await Future<void>.delayed(Duration.zero);
          active--;
          if (item.cid == 4) throw StateError('SECRET');
          return true;
        });
    await Future.wait([task.run(), task.run()]);
    expect(started, [2, 4, 5]);
    expect(task.items.length, 5);
    expect(task.skipped.value, 1);
    expect(task.completed.value, 2);
    expect(task.failures.length, 2);
    expect(task.failures.join(), isNot(contains('SECRET')));
    expect(task.processed.value, 5);
    expect(task.running.value, false);
  });

  test('等待地址时取消不取消别人的下载，也不启动下一项', () async {
    final gate = Completer<bool>();
    var starts = 0;
    final task = PlaylistCacheTask(
        items: items,
        isCached: (_) => false,
        isBusy: (_) => false,
        cancelDownload: (_) => fail('没有自有下载'),
        downloadOne: (_, __) {
          starts++;
          return gate.future;
        });
    final running = task.run();
    task.cancel();
    gate.complete(false);
    await running;
    expect(starts, 1);
    expect(task.cancelled, true);
    expect(task.failures, isEmpty);
  });

  test('重试只下载未完成项目，重复点击不启动并行任务', () async {
    final attempts = <int, int>{};
    final task = PlaylistCacheTask(
        items: items.take(2),
        isCached: (_) => false,
        isBusy: (_) => false,
        cancelDownload: (_) {},
        downloadOne: (item, _) async {
          attempts[item.cid] = (attempts[item.cid] ?? 0) + 1;
          await Future<void>.delayed(Duration.zero);
          return item.cid == 1 || attempts[item.cid]! > 1;
        });
    await task.run();
    expect(task.failures.length, 1);
    await Future.wait([task.retryUnfinished(), task.retryUnfinished()]);
    expect(attempts, {1: 1, 2: 2});
    expect(task.failures, isEmpty);
    expect(task.skipped.value, 1);
    expect(task.completed.value, 1);
  });

  test('停止后可继续，账号变化后不可继续', () async {
    var sameAccount = true;
    var starts = 0;
    final task = PlaylistCacheTask(
        items: items.take(2),
        isCached: (_) => false,
        isBusy: (_) => false,
        canContinue: () => sameAccount,
        cancelDownload: (_) {},
        downloadOne: (_, task) async {
          starts++;
          if (starts == 1) {
            task.cancel();
            return false;
          }
          return true;
        });
    await task.run();
    expect(starts, 1);
    sameAccount = false;
    await task.retryUnfinished();
    expect(starts, 1);
    sameAccount = true;
    await task.retryUnfinished();
    expect(starts, 3);
    expect(task.completed.value, 2);
  });

  test('账号变化停止后续项目', () async {
    var sameAccount = true;
    final task = PlaylistCacheTask(
        items: items,
        isCached: (_) => false,
        isBusy: (_) => false,
        cancelDownload: (_) {},
        canContinue: () => sameAccount,
        downloadOne: (_, __) async {
          sameAccount = false;
          return false;
        });
    await task.run();
    expect(task.processed.value, 1);
    expect(task.cancelled, true);
  });

  test('单段DURL完整缓存，多段和试看明确拒绝', () {
    final one = PlayUrlModel()..durl = [Durl(url: 'https://example.com/video')];
    expect(selectPlaylistCacheSource(one).audio, '');
    one.durl!.add(Durl(url: 'https://example.com/part2'));
    expect(() => selectPlaylistCacheSource(one),
        throwsA(isA<PlaylistCacheFailure>()));
    final trial = PlayUrlModel(acceptDesc: ['试看']);
    expect(() => selectPlaylistCacheSource(trial),
        throwsA(isA<PlaylistCacheFailure>()));
  });

  test('DASH选择AVC及独立音轨', () {
    final data = PlayUrlModel(
        dash: Dash(video: [
      VideoItem(baseUrl: 'https://example.com/hevc', codecs: 'hev1'),
      VideoItem(
          baseUrl: 'https://example.com/avc', codecs: 'avc1', height: 1080),
    ], audio: [
      AudioItem(baseUrl: 'https://example.com/audio')
    ]));
    final source = selectPlaylistCacheSource(data);
    expect(source.video, endsWith('/avc'));
    expect(source.audio, endsWith('/audio'));
    expect(source.quality, '1080P');
  });

  testWidgets('进度弹窗停止后可关闭', (tester) async {
    final gate = Completer<bool>();
    final task = PlaylistCacheTask(
        items: items,
        isCached: (_) => false,
        isBusy: (_) => false,
        cancelDownload: (_) {},
        downloadOne: (_, __) => gate.future);
    await tester.pumpWidget(MaterialApp(home: PlaylistCacheDialog(task: task)));
    expect(find.text('正在批量缓存'), findsOneWidget);
    await tester.tap(find.text('停止缓存'));
    await tester.pump();
    expect(task.cancelled, true);
    gate.complete(false);
    await tester.pumpAndSettle();
    expect(find.text('已停止缓存'), findsOneWidget);
    expect(find.text('关闭'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });
}
