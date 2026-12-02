import 'dart:async';
import 'package:flutter_test/flutter_test.dart';
import 'package:pilipala/services/desktop_player_volume.dart';

void main() {
  test('saved mute remembers audible level across recreation', () async {
    Object? stored;
    final state =
        DesktopPlayerVolume(read: () => stored, save: (v) async => stored = v);
    state.load();
    expect(state.volume, 100);
    Future<void> apply(double _) async {}
    await state.change(apply, value: 35);
    await state.change(apply, toggle: true);
    final restored =
        DesktopPlayerVolume(read: () => stored, save: (v) async => stored = v)
          ..load();
    expect(restored.volume, 0);
    await restored.change(apply, toggle: true);
    expect(restored.volume, 35);
  });
  test('mixed operations serialize and retry after failure', () async {
    final state = DesktopPlayerVolume(read: () => null, save: (_) async {});
    final gate = Completer<void>();
    final writes = <double>[];
    Future<void> apply(double v) async {
      writes.add(v);
      if (writes.length == 1) await gate.future;
    }

    final first = state.change(apply, value: 40);
    final second = state.change(apply, delta: -5);
    gate.complete();
    await Future.wait([first, second]);
    expect(writes, [40, 35]);
    await expectLater(
        state.change((_) async => throw StateError('native'), value: 20),
        throwsStateError);
    expect(state.volume, 35);
    await state.change(apply, delta: 100);
    expect(state.volume, 100);
  });
  test('invalid persisted data is rejected', () {
    final state = DesktopPlayerVolume(
        read: () => {'volume': -1, 'audible': 50}, save: (_) async {});
    expect(state.load, throwsFormatException);
  });
}
