import 'dart:async';

enum LiveReconnectResult { opened, failed, ended }

/// 仅管理直播恢复状态；opened 不代表已恢复，必须收到持续播放进度。
class LivePlaybackRecovery {
  LivePlaybackRecovery({required this.reconnect, required this.onState});
  final Future<LiveReconnectResult> Function() reconnect;
  final void Function(String message, bool retryable) onState;
  static const maxAttempts = 5;
  int attempts = 0;
  int _stalledTicks = 0;
  int _healthyTicks = 0;
  bool _closed = false;
  bool _running = false;
  bool _stopped = false;
  bool recovering = false;
  Timer? _timer;

  void observe(
      {required bool progressed, required bool paused, bool failed = false}) {
    if (_closed || _running || _timer != null) return;
    if (progressed) {
      _stalledTicks = 0;
      _healthyTicks++;
      if (_healthyTicks >= 5) {
        attempts = 0;
        _stopped = false;
        recovering = false;
        onState('', false);
      }
      return;
    }
    if (_stopped) return;
    _healthyTicks = 0;
    if (paused && !failed) {
      _stalledTicks = 0;
      if (recovering) {
        recovering = false;
        onState('', false);
      }
      return;
    }
    if (failed || ++_stalledTicks >= 20) _schedule();
  }

  void _schedule() {
    if (_closed || _running || _timer != null || _stopped) return;
    recovering = true;
    _stalledTicks = 0;
    if (attempts >= maxAttempts) {
      _stopped = true;
      onState('直播重连失败，已重试 5 次', true);
      return;
    }
    onState('直播连接中断，准备重连 ${attempts + 1}/$maxAttempts', false);
    _timer = Timer(const Duration(seconds: 2), () {
      _timer = null;
      _attempt();
    });
  }

  Future<void> _attempt() async {
    if (_closed || _running) return;
    _running = true;
    attempts++;
    onState('正在重新连接直播 $attempts/$maxAttempts', false);
    LiveReconnectResult result;
    try {
      result = await reconnect();
    } catch (_) {
      result = LiveReconnectResult.failed;
    }
    _running = false;
    if (_closed) return;
    _healthyTicks = 0;
    _stalledTicks = 0;
    if (result == LiveReconnectResult.ended) {
      _stopped = true;
      onState('主播已下播', true);
    } else if (result == LiveReconnectResult.failed) {
      _schedule();
    } else {
      onState('已重新打开直播，等待画面恢复 $attempts/$maxAttempts', false);
    }
  }

  void retry() {
    if (_closed || _running) return;
    _timer?.cancel();
    _timer = null;
    attempts = 0;
    _stopped = false;
    _healthyTicks = 0;
    _schedule();
  }

  void dispose() {
    _closed = true;
    _timer?.cancel();
    _timer = null;
  }
}
