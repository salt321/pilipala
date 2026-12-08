import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:media_kit_video/media_kit_video.dart';
import 'package:pilipala/services/playback_session.dart';
import 'package:pilipala/services/android_playback_overlay.dart';
import 'package:pilipala/utils/storage.dart';
import 'playback_exit_setting.dart';
import 'overflow_scrolling_title.dart';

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
  double _videoWidth = 300;
  double _gestureWidth = 300;
  int _gesturePointers = 0;
  double _gestureScale = 1;
  OverlayEntry? _entry;
  late final Worker _changes;
  bool _scheduled = false;
  bool _menuOpen = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    AndroidPlaybackOverlay.instance.start();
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
    final systemOverlay = AndroidPlaybackOverlay.instance;
    if (state == AppLifecycleState.paused) systemOverlay.setBackground(true);
    if (state == AppLifecycleState.resumed) systemOverlay.setBackground(false);
    final session = PlaybackSession.instance;
    if (state == AppLifecycleState.paused &&
        session.detached.value &&
        !systemOverlay.keepsAudio &&
        GStrorage.setting
                .get(SettingBoxKey.enableBackgroundPlay, defaultValue: false) !=
            true) {
      session.active.value?.player.pause();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    AndroidPlaybackOverlay.instance.dispose();
    _changes.dispose();
    _removeOverlay();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;

  Widget _buildTransport(PlaybackLease lease, {bool overVideo = false}) {
    final session = PlaybackSession.instance;
    return Obx(() {
      final busy = session.skipping.value;
      final previous = !busy && lease.canSkip?.call(-1) == true;
      final next = !busy && lease.canSkip?.call(1) == true;
      final playing = lease.player.playerStatus.playing;
      return SizedBox(
          width: 144,
          height: 48,
          child: Row(children: [
            IconButton(
                tooltip: '上一首',
                color: overVideo ? Colors.white : null,
                disabledColor: overVideo ? Colors.white38 : null,
                onPressed: previous ? () => session.skip(-1) : null,
                icon: const Icon(Icons.skip_previous)),
            IconButton(
                tooltip: playing ? '暂停' : '继续播放',
                color: overVideo ? Colors.white : null,
                onPressed: () =>
                    playing ? lease.player.pause() : lease.player.play(),
                icon: Icon(playing ? Icons.pause : Icons.play_arrow)),
            IconButton(
                tooltip: '下一首',
                color: overVideo ? Colors.white : null,
                disabledColor: overVideo ? Colors.white38 : null,
                onPressed: next ? () => session.skip(1) : null,
                icon: const Icon(Icons.skip_next)),
          ]));
    });
  }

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
            final inset = MediaQuery.paddingOf(context);
            final maxWidth = math.max(
                1.0,
                math.min(
                    bounds.maxWidth - 24,
                    (bounds.maxHeight - inset.top - inset.bottom - 16 - 48) *
                        16 /
                        9));
            final minWidth = math.min(200.0, maxWidth);
            final width = audio
                ? math.min(440.0, bounds.maxWidth - 24)
                : _videoWidth.clamp(minWidth, maxWidth).toDouble();
            final height =
                audio ? (lease.isLive ? 60.0 : 96.0) : width * 9 / 16 + 48;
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
                  onScaleStart: (details) {
                    _dragPointerStart = details.focalPoint;
                    _dragWindowStart = Offset(left.toDouble(), top.toDouble());
                    _gestureWidth = width;
                    _gestureScale = 1;
                    _gesturePointers = details.pointerCount;
                  },
                  onScaleUpdate: (details) {
                    if (_dragPointerStart == null || _dragWindowStart == null) {
                      return;
                    }
                    // Rebase when fingers join/leave so the focal point cannot
                    // jump the window. Absolute movement retains intra-frame events.
                    if (_gesturePointers != details.pointerCount) {
                      _dragWindowStart =
                          _position ?? Offset(left.toDouble(), top.toDouble());
                      _dragPointerStart = details.focalPoint;
                      _gestureWidth = audio
                          ? width
                          : _videoWidth.clamp(minWidth, maxWidth).toDouble();
                      _gestureScale = details.scale;
                      _gesturePointers = details.pointerCount;
                    }
                    final ratio =
                        !audio && details.pointerCount >= 2 && _gestureScale > 0
                            ? details.scale / _gestureScale
                            : 1.0;
                    final nextWidth = (_gestureWidth * ratio)
                        .clamp(minWidth, maxWidth)
                        .toDouble();
                    final actualRatio = audio ? 1.0 : nextWidth / _gestureWidth;
                    final anchor = _dragPointerStart! - _dragWindowStart!;
                    final target = details.focalPoint - anchor * actualRatio;
                    final actualWidth = audio ? width : nextWidth;
                    final actualHeight =
                        audio ? height : nextWidth * 9 / 16 + 48;
                    _position = Offset(
                      target.dx
                          .clamp(
                              12.0,
                              math.max(
                                  12.0, bounds.maxWidth - actualWidth - 12))
                          .toDouble(),
                      target.dy
                          .clamp(
                              minTop,
                              math.max(
                                  minTop,
                                  bounds.maxHeight -
                                      actualHeight -
                                      inset.bottom -
                                      8))
                          .toDouble(),
                    );
                    if (!audio) _videoWidth = nextWidth;
                    _entry?.markNeedsBuild();
                  },
                  onScaleEnd: (_) {
                    _dragPointerStart = null;
                    _dragWindowStart = null;
                    _gesturePointers = 0;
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
                      if (!audio)
                        AspectRatio(
                            aspectRatio: 16 / 9,
                            child: Stack(fit: StackFit.expand, children: [
                              lease.player.videoController == null
                                  ? const ColoredBox(color: Colors.black)
                                  : Video(
                                      key: ObjectKey(lease.player),
                                      controller: lease.player.videoController!,
                                      controls: NoVideoControls,
                                      pauseUponEnteringBackgroundMode: false,
                                      fit: BoxFit.contain,
                                    ),
                              Positioned(
                                left: 8,
                                right: 8,
                                bottom: 8,
                                child: Center(
                                    child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: DecoratedBox(
                                    decoration: BoxDecoration(
                                        color:
                                            Colors.black.withValues(alpha: .55),
                                        borderRadius:
                                            BorderRadius.circular(24)),
                                    child:
                                        _buildTransport(lease, overVideo: true),
                                  ),
                                )),
                              ),
                            ])),
                      // Keep return taps separate from controls. The ancestor
                      // scale recognizer cancels taps once moving/resizing starts.
                      SizedBox(
                          height: 48,
                          child: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: SizedBox(
                                  width: math.max(width, 144),
                                  child: Row(children: [
                                    if (audio)
                                      Expanded(
                                        child: Tooltip(
                                          message: '返回播放页',
                                          child: InkWell(
                                            key: const ValueKey(
                                                'floating-playback-open'),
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
                                                    child: Obx(() =>
                                                        OverflowScrollingTitle(
                                                            lease.title()))),
                                                const SizedBox(width: 8),
                                              ]),
                                            ),
                                          ),
                                        ),
                                      ),
                                    if (!audio) ...[
                                      IconButton(
                                          tooltip: '返回播放页',
                                          onPressed: session.restore,
                                          icon: const Icon(Icons.open_in_full,
                                              size: 20)),
                                      if (width >= 260)
                                        Expanded(
                                            child: Obx(() => Text(lease.title(),
                                                maxLines: 1,
                                                overflow:
                                                    TextOverflow.ellipsis)))
                                      else
                                        const Spacer(),
                                    ],
                                    if (audio) _buildTransport(lease),
                                    if ((audio && width >= 320) ||
                                        (!audio && width >= 240))
                                      IconButton(
                                        tooltip: '播放设置',
                                        icon: const Icon(Icons.more_vert),
                                        onPressed: () async {
                                          _menuOpen = true;
                                          _entry?.markNeedsBuild();
                                          try {
                                            await showModalBottomSheet<void>(
                                              context: Get.overlayContext!,
                                              builder: (sheetContext) =>
                                                  SafeArea(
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
                                  ])))),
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
