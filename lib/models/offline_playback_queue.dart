import 'dart:math';

import 'package:pilipala/models/offline_playlist.dart';

/// Session-only ordering; history records successfully opened media only.
class OfflinePlaybackQueue {
  OfflinePlaybackQueue({
    required this.length,
    required int startIndex,
    required this.mode,
    Random? random,
  }) : _random = random ?? Random() {
    if (length <= 0 || startIndex < 0 || startIndex >= length) {
      throw ArgumentError('Invalid offline queue length or start index');
    }
    _history.add(startIndex);
    if (mode == OfflinePlayMode.shuffle) {
      _remaining.addAll(List.generate(length, (index) => index)
        ..remove(startIndex)
        ..shuffle(_random));
    }
  }

  int length;
  int? _priorityNext;
  OfflinePlayMode mode;
  final Random _random;
  final List<int> _remaining = [];
  final List<int> _history = [];
  int _cursor = 0;
  List<int>? _manualOrder;
  int _manualPosition = 0;

  int get current => _history[_cursor];

  /// Mode changes keep the playing item and actual backward history intact.
  void changeMode(OfflinePlayMode value) {
    if (mode == value) return;
    _manualOrder = null;
    mode = value;
    _history.removeRange(_cursor + 1, _history.length);
    _remaining.clear();
    if (value == OfflinePlayMode.shuffle) {
      _remaining.addAll(List.generate(length, (i) => i)
        ..removeWhere((i) => i == current || i == _priorityNext)
        ..shuffle(_random));
    }
  }

  /// Reroll pending items, or prepare a fresh round when the tail is exhausted.
  /// An explicitly pinned next item stays pinned; real history never changes.
  bool reshuffleUpcoming() {
    if (mode != OfflinePlayMode.shuffle) return false;
    final manual = _manualOrder;
    final pending = manual != null
        ? manual.skip(_manualPosition + 1).toList()
        : (<int>{..._history.skip(_cursor + 1), ..._remaining.reversed}
              ..remove(_priorityNext))
            .toList();
    if (pending.length < 2) {
      // Clicking/dragging to the tail must not make reroll permanently unavailable.
      final fresh = List.generate(length, (index) => index)
        ..removeWhere((index) => index == current || index == _priorityNext);
      if (fresh.length < 2) return false;
      fresh.shuffle(_random);
      _manualOrder = [
        current,
        if (_priorityNext != null) _priorityNext!,
        ...fresh
      ];
      _manualPosition = 0;
      _remaining.clear();
      _priorityNext = null;
      return true;
    }
    final before = pending.toList().reversed.toList();
    final shuffled = [...before]..shuffle(_random);
    if (shuffled.last == current) {
      final first = shuffled.first;
      shuffled[0] = current;
      shuffled[shuffled.length - 1] = first;
    }
    // A deliberate reroll should visibly change an order when possible.
    if (List.generate(before.length, (i) => before[i] == shuffled[i])
        .every((same) => same)) {
      final movable = <int>[];
      for (var i = 0; i < shuffled.length && movable.length < 2; i++) {
        if (shuffled[i] != current) movable.add(i);
      }
      if (movable.length < 2) return false;
      final first = shuffled[movable[0]];
      shuffled[movable[0]] = shuffled[movable[1]];
      shuffled[movable[1]] = first;
    }
    if (manual != null) {
      manual.replaceRange(
          _manualPosition + 1, manual.length, shuffled.reversed);
    } else {
      _history.removeRange(_cursor + 1, _history.length);
      _remaining
        ..clear()
        ..addAll(shuffled);
    }
    return true;
  }

  /// Playback history followed by the actual next choices, not storage order.
  /// Preparing a shuffle round here makes the preview and peekNext agree.
  ({List<int> indices, int currentPosition}) get playOrder {
    final manual = _manualOrder;
    if (manual != null)
      return (
        indices: List.unmodifiable(manual),
        currentPosition: _manualPosition
      );
    final past = _history.take(_cursor + 1).toList();
    final future = <int>[];
    if (mode == OfflinePlayMode.singleRepeat) {
      return (indices: List.unmodifiable(past), currentPosition: _cursor);
    }
    if (_priorityNext != null) {
      future.add(_priorityNext!);
    } else {
      future.addAll(_history.skip(_cursor + 1));
    }
    if (mode == OfflinePlayMode.shuffle) {
      if (_remaining.isEmpty && future.isEmpty) _refill();
      future.addAll(_remaining.reversed.where((i) => i != _priorityNext));
    } else {
      final last = future.isEmpty ? current : future.last;
      future.addAll(List.generate(length - last - 1, (i) => last + i + 1));
      if (mode == OfflinePlayMode.listRepeat) {
        future.addAll(List.generate(last + 1, (i) => i));
      }
    }
    return (
      indices: List.unmodifiable([...past, ...future]),
      currentPosition: _cursor
    );
  }

  void playNext(int index) {
    if (index < 0 || index >= length) {
      throw RangeError.range(index, 0, length - 1);
    }
    final manual = _manualOrder;
    if (manual != null) {
      final position = manual.indexOf(index);
      if (position >= 0) {
        manual.removeAt(position);
        if (position <= _manualPosition) _manualPosition--;
      }
      manual.insert(_manualPosition + 1, index);
      return;
    }
    _priorityNext = index;
  }

  /// Reorder presentation and next choices without rewriting actual playback history.
  void setPlayOrder(List<int> indices, int currentPosition) {
    final counts = <int, int>{};
    for (final index in playOrder.indices) {
      counts[index] = (counts[index] ?? 0) + 1;
    }
    for (final index in indices) {
      counts[index] = (counts[index] ?? 0) - 1;
    }
    if (counts.values.any((count) => count != 0) ||
        currentPosition < 0 ||
        currentPosition >= indices.length ||
        indices[currentPosition] != current) {
      throw ArgumentError(
          'Order must preserve queued occurrences and current video');
    }
    _manualOrder = List.of(indices);
    _manualPosition = currentPosition;
    _remaining.clear();
    _priorityNext = null;
  }

  void select(int index) {
    if (index < 0 || index >= length) {
      throw RangeError.range(index, 0, length - 1);
    }
    if (index == current) return;
    // Clicks record real playback history, but must not add rows to the shuffle list.
    if (mode == OfflinePlayMode.shuffle && _manualOrder == null) {
      final displayed = playOrder;
      _manualOrder = List.of(displayed.indices);
      _manualPosition = displayed.currentPosition;
      _remaining.clear();
    }
    _history.removeRange(_cursor + 1, _history.length);
    final manual = _manualOrder;
    if (manual != null) {
      final next = manual.indexOf(index, _manualPosition + 1);
      _manualPosition = next >= 0 ? next : manual.indexOf(index);
      if (_manualPosition < 0) _manualOrder = null;
    }
    _history.add(index);
    _cursor++;
    _remaining.remove(index);
    if (_priorityNext == index) _priorityNext = null;
  }

  /// Maps old indexes to a reordered subset without discarding playback history.
  void remap(List<int> oldIndexes) {
    final mapping = <int, int>{
      for (var i = 0; i < oldIndexes.length; i++) oldIndexes[i]: i
    };
    if (mapping.length != oldIndexes.length ||
        !mapping.containsKey(current) ||
        oldIndexes.any((i) => i < 0 || i >= length)) {
      throw ArgumentError(
          'Queue edit must retain the current item and unique valid indexes');
    }
    final before = _history.take(_cursor + 1).where(mapping.containsKey).length;
    final history =
        _history.where(mapping.containsKey).map((i) => mapping[i]!).toList();
    final remaining =
        _remaining.where(mapping.containsKey).map((i) => mapping[i]!).toList();
    _history
      ..clear()
      ..addAll(history);
    _remaining
      ..clear()
      ..addAll(remaining);
    _cursor = before - 1;
    _priorityNext = mapping[_priorityNext];
    final manual = _manualOrder;
    if (manual != null) {
      _manualPosition =
          manual.take(_manualPosition + 1).where(mapping.containsKey).length -
              1;
      _manualOrder =
          manual.where(mapping.containsKey).map((i) => mapping[i]!).toList();
    }
    length = oldIndexes.length;
  }

  int? peekNext({bool automatic = false}) {
    if (automatic && mode == OfflinePlayMode.singleRepeat) return current;
    final manual = _manualOrder;
    if (manual != null) {
      if (_manualPosition + 1 < manual.length)
        return manual[_manualPosition + 1];
      if (mode == OfflinePlayMode.listRepeat) return manual.first;
      if (mode != OfflinePlayMode.shuffle) return null;
      if (_remaining.isEmpty) _refill();
      return _remaining.last;
    }
    if (_priorityNext != null) return _priorityNext;
    if (_cursor + 1 < _history.length) return _history[_cursor + 1];
    if (mode == OfflinePlayMode.shuffle) {
      if (_remaining.isEmpty) _refill();
      return _remaining.last;
    }
    if (current + 1 < length) return current + 1;
    return mode == OfflinePlayMode.listRepeat ? 0 : null;
  }

  int? peekPrevious() {
    if (_cursor > 0) return _history[_cursor - 1];
    if (mode == OfflinePlayMode.shuffle) return null;
    if (current > 0) return current - 1;
    return mode == OfflinePlayMode.listRepeat ? length - 1 : null;
  }

  void commitNext({bool automatic = false}) {
    final target = peekNext(automatic: automatic);
    if (target == null || (automatic && mode == OfflinePlayMode.singleRepeat)) {
      return;
    }
    final manual = _manualOrder;
    if (manual != null) {
      if (_manualPosition + 1 < manual.length) {
        _manualPosition++;
      } else if (mode == OfflinePlayMode.listRepeat) {
        _manualPosition = 0;
      } else {
        // A new shuffle round displays its own entries, not accumulated replay history.
        if (mode == OfflinePlayMode.shuffle) {
          _manualOrder = _remaining.reversed.toList();
          _manualPosition = 0;
          _remaining.clear();
        } else {
          _manualOrder = null;
        }
      }
      _history.removeRange(_cursor + 1, _history.length);
      _history.add(target);
      _cursor++;
      return;
    }
    if (_priorityNext != null) {
      select(target);
      return;
    }
    if (_cursor + 1 < _history.length) {
      _cursor++;
      return;
    }
    if (mode == OfflinePlayMode.shuffle) _remaining.removeLast();
    _history.add(target);
    _cursor++;
  }

  void commitPrevious() {
    final target = peekPrevious();
    if (target == null) return;
    if (_cursor > 0) {
      _cursor--;
    } else {
      _history.insert(0, target);
    }
    final manual = _manualOrder;
    if (manual != null) {
      final previous = manual.lastIndexOf(target, _manualPosition - 1);
      _manualPosition = previous >= 0 ? previous : manual.indexOf(target);
      if (_manualPosition < 0) _manualOrder = null;
    }
  }

  void _refill() {
    _remaining
        .addAll(List.generate(length, (index) => index)..shuffle(_random));
    // Avoid an immediate repeat at a round boundary when another item exists.
    if (length > 1 && _remaining.last == current) {
      final first = _remaining.first;
      _remaining[0] = _remaining.last;
      _remaining[length - 1] = first;
    }
  }
}
