import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:pilipala/common/widgets/desktop_shell.dart';

/// Presentation only: player and detail controllers remain owned by the page.
class DesktopVideoLayout extends StatelessWidget {
  const DesktopVideoLayout(
      {super.key,
      required this.player,
      required this.details,
      required this.fullScreen,
      required this.onBack,
      required this.onExitFullScreen,
      this.onPlaylist});

  final Widget player;
  final Widget details;
  final bool fullScreen;
  final VoidCallback onBack;
  final VoidCallback onExitFullScreen;
  final VoidCallback? onPlaylist;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return DesktopImmersiveScope(
        active: fullScreen,
        child: CallbackShortcuts(
          bindings: {
            const SingleActivator(LogicalKeyboardKey.arrowLeft, alt: true):
                onBack,
            const SingleActivator(LogicalKeyboardKey.bracketLeft, meta: true):
                onBack,
            const SingleActivator(LogicalKeyboardKey.escape): () {
              if (fullScreen) onExitFullScreen();
            },
          },
          child: Focus(
              autofocus: true,
              child: Column(children: [
                Visibility(
                    visible: !fullScreen,
                    maintainState: true,
                    child: Container(
                        height: 56,
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        decoration: BoxDecoration(
                            color: colors.surface,
                            border: Border(
                                bottom:
                                    BorderSide(color: colors.outlineVariant))),
                        child: Row(children: [
                          Tooltip(
                              message: '返回上一页（Alt+← / ⌘+[）',
                              child: TextButton.icon(
                                  onPressed: onBack,
                                  icon: const Icon(Icons.arrow_back, size: 20),
                                  label: const Text('返回上一页'))),
                          const VerticalDivider(
                              indent: 16, endIndent: 16, width: 28),
                          Text('视频详情',
                              style: Theme.of(context).textTheme.titleMedium),
                          const Spacer(),
                          if (onPlaylist != null)
                            OutlinedButton.icon(
                                onPressed: onPlaylist,
                                icon: const Icon(Icons.queue_music),
                                label: const Text('播放队列')),
                        ]))),
                Expanded(child: LayoutBuilder(builder: (context, constraints) {
                  final wide = constraints.maxWidth >= 1000;
                  final gap = fullScreen ? 0.0 : 16.0;
                  final detailWidth = wide
                      ? (constraints.maxWidth * .34).clamp(360.0, 480.0)
                      : constraints.maxWidth;
                  final playerWidth = wide
                      ? constraints.maxWidth - detailWidth - 32
                      : constraints.maxWidth;
                  final playerHeight = wide
                      ? constraints.maxHeight
                      : constraints.maxHeight * .55;
                  // Stable Stack slots keep the existing player mounted across resize
                  // and fullscreen changes; hidden details retain their scroll state.
                  return ColoredBox(
                      color: colors.surfaceContainerLow,
                      child: Stack(children: [
                        Positioned(
                            left: fullScreen ? 0 : (wide ? 16 : 0),
                            top: 0,
                            width:
                                fullScreen ? constraints.maxWidth : playerWidth,
                            height: fullScreen
                                ? constraints.maxHeight
                                : playerHeight,
                            child:
                                ColoredBox(color: Colors.black, child: player)),
                        Positioned(
                            right: wide ? 0 : null,
                            left: wide ? null : 0,
                            top: wide ? 0 : playerHeight + gap,
                            width: detailWidth,
                            height: wide
                                ? constraints.maxHeight
                                : constraints.maxHeight - playerHeight - 16,
                            child: Offstage(
                                offstage: fullScreen,
                                child: MediaQuery(
                                    data: MediaQuery.of(context).copyWith(
                                        size: Size(detailWidth,
                                            constraints.maxHeight)),
                                    child: Material(
                                        color: colors.surface,
                                        child: details)))),
                      ]));
                })),
              ])),
        ));
  }
}
