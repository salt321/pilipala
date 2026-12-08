import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:pilipala/models/offline_playback_queue.dart';
import 'package:pilipala/models/offline_playlist.dart';

void main() {
  test(
      'reroll after clicking the last item prepares a new round without changing history',
      () {
    final queue = OfflinePlaybackQueue(
        length: 6,
        startIndex: 0,
        mode: OfflinePlayMode.shuffle,
        random: Random(8));
    final last = queue.playOrder.indices.last;
    queue.select(last);
    final previous = queue.peekPrevious();
    expect(queue.reshuffleUpcoming(), true);
    expect(queue.current, last);
    expect(queue.peekPrevious(), previous);
    expect(queue.playOrder.currentPosition, 0);
    expect(queue.playOrder.indices.length, 6);
    expect(queue.playOrder.indices.toSet().length, 6);
    expect(queue.peekNext(), queue.playOrder.indices[1]);
    expect(queue.peekNext(), isNot(last));
  });

  test(
      'reroll after moving current to the tail and when one item remains works',
      () {
    final queue = OfflinePlaybackQueue(
        length: 5,
        startIndex: 0,
        mode: OfflinePlayMode.shuffle,
        random: Random(2));
    final order = queue.playOrder.indices.toList();
    order.add(order.removeAt(0));
    queue.setPlayOrder(order, 4);
    expect(queue.reshuffleUpcoming(), true);
    expect(queue.current, 0);
    expect(queue.playOrder.indices.toSet(), {0, 1, 2, 3, 4});
    queue.select(queue.playOrder.indices[3]);
    expect(queue.reshuffleUpcoming(), true);
    expect(queue.playOrder.indices.length, 5);
    final before = queue.playOrder.indices.toList();
    expect(queue.reshuffleUpcoming(), true);
    expect(queue.playOrder.indices, isNot(before));
    expect(queue.peekNext(), queue.playOrder.indices[1]);
  });

  test('shuffle clicks keep rows stable and current-item clicks are no-ops',
      () {
    final queue = OfflinePlaybackQueue(
        length: 4,
        startIndex: 0,
        mode: OfflinePlayMode.shuffle,
        random: Random(7));
    final initial = queue.playOrder.indices.toList();
    queue.select(0);
    expect(queue.peekPrevious(), isNull);
    expect(queue.playOrder.indices, initial);
    queue.commitNext();
    final played = queue.current;
    queue.select(0);
    expect(queue.playOrder.indices, initial);
    expect(queue.playOrder.currentPosition, 0);
    expect(queue.peekPrevious(), played);
    queue.select(0);
    expect(queue.playOrder.indices, initial);
    expect(queue.peekPrevious(), played);
    queue.select(initial.last);
    expect(queue.playOrder.indices, initial);
    queue.commitNext();
    expect(queue.playOrder.indices.length, 4);
    expect(queue.playOrder.indices.toSet().length, 4);
    expect(queue.playOrder.indices.first, queue.current);
    queue.select(queue.playOrder.indices.last);
    queue.commitNext();
    expect(queue.playOrder.indices.length, 4);
    expect(queue.playOrder.indices.toSet().length, 4);
  });

  test(
      'moving current and played items preserves current source and real history',
      () {
    final queue = OfflinePlaybackQueue(
        length: 4, startIndex: 0, mode: OfflinePlayMode.sequential);
    queue.commitNext();
    queue.setPlayOrder([2, 1, 3, 0], 1);
    expect(queue.current, 1);
    expect(queue.playOrder.currentPosition, 1);
    expect(queue.peekPrevious(), 0);
    expect(queue.peekNext(), 3);
    queue.setPlayOrder([2, 3, 0, 1], 3);
    expect(queue.current, 1);
    expect(queue.peekNext(), isNull);
    queue.commitPrevious();
    expect(queue.current, 0);
    expect(queue.playOrder.currentPosition, 2);
    expect(queue.peekNext(), 1);
  });

  test('manual list loop follows edited order and removal remaps it', () {
    final queue = OfflinePlaybackQueue(
        length: 3, startIndex: 0, mode: OfflinePlayMode.listRepeat);
    queue.setPlayOrder([1, 2, 0, 0], 2);
    queue.commitNext();
    expect(queue.current, 0);
    expect(queue.peekNext(), 1);
    queue.remap([0, 2]);
    expect(queue.playOrder.indices, [1, 0, 0]);
    expect(queue.peekNext(), 1);
  });

  test('manual upcoming order preserves playing item and previous history', () {
    final queue = OfflinePlaybackQueue(
        length: 4,
        startIndex: 0,
        mode: OfflinePlayMode.shuffle,
        random: Random(4));
    final pending = queue.playOrder.indices.skip(1).toList().reversed.toList();
    queue.setPlayOrder([0, ...pending], 0);
    expect(queue.current, 0);
    expect(queue.playOrder.indices, [0, ...pending]);
    expect(queue.peekNext(), pending.first);
    queue.commitNext();
    expect(queue.peekPrevious(), 0);
    expect(queue.peekNext(), pending[1]);
    queue.commitPrevious();
    expect(queue.peekNext(), pending.first);
    expect(() => queue.setPlayOrder([0], 0), throwsArgumentError);
  });

  test('manually reordered sequential queue stops after its last pending item',
      () {
    final queue = OfflinePlaybackQueue(
        length: 4, startIndex: 0, mode: OfflinePlayMode.sequential);
    queue.setPlayOrder([0, 3, 2, 1], 0);
    for (final index in [3, 2, 1]) {
      expect(queue.peekNext(), index);
      queue.commitNext();
    }
    expect(queue.peekNext(), isNull);
    expect(queue.playOrder.indices, [0, 3, 2, 1]);
  });
  test('新一轮重新随机不遗漏上一轮末项且不立即重复', () {
    final queue = OfflinePlaybackQueue(
        length: 6,
        startIndex: 0,
        mode: OfflinePlayMode.shuffle,
        random: Random(9));
    for (var i = 0; i < 5; i++) {
      queue.commitNext();
    }
    final before = queue.playOrder;
    expect(queue.reshuffleUpcoming(), true);
    final after = queue.playOrder;
    expect(after.indices.skip(after.currentPosition + 1).toSet(),
        before.indices.skip(before.currentPosition + 1).toSet());
    expect(after.indices.skip(after.currentPosition + 1).length, 6);
    expect(queue.peekNext(), isNot(queue.current));
  });
  test('切换模式保留当前视频与上一首历史', () {
    final queue = OfflinePlaybackQueue(
        length: 6,
        startIndex: 0,
        mode: OfflinePlayMode.sequential,
        random: Random(3));
    queue.commitNext();
    queue.changeMode(OfflinePlayMode.shuffle);
    expect(queue.current, 1);
    expect(queue.peekPrevious(), 0);
    expect(queue.playOrder.indices.skip(2).toSet(), {0, 2, 3, 4, 5});
    queue.changeMode(OfflinePlayMode.singleRepeat);
    expect(queue.peekNext(automatic: true), 1);
    queue.changeMode(OfflinePlayMode.sequential);
    expect(queue.peekNext(), 2);
  });

  test('重新随机保留当前和历史，待播无丢失重复且顺序确实改变', () {
    final queue = OfflinePlaybackQueue(
        length: 10,
        startIndex: 0,
        mode: OfflinePlayMode.shuffle,
        random: Random(4));
    queue.commitNext();
    final before = queue.playOrder;
    expect(queue.reshuffleUpcoming(), true);
    final after = queue.playOrder;
    expect(after.indices.take(2), before.indices.take(2));
    expect(after.indices.skip(2).toSet(), before.indices.skip(2).toSet());
    expect(after.indices, isNot(before.indices));
    expect(after.indices.toSet().length, 10);
    expect(queue.peekNext(), after.indices[after.currentPosition + 1]);
  });

  test('重新随机保留手动下一首，单项和非随机队列不变', () {
    final queue = OfflinePlaybackQueue(
        length: 6,
        startIndex: 0,
        mode: OfflinePlayMode.shuffle,
        random: Random(8));
    queue.playNext(4);
    expect(queue.reshuffleUpcoming(), true);
    expect(queue.peekNext(), 4);
    queue.commitNext();
    expect(queue.playOrder.indices.toSet().length, 6);
    expect(
        OfflinePlaybackQueue(
                length: 1, startIndex: 0, mode: OfflinePlayMode.shuffle)
            .reshuffleUpcoming(),
        false);
    queue.changeMode(OfflinePlayMode.sequential);
    expect(queue.reshuffleUpcoming(), false);
  });
  test('随机展示顺序与实际下一首一致，重复读取不重新洗牌', () {
    final queue = OfflinePlaybackQueue(
        length: 8, startIndex: 2, mode: OfflinePlayMode.shuffle);
    final order = queue.playOrder.indices;
    expect(queue.playOrder.indices, order);
    expect(order.first, 2);
    expect(order.toSet().length, 8);
    for (final next in order.skip(1)) {
      expect(queue.peekNext(), next);
      queue.commitNext();
    }
    final nextRound = queue.playOrder;
    expect(queue.peekNext(), nextRound.indices[nextRound.currentPosition + 1]);
    queue.commitPrevious();
    final previous = queue.playOrder;
    expect(queue.peekNext(), previous.indices[previous.currentPosition + 1]);
  });
  test('优先下一首展示与实际一致', () {
    final queue = OfflinePlaybackQueue(
        length: 5, startIndex: 0, mode: OfflinePlayMode.shuffle);
    queue.playNext(4);
    expect(queue.playOrder.indices[1], 4);
    expect(queue.peekNext(), 4);
    queue.commitNext();
    final order = queue.playOrder;
    expect(queue.peekNext(), order.indices[order.currentPosition + 1]);
  });
  test('editing queue preserves current identity and actual history', () {
    final queue = OfflinePlaybackQueue(
        length: 4, startIndex: 0, mode: OfflinePlayMode.shuffle);
    queue.select(2);
    queue.remap([3, 2, 0]);
    expect(queue.current, 1);
    expect(queue.peekPrevious(), 2);
    queue.playNext(0);
    expect(queue.peekNext(), 0);
    queue.commitNext();
    expect(queue.current, 0);
    expect(queue.peekPrevious(), 1);
    expect(() => queue.remap([1, 2]), throwsArgumentError);
  });
  test('顺序结束停止，列表循环回到首项', () {
    for (final mode in [
      OfflinePlayMode.sequential,
      OfflinePlayMode.listRepeat
    ]) {
      final queue = OfflinePlaybackQueue(length: 3, startIndex: 2, mode: mode);
      expect(queue.peekNext(), mode == OfflinePlayMode.sequential ? null : 0);
    }
  });

  test('单曲循环仅自动完成时重复，手动切歌仍前进', () {
    final queue = OfflinePlaybackQueue(
        length: 3, startIndex: 1, mode: OfflinePlayMode.singleRepeat);
    expect(queue.peekNext(automatic: true), 1);
    queue.commitNext(automatic: true);
    expect(queue.current, 1);
    expect(queue.peekNext(), 2);
    queue.commitNext();
    expect(queue.peekPrevious(), 1);
  });

  test('随机每轮不重复，轮次边界不连续重复，上一首遵循实际历史', () {
    final queue = OfflinePlaybackQueue(
        length: 100,
        startIndex: 17,
        mode: OfflinePlayMode.shuffle,
        random: Random(7));
    final first = [queue.current];
    for (var i = 1; i < 100; i++) {
      queue.commitNext();
      first.add(queue.current);
    }
    expect(first.toSet().length, 100);
    final last = queue.current;
    final next = queue.peekNext();
    expect(queue.peekNext(), next); // Failed/uncommitted loads do not consume.
    expect(next, isNot(last));
    queue.commitNext();
    final second = [queue.current];
    queue.commitPrevious();
    expect(queue.current, last);
    queue.commitNext();
    expect(queue.current, next);
    for (var i = 1; i < 100; i++) {
      queue.commitNext();
      second.add(queue.current);
    }
    expect(second.toSet().length, 100);
  });

  test('单项随机与空队列边界', () {
    final queue = OfflinePlaybackQueue(
        length: 1, startIndex: 0, mode: OfflinePlayMode.shuffle);
    expect(queue.peekPrevious(), isNull);
    queue.commitNext();
    expect(queue.current, 0);
    expect(
        () => OfflinePlaybackQueue(
            length: 0, startIndex: 0, mode: OfflinePlayMode.sequential),
        throwsArgumentError);
  });
}
