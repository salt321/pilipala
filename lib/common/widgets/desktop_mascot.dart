import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show ViewFocusEvent, ViewFocusState;
import 'package:flutter/material.dart';

/// Sequence 1–2: quiet idle movement and pointer greeting only.
/// Playback/network/account expressions must use real state in later batches.
class DesktopMascot extends StatefulWidget {
  const DesktopMascot({super.key});
  @override
  State<DesktopMascot> createState() => _DesktopMascotState();
}

class _DesktopMascotState extends State<DesktopMascot>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  late final AnimationController _idle;
  Timer? _rest;
  bool _hovered = false;
  bool _active = true;
  bool _focused = true;
  bool _motion = false;
  Offset _look = Offset.zero;

  @override
  void initState() {
    super.initState();
    _idle =
        AnimationController(vsync: this, duration: const Duration(seconds: 2))
          ..addStatusListener(_idleStatus);
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncMotion();
  }

  void _syncMotion() {
    final enabled = _active &&
        _focused &&
        TickerMode.of(context) &&
        !MediaQuery.disableAnimationsOf(context);
    if (_motion == enabled) return;
    _motion = enabled;
    _rest?.cancel();
    if (enabled) {
      _scheduleIdle();
    } else {
      _idle.reset();
    }
  }

  void _scheduleIdle() {
    _rest?.cancel();
    if (!_motion) return;
    _rest = Timer(const Duration(seconds: 4), () {
      if (mounted && _motion) _idle.forward(from: 0);
    });
  }

  void _idleStatus(AnimationStatus status) {
    if (status == AnimationStatus.completed) _scheduleIdle();
  }

  void _greet(bool hovering, [Offset position = const Offset(32, 32)]) {
    setState(() {
      _hovered = hovering;
      _look = hovering
          ? Offset(((position.dx - 32) / 32).clamp(-1, 1),
              ((position.dy - 32) / 32).clamp(-1, 1))
          : Offset.zero;
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _active = state == AppLifecycleState.resumed;
    setState(_syncMotion);
  }

  @override
  void didChangeViewFocus(ViewFocusEvent event) {
    _focused = event.state == ViewFocusState.focused;
    setState(() {
      if (!_focused) {
        _hovered = false;
        _look = Offset.zero;
      }
      _syncMotion();
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _rest?.cancel();
    _idle.removeStatusListener(_idleStatus);
    _idle.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Semantics(
      label: 'PiliPala 应用图标',
      image: true,
      child: MouseRegion(
        onEnter: (event) => _greet(true, event.localPosition),
        onHover: (event) => _greet(true, event.localPosition),
        onExit: (_) => _greet(false),
        child: RepaintBoundary(
            child: SizedBox(
          width: 64,
          height: 64,
          child: TweenAnimationBuilder<double>(
            tween: Tween(end: _hovered && _motion ? 1 : 0),
            duration:
                _motion ? const Duration(milliseconds: 180) : Duration.zero,
            builder: (context, greeting, _) => AnimatedBuilder(
              animation: _idle,
              builder: (context, _) => Transform.rotate(
                key: const ValueKey('mascot-tilt'),
                angle: greeting * -.09,
                child: Transform.translate(
                  offset: Offset(0, -math.sin(_idle.value * math.pi) * 1.2),
                  child: Stack(children: [
                    CustomPaint(
                        size: const Size(64, 64),
                        painter: _MascotPainter(
                            phase: _idle.value,
                            look: _motion ? _look : Offset.zero,
                            greeting: greeting,
                            screen: colors.surfaceContainerLow,
                            ink: colors.onSurface)),
                    Positioned(
                        right: 1,
                        bottom: 2,
                        child: ClipOval(
                            child: Image.asset(
                                'assets/images/logo/logo_ios.png',
                                width: 20,
                                height: 20,
                                excludeFromSemantics: true))),
                  ]),
                ),
              ),
            ),
          ),
        )),
      ),
    );
  }
}

class _MascotPainter extends CustomPainter {
  const _MascotPainter(
      {required this.phase,
      required this.look,
      required this.greeting,
      required this.screen,
      required this.ink});
  final double phase, greeting;
  final Offset look;
  final Color screen, ink;

  @override
  void paint(Canvas canvas, Size size) {
    const green = Color(0xFF2CB879);
    final outline = Paint()
      ..color = green
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;
    canvas.drawLine(const Offset(24, 18), const Offset(18, 10), outline);
    canvas.drawLine(const Offset(40, 18), const Offset(46, 10), outline);
    canvas.drawLine(const Offset(19, 51), const Offset(17, 55), outline);
    canvas.drawLine(const Offset(45, 51), const Offset(47, 55), outline);
    canvas.drawRRect(
        RRect.fromRectAndRadius(
            const Rect.fromLTWH(6, 17, 52, 36), const Radius.circular(11)),
        Paint()..color = green);
    canvas.drawRRect(
        RRect.fromRectAndRadius(
            const Rect.fromLTWH(11, 22, 42, 25), const Radius.circular(7)),
        Paint()..color = screen);
    final blink = phase > .46 && phase < .58
        ? ((phase - .52).abs() / .06).clamp(.08, 1.0)
        : 1.0;
    final eyes = Paint()..color = ink;
    for (final x in [24.0, 40.0]) {
      canvas.drawOval(
          Rect.fromCenter(
              center: Offset(x + look.dx * 1.8, 32 + look.dy * 1.2),
              width: 4,
              height: 6 * blink),
          eyes);
    }
    final smile = Path()
      ..moveTo(28, 38)
      ..quadraticBezierTo(32, 41 + greeting, 36, 38);
    canvas.drawPath(
        smile,
        Paint()
          ..color = ink
          ..strokeWidth = 1.8
          ..strokeCap = StrokeCap.round
          ..style = PaintingStyle.stroke);
    final blush = Paint()..color = const Color(0x66E78BA7);
    canvas.drawOval(const Rect.fromLTWH(16, 36, 6, 3), blush);
    canvas.drawOval(const Rect.fromLTWH(42, 36, 6, 3), blush);
  }

  @override
  bool shouldRepaint(covariant _MascotPainter oldDelegate) =>
      phase != oldDelegate.phase ||
      look != oldDelegate.look ||
      greeting != oldDelegate.greeting ||
      screen != oldDelegate.screen ||
      ink != oldDelegate.ink;
}
