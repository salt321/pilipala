import 'package:flutter/material.dart';

/// Scrolls only overflowing text without taking gestures from its parent.
class OverflowScrollingTitle extends StatefulWidget {
  const OverflowScrollingTitle(this.text, {super.key});

  final String text;

  @override
  State<OverflowScrollingTitle> createState() => _OverflowScrollingTitleState();
}

class _OverflowScrollingTitleState extends State<OverflowScrollingTitle>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(vsync: this);
  double _distance = 0;
  String? _text;

  void _updateAnimation(double distance) {
    if (_distance == distance && _text == widget.text) return;
    _distance = distance;
    _text = widget.text;
    _controller.stop();
    _controller.value = 0;
    if (distance > 0) {
      _controller.duration = Duration(
          milliseconds: (distance / 30 * 1000).round().clamp(1800, 600000));
      _controller.repeat();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final style = DefaultTextStyle.of(context).style;
    final direction = Directionality.of(context);
    final scaler = MediaQuery.textScalerOf(context);
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    return LayoutBuilder(builder: (context, constraints) {
      final painter = TextPainter(
        text: TextSpan(text: widget.text, style: style),
        textDirection: direction,
        textScaler: scaler,
        maxLines: 1,
      )..layout();
      final textWidth = painter.width;
      final height = painter.height;
      painter.dispose();
      final distance = constraints.hasBoundedWidth &&
              !reduceMotion &&
              textWidth > constraints.maxWidth
          ? textWidth + 32
          : 0.0;
      // Controller notifications must not run during layout.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _updateAnimation(distance);
      });
      if (distance == 0) {
        return Text(widget.text, maxLines: 1, overflow: TextOverflow.ellipsis);
      }
      return Semantics(
          label: widget.text,
          child: ClipRect(
            child: SizedBox(
              height: height,
              child: AnimatedBuilder(
                animation: _controller,
                builder: (context, child) => Stack(
                  clipBehavior: Clip.none,
                  children: [
                    // Two copies meet at the loop boundary without reversing.
                    for (final shift in [0.0, -distance])
                      Positioned(
                        left: distance * _controller.value + shift,
                        width: textWidth,
                        child: ExcludeSemantics(
                          child:
                              Text(widget.text, maxLines: 1, softWrap: false),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ));
    });
  }
}
