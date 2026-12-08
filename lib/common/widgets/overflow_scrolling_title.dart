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

  // Pause at both ends so the start and end remain readable.
  final _travel = TweenSequence<double>([
    TweenSequenceItem(tween: ConstantTween(0), weight: 15),
    TweenSequenceItem(tween: Tween(begin: 0, end: 1), weight: 70),
    TweenSequenceItem(tween: ConstantTween(1), weight: 15),
  ]);

  void _updateAnimation(double distance) {
    if (_distance == distance && _text == widget.text) return;
    _distance = distance;
    _text = widget.text;
    _controller.stop();
    _controller.value = 0;
    if (distance > 0) {
      _controller.duration = Duration(
          milliseconds: (distance / 30 / .7 * 1000).round().clamp(1800, 60000));
      _controller.repeat(reverse: true);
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
      final distance = constraints.hasBoundedWidth && !reduceMotion
          ? (textWidth - constraints.maxWidth).clamp(0.0, double.infinity)
          : 0.0;
      // Controller notifications must not run during layout.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _updateAnimation(distance);
      });
      if (distance == 0) {
        return Text(widget.text, maxLines: 1, overflow: TextOverflow.ellipsis);
      }
      return ClipRect(
        child: SizedBox(
          height: height,
          child: AnimatedBuilder(
            animation: _controller,
            child: OverflowBox(
              alignment: AlignmentDirectional.centerStart,
              maxWidth: textWidth,
              minWidth: textWidth,
              child: Text(widget.text, maxLines: 1, softWrap: false),
            ),
            builder: (context, child) => Transform.translate(
              offset: Offset(
                  (direction == TextDirection.ltr ? -1 : 1) *
                      distance *
                      _travel.evaluate(_controller),
                  0),
              child: child,
            ),
          ),
        ),
      );
    });
  }
}
