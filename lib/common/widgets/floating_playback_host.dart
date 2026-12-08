import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:media_kit_video/media_kit_video.dart';
import 'package:pilipala/plugin/pl_player/index.dart';
import 'package:pilipala/services/playback_session.dart';
import 'package:pilipala/utils/storage.dart';
import 'playback_exit_setting.dart';

/// App-owned presentation of the existing player; never initializes a source.
class FloatingPlaybackHost extends StatefulWidget {
  const FloatingPlaybackHost({super.key, required this.child});
  final Widget child;
  @override
  State<FloatingPlaybackHost> createState() => _FloatingPlaybackHostState();
}

class _FloatingPlaybackHostState extends State<FloatingPlaybackHost>
    with WidgetsBindingObserver {
  Offset? _position;
  Offset? _dragPointerStart;
  Offset? _dragWindowStart;
  OverlayEntry? _entry;
  late final Worker _changes;
  bool _scheduled = false;
  bool _menuOpen = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    final session = PlaybackSession.instance;
    _changes = everAll([session.active, session.detached, session.mode],
        (_) => _scheduleOverlay());
    _scheduleOverlay();
  }

  void _scheduleOverlay() {
    if (_scheduled) return;
    _scheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _scheduled = false;
      if (!mounted) return;
      final session = PlaybackSession.instance;
      if (session.active.value == null || !session.detached.value) {
        _removeOverlay();
      } else if (_entry == null) {
        final overlay = Get.key.currentState?.overlay;
        if (overlay != null) {
          _entry = OverlayEntry(builder: _buildFloating);
          overlay.insert(_entry!);
        }
      } else {
        _entry!.markNeedsBuild();
      }
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  void _removeOverlay() {
    _entry?.remove();
    _entry?.dispose();
    _entry = null;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final session = PlaybackSession.instance;
    if (state == AppLifecycleState.paused &&
        session.detached.value &&
        GStrorage.setting
                .get(SettingBoxKey.enableBackgroundPlay, defaultValue: false) !=
            true) {
      session.active.value?.player.pause();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _changes.dispose();
    _removeOverlay();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;

  Widget _buildFloating(BuildContext context) => Stack(children: [
        Obx(() {
          final session = PlaybackSession.instance;
          final lease = session.active.value;
          if (lease == null || !session.detached.value || _menuOpen) {
            return const SizedBox.shrink();
          }
          final audio = session.mode.value == PlaybackExitMode.audio;
          return Positioned.fill(
              child: LayoutBuilder(builder: (context, bounds) {
            final width = math.min(audio ? 440.0 : 300.0, bounds.maxWidth - 24);
            final height =
                audio ? (lease.isLive ? 60.0 : 96.0) : width * 9 / 16 + 52;
            final inset = MediaQuery.paddingOf(context);
            final minTop = inset.top + 8;
            final maxTop =
                math.max(minTop, bounds.maxHeight - height - inset.bottom - 8);
            final left = (_position?.dx ?? bounds.maxWidth - width - 12)
                .clamp(12.0, math.max(12.0, bounds.maxWidth - width - 12));
            final top = (_position?.dy ?? maxTop - 72).clamp(minTop, maxTop);
            return Stack(children: [
              Positioned(
                left: left.toDouble(),
                top: top.toDouble(),
                width: width,
                child: GestureDetector(
                  key: const ValueKey('floating-playback-drag'),
                  onPanStart: (details) {
                    _dragPointerStart = details.globalPosition;
                    _dragWindowStart = Offset(left.toDouble(), top.toDouble());
                  },
                  onPanUpdate: (details) {
                    if (_dragPointerStart == null || _dragWindowStart == null) {
                      return;
                    }
                    // Absolute displacement preserves all pointer events even
                    // when several arrive before the next rendered frame.
                    _position = _dragWindowStart! +
                        (details.globalPosition - _dragPointerStart!);
                    _entry?.markNeedsBuild();
                  },
                  onPanEnd: (_) {
                    _dragPointerStart = null;
                    _dragWindowStart = null;
                  },
                  onPanCancel: () {
                    _dragPointerStart = null;
                    _dragWindowStart = null;
                  },
                  child: Material(
                    elevation: 3,
                    color: Theme.of(context).colorScheme.surface,
                    surfaceTintColor: Colors.transparent,
                    shadowColor: Theme.of(context)
                        .colorScheme
                        .shadow
                        .withValues(alpha: .18),
                    textStyle: Theme.of(context).textTheme.bodyMedium,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                      side: BorderSide(
                          color: Theme.of(context)
                              .colorScheme
                              .outlineVariant
                              .withValues(alpha: .5)),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                      if (!audio && lease.player.videoController != null)
                        AspectRatio(
                            aspectRatio: 16 / 9,
                            child: GestureDetector(
                              behavior: HitTestBehavior.opaque,
                              onTap: session.restore,
                              child: Video(
                                key: ObjectKey(lease.player),
                                controller: lease.player.videoController!,
                                controls: NoVideoControls,
                                pauseUponEnteringBackgroundMode: false,
                                fit: BoxFit.contain,
                              ),
                            )),
                      // Keep return taps separate from controls. The ancestor
                      // pan recognizer cancels these taps once dragging starts.
                      Row(children: [
                        Expanded(
                          child: Tooltip(
                            message: '返回播放页',
                            child: InkWell(
                              key: const ValueKey('floating-playback-open'),
                              onTap: session.restore,
                              child: SizedBox(
                                height: 48,
                                child: Row(children: [
                                  SizedBox(
                                      width: 48,
                                      child: Icon(
                                        audio
                                            ? Icons.headphones
                                            : Icons.open_in_full,
                                        size: 20,
                                      )),
                                  Expanded(
                                      child: Obx(() => Text(lease.title(),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis))),
                                  const SizedBox(width: 8),
                                ]),
                              ),
                            ),
                          ),
                        ),
                        Obx(() => IconButton(
                              tooltip: lease.player.playerStatus.status.value ==
                                      PlayerStatus.playing
                                  ? '暂停'
                                  : '继续播放',
                              onPressed: () {
                                if (lease.player.playerStatus.status.value ==
                                    PlayerStatus.playing) {
                                  lease.player.pause();
                                } else {
                                  lease.player.play();
                                }
                              },
                              icon: Icon(
                                  lease.player.playerStatus.status.value ==
                                          PlayerStatus.playing
                                      ? Icons.pause
                                      : Icons.play_arrow),
                            )),
                        IconButton(
                          tooltip: '播放设置',
                          icon: const Icon(Icons.more_vert),
                          onPressed: () async {
                            _menuOpen = true;
                            _entry?.markNeedsBuild();
                            try {
                              await showModalBottomSheet<void>(
                                context: Get.overlayContext!,
                                builder: (sheetContext) => SafeArea(
                                    child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    const PlaybackExitSetting(),
                                  ],
                                )),
                              );
                            } finally {
                              _menuOpen = false;
                              if (mounted) _scheduleOverlay();
                            }
                          },
                        ),
                        IconButton(
                          tooltip: '关闭播放',
                          onPressed: session.close,
                          icon: const Icon(Icons.close),
                        ),
                      ]),
                      if (audio && !lease.isLive)
                        Obx(() {
                          final duration = lease.player.durationSeconds.value;
                          final position = lease.player.positionSeconds.value;
                          return SizedBox(
                              height: 32,
                              child: Slider(
                                max: math.max(1, duration).toDouble(),
                                value: position
                                    .clamp(0, math.max(1, duration))
                                    .toDouble(),
                                onChanged: duration <= 0
                                    ? null
                                    : (value) => lease.player.seekTo(
                                        Duration(seconds: value.round()),
                                        type: 'slider'),
                              ));
                        }),
                    ]),
                  ),
                ),
              )
            ]);
          }));
        }),
      ]);
}
