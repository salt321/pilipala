import 'package:flutter/material.dart';
import 'desktop_shell.dart';

/// A readable desktop canvas; it does not own scrolling or business state.
class DesktopPageFrame extends StatelessWidget {
  const DesktopPageFrame(
      {super.key, required this.child, this.maxWidth = 1120});
  final Widget child;
  final double maxWidth;
  @override
  Widget build(BuildContext context) {
    if (!DesktopShell.supported) return child;
    return ColoredBox(
        color: Theme.of(context).colorScheme.surfaceContainerLow,
        child: Padding(
            padding: const EdgeInsets.all(20),
            child: Align(
                alignment: Alignment.topCenter,
                child: ConstrainedBox(
                    constraints: BoxConstraints(maxWidth: maxWidth),
                    child: ClipRRect(
                        borderRadius: BorderRadius.circular(12),
                        child: LayoutBuilder(
                            builder: (context, constraints) => MediaQuery(
                                data: MediaQuery.of(context)
                                    .copyWith(size: constraints.biggest),
                                child: child)))))));
  }
}
