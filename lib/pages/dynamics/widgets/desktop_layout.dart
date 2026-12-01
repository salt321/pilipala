import 'package:flutter/material.dart';

/// Reflows existing feed and people views without owning their data/controllers.
class DesktopDynamicsLayout extends StatefulWidget {
  const DesktopDynamicsLayout(
      {super.key, required this.feed, required this.people});
  final Widget feed;
  final Widget people;
  @override
  State<DesktopDynamicsLayout> createState() => _DesktopDynamicsLayoutState();
}

class _DesktopDynamicsLayoutState extends State<DesktopDynamicsLayout> {
  bool _expanded = false;
  @override
  Widget build(BuildContext context) =>
      LayoutBuilder(builder: (context, constraints) {
        final wide = constraints.maxWidth >= 1000;
        final sideWidth = wide
            ? (constraints.maxWidth * .28).clamp(280.0, 340.0)
            : constraints.maxWidth;
        final topHeight = wide ? 0.0 : (_expanded ? 240.0 : 44.0);
        final colors = Theme.of(context).colorScheme;
        // Stable slots preserve the feed's ScrollPosition during breakpoint changes.
        return ColoredBox(
            color: colors.surfaceContainerLow,
            child: Stack(children: [
              Positioned(
                  left: 0,
                  top: topHeight,
                  bottom: 0,
                  right: wide ? sideWidth + 20 : 0,
                  child: Align(
                      alignment: Alignment.topCenter,
                      child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 900),
                          child: ClipRRect(
                              borderRadius: BorderRadius.circular(12),
                              child: LayoutBuilder(
                                  builder: (context, pane) => MediaQuery(
                                      data: MediaQuery.of(context)
                                          .copyWith(size: pane.biggest),
                                      child: Material(
                                          color: colors.surface,
                                          child: widget.feed))))))),
              Positioned(
                  right: 0,
                  top: wide ? 0 : 44,
                  width: sideWidth,
                  height: wide ? constraints.maxHeight : 196,
                  child: Offstage(
                      offstage: !wide && !_expanded,
                      child: ClipRRect(
                          borderRadius: BorderRadius.circular(12),
                          child: Material(
                              color: colors.surface, child: widget.people)))),
              if (!wide)
                Positioned(
                    top: 0,
                    left: 0,
                    right: 0,
                    height: 44,
                    child: Align(
                        alignment: Alignment.centerRight,
                        child: TextButton.icon(
                            onPressed: () =>
                                setState(() => _expanded = !_expanded),
                            icon: Icon(_expanded
                                ? Icons.expand_less
                                : Icons.people_outline),
                            label: Text(_expanded ? '收起常访与直播' : '展开常访与直播')))),
            ]));
      });
}
