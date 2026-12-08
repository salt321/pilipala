import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'overflow_scrolling_title.dart';

/// Shared presentation, independent of player ownership or platform channels.
class PlaybackTransport extends StatelessWidget {
  const PlaybackTransport(
      {super.key,
      required this.playing,
      required this.onToggle,
      this.onPrevious,
      this.onNext,
      this.overVideo = false});
  final bool playing;
  final bool overVideo;
  final VoidCallback onToggle;
  final VoidCallback? onPrevious;
  final VoidCallback? onNext;

  @override
  Widget build(BuildContext context) => SizedBox(
        width: 144,
        height: 48,
        child: Row(children: [
          IconButton(
              tooltip: '上一首',
              color: overVideo ? Colors.white : null,
              disabledColor: overVideo ? Colors.white38 : null,
              onPressed: onPrevious,
              icon: const Icon(Icons.skip_previous)),
          IconButton(
              tooltip: playing ? '暂停' : '继续播放',
              iconSize: overVideo ? 32 : 24,
              color: overVideo ? Colors.white : null,
              onPressed: onToggle,
              icon: Icon(playing ? Icons.pause : Icons.play_arrow)),
          IconButton(
              tooltip: '下一首',
              color: overVideo ? Colors.white : null,
              disabledColor: overVideo ? Colors.white38 : null,
              onPressed: onNext,
              icon: const Icon(Icons.skip_next)),
        ]),
      );
}

/// Used unchanged inside the app and inside the Android Flutter overlay.
class PlaybackBar extends StatelessWidget {
  const PlaybackBar(
      {super.key,
      required this.title,
      required this.playing,
      required this.onToggle,
      required this.onOpen,
      required this.onClose,
      required this.onSettings,
      this.onPrevious,
      this.onNext,
      this.onSeek,
      this.position = 0,
      this.duration = 0,
      this.isLive = false});
  final String title;
  final bool playing;
  final bool isLive;
  final int position;
  final int duration;
  final VoidCallback onToggle, onOpen, onClose, onSettings;
  final VoidCallback? onPrevious, onNext;
  final ValueChanged<double>? onSeek;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Material(
      elevation: 3,
      color: theme.colorScheme.surface,
      surfaceTintColor: Colors.transparent,
      shadowColor: theme.colorScheme.shadow.withValues(alpha: .18),
      textStyle: theme.textTheme.bodyMedium,
      shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(
              color: theme.colorScheme.outlineVariant.withValues(alpha: .5))),
      clipBehavior: Clip.antiAlias,
      child: LayoutBuilder(
          builder: (context, bounds) => Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SizedBox(
                      height: 48,
                      child: Row(children: [
                        Expanded(
                            child: Tooltip(
                                message: '返回播放页',
                                child: InkWell(
                                  key: const ValueKey('floating-playback-open'),
                                  onTap: onOpen,
                                  child: SizedBox(
                                      height: 48,
                                      child: Row(children: [
                                        const SizedBox(
                                            width: 48,
                                            child: Icon(Icons.headphones,
                                                size: 20)),
                                        Expanded(
                                            child:
                                                OverflowScrollingTitle(title)),
                                        const SizedBox(width: 8),
                                      ])),
                                ))),
                        PlaybackTransport(
                            playing: playing,
                            onToggle: onToggle,
                            onPrevious: onPrevious,
                            onNext: onNext),
                        if (bounds.maxWidth >= 320)
                          IconButton(
                              tooltip: '播放设置',
                              onPressed: onSettings,
                              icon: const Icon(Icons.more_vert)),
                        IconButton(
                            tooltip: '关闭播放',
                            onPressed: onClose,
                            icon: const Icon(Icons.close)),
                      ])),
                  if (!isLive)
                    SizedBox(
                        height: 32,
                        child: Slider(
                          max: math.max(1, duration).toDouble(),
                          value: position
                              .clamp(0, math.max(1, duration))
                              .toDouble(),
                          onChanged: duration <= 0 ? null : onSeek,
                        )),
                ],
              )),
    );
  }
}
