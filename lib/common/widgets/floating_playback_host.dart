import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:media_kit_video/media_kit_video.dart';
import 'package:pilipala/plugin/pl_player/index.dart';
import 'package:pilipala/services/playback_session.dart';
import 'playback_exit_setting.dart';

/// App-owned presentation of the existing player; never initializes a source.
class FloatingPlaybackHost extends StatefulWidget {
  const FloatingPlaybackHost({super.key, required this.child});
  final Widget child;
  @override
  State<FloatingPlaybackHost> createState() => _FloatingPlaybackHostState();
}

class _FloatingPlaybackHostState extends State<FloatingPlaybackHost> {
  Offset? _position;

  @override
  Widget build(BuildContext context) => Stack(children: [
        widget.child,
        Obx(() {
          final session = PlaybackSession.instance;
          final lease = session.active.value;
          if (lease == null || !session.detached.value) {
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
                  onPanUpdate: (details) => setState(() {
                    _position =
                        Offset(left + details.delta.dx, top + details.delta.dy);
                  }),
                  child: Material(
                    elevation: 8,
                    color: Theme.of(context).colorScheme.surfaceContainer,
                    borderRadius: BorderRadius.circular(14),
                    clipBehavior: Clip.antiAlias,
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                      if (!audio && lease.player.videoController != null)
                        AspectRatio(
                            aspectRatio: 16 / 9,
                            child: GestureDetector(
                              onTap: session.restore,
                              child: Video(
                                key: ObjectKey(lease.player),
                                controller: lease.player.videoController!,
                                controls: NoVideoControls,
                                fit: BoxFit.contain,
                              ),
                            )),
                      Row(children: [
                        IconButton(
                            tooltip: '返回播放页',
                            onPressed: session.restore,
                            icon: Icon(
                                audio ? Icons.headphones : Icons.open_in_full,
                                size: 20)),
                        Expanded(
                            child: Obx(() => Text(lease.title(),
                                maxLines: 1, overflow: TextOverflow.ellipsis))),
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
                          onPressed: () => showModalBottomSheet<void>(
                            context: Get.overlayContext!,
                            builder: (sheetContext) => SafeArea(
                                child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const PlaybackExitSetting(),
                                ListTile(
                                    title: const Text('关闭播放'),
                                    onTap: () {
                                      Navigator.pop(sheetContext);
                                      session.close();
                                    }),
                              ],
                            )),
                          ),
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
