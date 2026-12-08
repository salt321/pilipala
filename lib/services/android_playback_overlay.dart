import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';
import 'package:pilipala/services/playback_session.dart';
import 'package:pilipala/utils/storage.dart';

/// Native windows display state; the existing session remains the sole player.
class AndroidPlaybackOverlay {
  AndroidPlaybackOverlay._();
  static final instance = AndroidPlaybackOverlay._();
  static const _channel = MethodChannel('pilipala/system_playback');
  static const _key = 'androidSystemPlaybackBar.v1';
  static bool get supported =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;
  late final enabled =
      (GStrorage.setting.get(_key, defaultValue: false) == true).obs;
  Timer? _timer;
  bool _background = false;
  bool _sending = false;
  bool _started = false;
  String? _dismissedSession;
  final saving = false.obs;
  Map<String, Object?> appearance = {};
  Future<void> Function()? showSettings;

  bool get keepsAudio =>
      supported &&
      enabled.value &&
      PlaybackSession.instance.mode.value == PlaybackExitMode.audio;

  void start() {
    if (!supported || _started) return;
    _started = true;
    _channel.setMethodCallHandler(_handleAction);
  }

  Future<void> setEnabled(bool value) async {
    if (!supported || saving.value) return;
    saving.value = true;
    try {
      if (value && await _channel.invokeMethod<bool>('permission') != true) {
        await _channel.invokeMethod<void>('requestPermission');
        SmartDialog.showToast('授权后返回，再开启系统悬浮播放条');
        return;
      }
      await GStrorage.setting.put(_key, value);
      enabled.value = value;
      setBackground(_background);
      await _sync();
    } catch (_) {
      SmartDialog.showToast('系统悬浮播放条设置失败，请检查权限后重试');
    } finally {
      saving.value = false;
    }
  }

  void setBackground(bool value) {
    if (!supported) return;
    _background = value;
    if (!value) _dismissedSession = null;
    _timer?.cancel();
    _timer = null;
    if (value && keepsAudio) {
      // Bounded low-frequency updates also pick up title/queue changes.
      _timer =
          Timer.periodic(const Duration(milliseconds: 500), (_) => _sync());
    }
    unawaited(_sync());
  }

  Future<void> _sync() async {
    if (!supported || _sending) return;
    _sending = true;
    try {
      final session = PlaybackSession.instance;
      final lease = session.active.value;
      // Background presentation does not require disposing the playback route.
      final visible = _background &&
          keepsAudio &&
          lease != null &&
          _dismissedSession != lease.id;
      await _channel.invokeMethod<void>('update', {
        'visible': visible,
        if (visible) ...{
          'id': lease.id,
          'appearance': appearance,
          'title': lease.title(),
          'live': lease.isLive,
          'position': lease.player.positionSeconds.value,
          'duration': lease.player.durationSeconds.value,
          'playing': lease.player.playerStatus.playing,
          'previous':
              !session.skipping.value && lease.canSkip?.call(-1) == true,
          'next': !session.skipping.value && lease.canSkip?.call(1) == true,
        },
      });
    } catch (_) {
      _timer?.cancel();
      _timer = null;
      SmartDialog.showToast('系统悬浮播放条不可用，请检查悬浮窗权限');
    } finally {
      _sending = false;
    }
  }

  Future<void> _handleAction(MethodCall call) async {
    final session = PlaybackSession.instance;
    final lease = session.active.value;
    if (lease == null) return;
    final args = call.arguments;
    if (args is Map && args['id'] != lease.id) {
      throw PlatformException(code: 'stale_session', message: '播放会话已更换');
    }
    try {
      switch (call.method) {
        case 'previous':
          await session.skip(-1);
        case 'next':
          await session.skip(1);
        case 'toggle':
          if (lease.player.playerStatus.playing) {
            await lease.player.pause();
          } else {
            await lease.player.play();
          }
        case 'close':
          if (session.detached.value) {
            await session.close();
          } else {
            // The still-mounted page owns this player; do not dispose it.
            _dismissedSession = lease.id;
            await lease.player.pause();
          }
        case 'restore':
          session.restore();
        case 'settings':
          await showSettings?.call();
        case 'seek':
          final value = args is Map ? args['value'] : null;
          if (lease.isLive ||
              value is! num ||
              !value.isFinite ||
              value < 0 ||
              value > lease.player.durationSeconds.value) {
            throw PlatformException(code: 'invalid_seek', message: '播放位置无效');
          }
          await lease.player
              .seekTo(Duration(seconds: value.round()), type: 'slider');
        default:
          throw MissingPluginException('Unknown overlay action');
      }
      await _sync();
    } catch (_) {
      SmartDialog.showToast('悬浮播放操作失败，请返回播放页重试');
      rethrow;
    }
  }

  void dispose() {
    if (!supported) return;
    _timer?.cancel();
    _timer = null;
    _background = false;
    _dismissedSession = null;
    _started = false;
    showSettings = null;
    _channel.setMethodCallHandler(null);
    unawaited(_sync());
  }
}
