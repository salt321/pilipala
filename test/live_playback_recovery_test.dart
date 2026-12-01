import 'dart:async';
import 'package:flutter_test/flutter_test.dart';
import 'package:pilipala/pages/live_room/live_playback_recovery.dart';

void main() {
  testWidgets('重复打开地址但没有播放进度仍在第五次后停止', (tester) async {
    var calls = 0;
    var retryable = false;
    final recovery = LivePlaybackRecovery(
        reconnect: () async {
          calls++;
          return LiveReconnectResult.opened;
        },
        onState: (_, retry) => retryable = retry);
    for (var attempt = 0; attempt < 6; attempt++) {
      for (var second = 0; second < 20; second++) {
        recovery.observe(progressed: false, paused: false);
      }
      await tester.pump(const Duration(seconds: 2));
    }
    expect(calls, 5);
    expect(retryable, true);
    for (var second = 0; second < 5; second++) {
      recovery.observe(progressed: true, paused: false);
    }
    expect(retryable, false);
    expect(recovery.attempts, 0);
    recovery.dispose();
  });
  testWidgets('重连最多五次，失败后允许手动启动新一轮', (tester) async {
    var calls = 0;
    var retryable = false;
    final recovery = LivePlaybackRecovery(
        reconnect: () async {
          calls++;
          return LiveReconnectResult.failed;
        },
        onState: (_, retry) => retryable = retry);
    recovery.observe(progressed: false, paused: false, failed: true);
    for (var i = 0; i < 7; i++) {
      await tester.pump(const Duration(seconds: 2));
    }
    expect(calls, 5);
    expect(retryable, true);
    recovery.retry();
    await tester.pump(const Duration(seconds: 2));
    expect(calls, 6);
    recovery.dispose();
  });

  testWidgets('暂停不重连，打开地址不清零，持续播放后才恢复', (tester) async {
    var calls = 0;
    var message = '';
    final recovery = LivePlaybackRecovery(
        reconnect: () async {
          calls++;
          return LiveReconnectResult.opened;
        },
        onState: (value, _) => message = value);
    for (var i = 0; i < 30; i++) {
      recovery.observe(progressed: false, paused: true);
    }
    await tester.pump(const Duration(seconds: 2));
    expect(calls, 0);
    for (var i = 0; i < 20; i++) {
      recovery.observe(progressed: false, paused: false);
    }
    await tester.pump(const Duration(seconds: 2));
    expect(calls, 1);
    expect(recovery.attempts, 1);
    expect(message, contains('等待画面恢复'));
    for (var i = 0; i < 5; i++) {
      recovery.observe(progressed: true, paused: false);
    }
    expect(recovery.attempts, 0);
    expect(message, isEmpty);
    recovery.dispose();
  });

  testWidgets('主播下播停止重连，关闭后忽略正在进行的请求结果', (tester) async {
    var calls = 0;
    var message = '';
    final recovery = LivePlaybackRecovery(
        reconnect: () async {
          calls++;
          return LiveReconnectResult.ended;
        },
        onState: (value, _) => message = value);
    recovery.retry();
    await tester.pump(const Duration(seconds: 2));
    expect(message, '主播已下播');
    for (var i = 0; i < 30; i++) {
      recovery.observe(progressed: false, paused: false, failed: true);
    }
    await tester.pump(const Duration(seconds: 10));
    expect(calls, 1);
    recovery.dispose();
    final pending = Completer<LiveReconnectResult>();
    var updates = 0;
    final closing = LivePlaybackRecovery(
        reconnect: () => pending.future, onState: (_, __) => updates++);
    closing.retry();
    await tester.pump(const Duration(seconds: 2));
    closing.dispose();
    final before = updates;
    pending.complete(LiveReconnectResult.failed);
    await tester.pump(const Duration(seconds: 30));
    expect(updates, before);
  });
}
