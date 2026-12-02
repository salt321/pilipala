import 'package:flutter/material.dart';
import 'package:pilipala/common/widgets/desktop_shortcuts.dart';
import 'package:pilipala/common/widgets/desktop_shell.dart';

/// Presentation only: player and detail controllers remain owned by the page.
class DesktopVideoLayout extends StatefulWidget {
  const DesktopVideoLayout(
      {super.key,
      required this.player,
      required this.details,
      required this.fullScreen,
      required this.onBack,
      required this.onExitFullScreen,
      this.queue,
      this.onPlaylist});

  final Widget player;
  final Widget details;
  final Widget? queue;
  final bool fullScreen;
  final VoidCallback onBack;
  final VoidCallback onExitFullScreen;
  final VoidCallback? onPlaylist;

  @override
  State<DesktopVideoLayout> createState() => _DesktopVideoLayoutState();
}

class _DesktopVideoLayoutState extends State<DesktopVideoLayout> {
  bool _expanded = false;
  bool _queueOpen = false;
  bool _edgeHovered = false;
  Widget get player => widget.player;
  Widget get details => widget.details;
  bool get fullScreen => widget.fullScreen;
  VoidCallback get onBack => widget.onBack;
  VoidCallback get onExitFullScreen => widget.onExitFullScreen;
  VoidCallback? get onPlaylist => widget.onPlaylist;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return DesktopImmersiveScope(
        active: fullScreen,
        child: DesktopCommandTarget(
          commands: {
            DesktopCommand.back: onBack,
            if (fullScreen) DesktopCommand.exitFullscreen: onExitFullScreen,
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
                          DesktopShortcutHints(
                              builder: (context, held) => Tooltip(
                                  message:
                                      '返回上一页（${DesktopShortcutBindings.hint(DesktopCommand.back)}）',
                                  child: TextButton.icon(
                                      style: TextButton.styleFrom(
                                          padding: const EdgeInsets.symmetric(
                                              horizontal: 12, vertical: 4)),
                                      onPressed: onBack,
                                      icon: const Icon(Icons.arrow_back,
                                          size: 20),
                                      label: SizedBox(
                                          width: 120,
                                          height: 40,
                                          child: Stack(children: [
                                            AnimatedAlign(
                                                alignment: held
                                                    ? Alignment.topCenter
                                                    : Alignment.center,
                                                duration: MediaQuery
                                                        .disableAnimationsOf(
                                                            context)
                                                    ? Duration.zero
                                                    : const Duration(
                                                        milliseconds: 120),
                                                child: const Text('返回上一页')),
                                            Align(
                                                alignment:
                                                    Alignment.bottomCenter,
                                                child: DesktopShortcutKeycap(
                                                  text: DesktopShortcutBindings
                                                      .hint(
                                                          DesktopCommand.back),
                                                  visible: held,
                                                  width: 120,
                                                  opacityKey: const ValueKey(
                                                      'video-back-hint-opacity'),
                                                  labelKey: const ValueKey(
                                                      'video-back-hint'),
                                                )),
                                          ]))))),
                          const VerticalDivider(
                              indent: 16, endIndent: 16, width: 28),
                          Text('视频详情',
                              style: Theme.of(context).textTheme.titleMedium),
                          const Spacer(),
                          if (onPlaylist != null || widget.queue != null)
                            OutlinedButton.icon(
                                onPressed: widget.queue == null
                                    ? onPlaylist
                                    : () => setState(() {
                                          _queueOpen = !_queueOpen;
                                          _expanded = false;
                                        }),
                                icon: const Icon(Icons.queue_music),
                                label: Text(_queueOpen ? '简介 / 评论' : '播放队列')),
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
                  final expanded = fullScreen || _expanded;
                  final playerLeft = expanded ? 0.0 : (wide ? 16.0 : 0.0);
                  final actualWidth =
                      expanded ? constraints.maxWidth : playerWidth;
                  final actualHeight =
                      expanded ? constraints.maxHeight : playerHeight;
                  // Stable Stack slots keep the existing player mounted across resize
                  // and fullscreen changes; hidden details retain their scroll state.
                  return ColoredBox(
                      color: colors.surfaceContainerLow,
                      child: Stack(children: [
                        Positioned(
                            left: playerLeft,
                            top: 0,
                            width: actualWidth,
                            height: actualHeight,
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
                                offstage: expanded,
                                child: MediaQuery(
                                    data: MediaQuery.of(context).copyWith(
                                        size: Size(detailWidth,
                                            constraints.maxHeight)),
                                    child: Material(
                                        color: colors.surface,
                                        child: IndexedStack(
                                          index:
                                              _queueOpen && widget.queue != null
                                                  ? 1
                                                  : 0,
                                          children: [
                                            details,
                                            if (widget.queue != null)
                                              widget.queue!
                                          ],
                                        ))))),
                        if (!fullScreen)
                          Positioned(
                              left: playerLeft + actualWidth - 28,
                              top: 0,
                              width: 28,
                              height: actualHeight,
                              child: MouseRegion(
                                onEnter: (_) =>
                                    setState(() => _edgeHovered = true),
                                onExit: (_) =>
                                    setState(() => _edgeHovered = false),
                                child: Align(
                                    alignment: Alignment.centerRight,
                                    child: IgnorePointer(
                                      ignoring: !_expanded && !_edgeHovered,
                                      child: AnimatedOpacity(
                                        opacity:
                                            _expanded || _edgeHovered ? 1 : 0,
                                        duration:
                                            const Duration(milliseconds: 120),
                                        child: SizedBox(
                                            width: 12,
                                            height: 72,
                                            child: Material(
                                                color: colors.inverseSurface
                                                    .withValues(alpha: .85),
                                                borderRadius: const BorderRadius
                                                    .horizontal(
                                                    left: Radius.circular(10)),
                                                child: IconButton(
                                                  key: const ValueKey(
                                                      'video-details-toggle'),
                                                  tooltip: _expanded
                                                      ? '恢复简介与评论'
                                                      : '收起简介与评论，展开视频',
                                                  padding: EdgeInsets.zero,
                                                  constraints:
                                                      const BoxConstraints
                                                          .tightFor(
                                                          width: 12,
                                                          height: 72),
                                                  iconSize: 12,
                                                  color:
                                                      colors.onInverseSurface,
                                                  onPressed: () => setState(() {
                                                    _expanded = !_expanded;
                                                    _edgeHovered = false;
                                                  }),
                                                  icon: Icon(_expanded
                                                      ? Icons.chevron_left
                                                      : Icons.chevron_right),
                                                ))),
                                      ),
                                    )),
                              )),
                      ]));
                })),
              ])),
        ));
  }
}
