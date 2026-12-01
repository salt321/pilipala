import 'package:flutter/material.dart';

/// Pointer events are scoped to the player, never to surrounding detail panes.
class PlayerHoverRegion extends StatelessWidget {
  const PlayerHoverRegion(
      {super.key,
      required this.enabled,
      required this.onVisibilityChanged,
      required this.child});
  final bool enabled;
  final ValueChanged<bool> onVisibilityChanged;
  final Widget child;
  @override
  Widget build(BuildContext context) => enabled
      ? MouseRegion(
          onEnter: (_) => onVisibilityChanged(true),
          onHover: (_) => onVisibilityChanged(true),
          onExit: (_) => onVisibilityChanged(false),
          child: child)
      : child;
}
