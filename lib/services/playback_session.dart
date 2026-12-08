import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';
import 'package:pilipala/plugin/pl_player/index.dart';
import 'package:pilipala/utils/storage.dart';

enum PlaybackExitMode {
  stop('停止播放'),
  video('视频小窗'),
  audio('音频播放条');

  const PlaybackExitMode(this.label);
  final String label;
  static PlaybackExitMode parse(dynamic value) =>
      values.firstWhere((mode) => mode.name == value, orElse: () => stop);
}

/// The session owns these callbacks, not the disposed detail-page State.
class PlaybackLease {
  PlaybackLease(
      {required this.id,
      required this.player,
      required this.title,
      required this.resume,
      required this.release,
      this.completed,
      this.skip,
      this.canSkip,
      this.isLive = false});
  final String id;
  final PlPlayerController player;
  final String Function() title;
  final VoidCallback resume;
  final VoidCallback release;
  final Future<void> Function()? completed;
  final Future<void> Function(int offset)? skip;
  final bool Function(int offset)? canSkip;
  final bool isLive;
}

/// One playback owner shared by pages and the app-level floating surface.
class PlaybackSession {
  PlaybackSession._();
  static final instance = PlaybackSession._();
  static const modeKey = 'playbackExitMode.v1';
  final active = Rxn<PlaybackLease>();
  final detached = false.obs;
  final saving = false.obs;
  late final mode = PlaybackExitMode.parse(GStrorage.setting.get(modeKey)).obs;
  PlaybackLease? _advancing;
  final skipping = false.obs;
  PlaybackLease? _skippingLease;

  Future<void> skip(int offset) async {
    final lease = active.value;
    if (lease == null ||
        skipping.value ||
        lease.skip == null ||
        lease.canSkip?.call(offset) != true) return;
    _skippingLease = lease;
    skipping.value = true;
    try {
      await lease.skip!(offset);
    } catch (_) {
      if (identical(active.value, lease)) {
        SmartDialog.showToast('切换视频失败，请重试');
      }
    } finally {
      if (identical(_skippingLease, lease)) {
        _skippingLease = null;
        skipping.value = false;
      }
    }
  }

  bool owns(String id) => active.value?.id == id;

  Future<void> setMode(PlaybackExitMode value) async {
    if (saving.value) return;
    saving.value = true;
    try {
      await GStrorage.setting.put(modeKey, value.name);
      mode.value = value;
      if (value == PlaybackExitMode.stop && detached.value) await close();
    } catch (_) {
      SmartDialog.showToast('退出播放方式保存失败，请重试');
    } finally {
      saving.value = false;
    }
  }

  void attach(PlaybackLease lease) {
    final previous = active.value;
    if (previous?.id == lease.id) {
      detached.value = false;
      return;
    }
    previous?.player.removeStatusLister(_statusChanged);
    // A new page with autoplay disabled must not keep the old source audible.
    if (previous != null) unawaited(previous.player.pause());
    previous?.release();
    _skippingLease = null;
    skipping.value = false;
    active.value = lease;
    detached.value = false;
    lease.player.addStatusLister(_statusChanged);
  }

  void _statusChanged(PlayerStatus status) {
    final lease = active.value;
    if (status != PlayerStatus.completed || identical(_advancing, lease))
      return;
    if (lease?.completed == null) return;
    _advancing = lease;
    Future.sync(lease!.completed!).catchError((Object _) {
      if (identical(active.value, lease)) {
        SmartDialog.showToast('自动续播失败，请返回播放页重试');
      }
    }).whenComplete(() {
      if (identical(_advancing, lease)) _advancing = null;
    });
  }

  void leave(String id) {
    // Route disposal can happen while the widget tree is locked.
    scheduleMicrotask(() {
      if (!owns(id)) return;
      final player = active.value!.player;
      if (mode.value == PlaybackExitMode.stop ||
          player.videoController == null) {
        unawaited(close());
      } else {
        detached.value = true;
      }
    });
  }

  void restore() {
    final lease = active.value;
    if (lease == null || !detached.value) return;
    detached.value = false;
    try {
      lease.resume();
    } catch (_) {
      detached.value = true;
      SmartDialog.showToast('无法返回播放页，请重试');
    }
  }

  Future<void> close() async {
    final lease = active.value;
    if (lease == null) return;
    active.value = null;
    detached.value = false;
    lease.player.removeStatusLister(_statusChanged);
    lease.release();
    await lease.player.dispose(type: 'all');
  }
}
