import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show ViewFocusEvent, ViewFocusState;
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

/// Presentation only: the shell supplies the existing player's reactive status.
class DesktopMascot extends StatefulWidget {
  const DesktopMascot(
      {super.key,
      this.playing = false,
      this.paused = false,
      this.loading = false,
      this.disconnected = false,
      this.loginSuccessVersion = 0,
      this.playbackIdentity});
  final bool playing;
  final bool paused;
  final bool loading;
  final bool disconnected;
  final int loginSuccessVersion;
  final Object? playbackIdentity;
  @override
  State<DesktopMascot> createState() => _DesktopMascotState();
}

class _DesktopMascotState extends State<DesktopMascot>
    with TickerProviderStateMixin, WidgetsBindingObserver {
  late final AnimationController _idle;
  late final AnimationController _celebration;
  Timer? _rest;
  bool _hovered = false;
  bool _active = true;
  bool _focused = true;
  bool _motion = false;
  bool _pausing = false;
  double _settleFrom = 0;
  double _antennaFrom = 0;
  Offset _look = Offset.zero;

  @override
  void initState() {
    super.initState();
    _celebration = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 900))
      ..addStatusListener(_celebrationStatus);
    _idle =
        AnimationController(vsync: this, duration: const Duration(seconds: 2))
          ..addStatusListener(_idleStatus);
    WidgetsBinding.instance.addObserver(this);
    GestureBinding.instance.pointerRouter.addGlobalRoute(_trackPointer);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncMotion();
  }

  @override
  void didUpdateWidget(covariant DesktopMascot oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.disconnected) {
      _celebration.reset();
    } else if (widget.loginSuccessVersion > oldWidget.loginSuccessVersion &&
        _motion) {
      _celebration.forward(from: 0);
    }
    if (oldWidget.playing == widget.playing &&
        oldWidget.paused == widget.paused &&
        oldWidget.loading == widget.loading &&
        oldWidget.disconnected == widget.disconnected &&
        oldWidget.playbackIdentity == widget.playbackIdentity) {
      return;
    }
    final pauseTransition = oldWidget.playing &&
        !oldWidget.disconnected &&
        !widget.disconnected &&
        !oldWidget.loading &&
        !widget.loading &&
        widget.paused &&
        oldWidget.playbackIdentity == widget.playbackIdentity &&
        _motion;
    _settleFrom = -math.sin(_idle.value * math.pi) * 1.2;
    _antennaFrom = math.sin(_idle.value * math.pi * 2) *
        math.sin(_idle.value * math.pi) *
        1.6;
    _rest?.cancel();
    _pausing = pauseTransition;
    _idle.reset();
    _idle.duration = Duration(milliseconds: _pausing ? 640 : 2000);
    if (widget.loading && !widget.disconnected && _motion) {
      _idle.repeat();
    } else if ((_pausing || (widget.playing && !widget.disconnected)) &&
        _motion) {
      _idle.forward();
    } else {
      _scheduleIdle();
    }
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
      if (widget.loading && !widget.disconnected) {
        _idle.repeat();
      } else {
        _scheduleIdle();
      }
    } else {
      _celebration.reset();
      _look = Offset.zero;
      _pausing = false;
      _idle.duration = const Duration(seconds: 2);
      _idle.reset();
    }
  }

  void _scheduleIdle() {
    _rest?.cancel();
    if (!_motion ||
        (!widget.disconnected && (widget.paused || widget.loading))) {
      return;
    }
    _rest = Timer(
        Duration(seconds: widget.playing && !widget.disconnected ? 2 : 4), () {
      if (mounted && _motion) _idle.forward(from: 0);
    });
  }

  void _idleStatus(AnimationStatus status) {
    if (status == AnimationStatus.completed) {
      if (_pausing) setState(() => _pausing = false);
      _scheduleIdle();
    }
  }

  // Only boundary changes rebuild semantics; movement uses AnimatedBuilder.
  void _celebrationStatus(AnimationStatus status) {
    if (mounted) setState(() {});
  }

  void _greet(bool hovering) {
    setState(() => _hovered = hovering);
  }

  /// Window-wide events update only this mascot, not the desktop shell.
  void _trackPointer(PointerEvent event) {
    if (!mounted ||
        event.viewId != View.of(context).viewId ||
        event.kind != PointerDeviceKind.mouse) {
      return;
    }
    if (event is PointerRemovedEvent) {
      if (_look != Offset.zero) setState(() => _look = Offset.zero);
      return;
    }
    if (!_motion ||
        (event is! PointerHoverEvent && event is! PointerMoveEvent)) {
      return;
    }
    final box = context.findRenderObject();
    if (box is! RenderBox || !box.hasSize) return;
    final direction =
        box.globalToLocal(event.position) - box.size.center(Offset.zero);
    final look = direction / math.sqrt(direction.distanceSquared + 96 * 96);
    if ((_look - look).distanceSquared > .000001) {
      setState(() => _look = look);
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _active = state == AppLifecycleState.resumed;
    if (!_active) _look = Offset.zero;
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
    GestureBinding.instance.pointerRouter.removeGlobalRoute(_trackPointer);
    _rest?.cancel();
    _idle.removeStatusListener(_idleStatus);
    _idle.dispose();
    _celebration.removeStatusListener(_celebrationStatus);
    _celebration.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Semantics(
      label: 'PiliPala 应用图标',
      value: widget.disconnected
          ? '网络已断开'
          : _celebration.isAnimating
              ? '登录成功'
              : widget.loading
                  ? '正在加载'
                  : widget.playing
                      ? '正在播放'
                      : widget.paused
                          ? '已暂停'
                          : '待机',
      image: true,
      child: MouseRegion(
        onEnter: (_) => _greet(true),
        onExit: (_) => _greet(false),
        child: RepaintBoundary(
            child: SizedBox(
          width: 64,
          height: 64,
          child: TweenAnimationBuilder<double>(
            tween: Tween(
                end: !_motion
                    ? 0
                    : widget.disconnected
                        ? .6
                        : _hovered && !widget.loading
                            ? 1
                            : 0),
            duration:
                _motion ? const Duration(milliseconds: 180) : Duration.zero,
            builder: (context, greeting, _) => AnimatedBuilder(
              animation: Listenable.merge([_idle, _celebration]),
              builder: (context, _) => Transform.rotate(
                key: const ValueKey('mascot-tilt'),
                angle: greeting * -.09,
                child: Transform.translate(
                  key: const ValueKey('mascot-settle'),
                  offset: Offset(
                      0,
                      _celebration.isAnimating
                          ? -math.sin(_celebration.value * math.pi) * 5
                          : widget.loading && !widget.disconnected
                              ? 0
                              : _pausing
                                  ? _settleFrom *
                                          (1 -
                                              Curves.easeOut.transform(
                                                  (_idle.value / .45)
                                                      .clamp(0.0, 1.0))) +
                                      math.sin(_idle.value * math.pi) * .5
                                  : -math.sin(_idle.value * math.pi) * 1.2),
                  child: CustomPaint(
                      size: const Size(64, 64),
                      painter: _MascotPainter(
                          phase: _idle.value,
                          look: _motion ? _look : Offset.zero,
                          greeting: greeting,
                          playing: _celebration.isAnimating ||
                              (widget.playing &&
                                  !widget.loading &&
                                  !widget.disconnected),
                          loading: widget.loading &&
                              !widget.disconnected &&
                              !_celebration.isAnimating,
                          disconnected: widget.disconnected,
                          pausing: _pausing,
                          antennaFrom: _antennaFrom,
                          screen: colors.surfaceContainerLow,
                          ink: colors.onSurface)),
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
      required this.playing,
      required this.loading,
      required this.disconnected,
      required this.pausing,
      required this.antennaFrom,
      required this.screen,
      required this.ink});
  final double phase, greeting;
  final bool playing, pausing, loading, disconnected;
  final double antennaFrom;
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
    final sway = playing
        ? math.sin(phase * math.pi * 2) * math.sin(phase * math.pi) * 1.6
        : pausing
            ? antennaFrom * (1 - phase) * (1 - phase)
            : 0.0;
    canvas.drawLine(const Offset(26, 15), Offset(21 + sway, 8), outline);
    canvas.drawLine(const Offset(43, 15), Offset(48 + sway, 8), outline);
    // The television bowl and its left stem form one continuous P silhouette.
    final body = Path()
      ..moveTo(14, 14)
      ..lineTo(39, 14)
      ..cubicTo(64, 14, 64, 45, 39, 45)
      ..lineTo(21, 45)
      ..lineTo(21, 56)
      ..quadraticBezierTo(21, 60, 17, 60)
      ..lineTo(12, 60)
      ..quadraticBezierTo(8, 60, 8, 56)
      ..lineTo(8, 20)
      ..quadraticBezierTo(8, 14, 14, 14)
      ..close();
    canvas.drawPath(body, Paint()..color = green);
    canvas.drawRRect(
        RRect.fromRectAndRadius(
            const Rect.fromLTWH(19, 20, 33, 19), const Radius.circular(7)),
        Paint()..color = screen);
    final blinkCenter = pausing ? .70 : .52;
    final blinkWidth = pausing ? .15 : .06;
    final blink = !loading && (phase - blinkCenter).abs() < blinkWidth
        ? ((phase - blinkCenter).abs() / blinkWidth).clamp(.08, 1.0)
        : 1.0;
    final eyes = Paint()..color = ink;
    final dot = Offset(38 + math.cos(phase * math.pi * 2) * 5,
        51 + math.sin(phase * math.pi * 2) * 5);
    final gaze = loading ? Offset((dot.dx - 35) / 12, 1) : look;
    for (final x in [27.0, 43.0]) {
      canvas.drawOval(
          Rect.fromCenter(
              center: Offset(x + gaze.dx * 1.8, 27 + gaze.dy * 1.2),
              width: 4,
              height: 4.5 * blink),
          eyes);
    }
    final smile = Path()
      ..moveTo(31, 33)
      ..quadraticBezierTo(35, (playing ? 39 : 36) + greeting, 39, 33);
    if (disconnected) {
      smile.reset();
      smile.moveTo(31, 34);
      smile.lineTo(34, 32.5);
      smile.lineTo(37, 34);
      smile.lineTo(39, 33);
      canvas.drawLine(
          const Offset(24, 22),
          const Offset(29, 23),
          Paint()
            ..color = ink
            ..strokeWidth = 1.2
            ..strokeCap = StrokeCap.round);
    }
    if (playing) smile.close();
    canvas.drawPath(
        smile,
        Paint()
          ..color = ink
          ..strokeWidth = 1.8
          ..strokeCap = StrokeCap.round
          ..style = playing ? PaintingStyle.fill : PaintingStyle.stroke);
    final blush = Paint()..color = const Color(0x66E78BA7);
    canvas.drawOval(const Rect.fromLTWH(21, 32, 5, 2.5), blush);
    canvas.drawOval(const Rect.fromLTWH(44, 32, 5, 2.5), blush);
    if (loading) {
      canvas.drawCircle(
          const Offset(38, 51),
          5,
          Paint()
            ..color = ink.withValues(alpha: .18)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1);
      canvas.drawCircle(dot, 1.8, Paint()..color = ink);
    }
    if (disconnected) {
      final mark = Paint()
        ..color = ink
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6
        ..strokeCap = StrokeCap.round;
      canvas.drawArc(const Rect.fromLTWH(29, 44, 18, 14), math.pi * 1.2,
          math.pi * .6, false, mark);
      canvas.drawArc(const Rect.fromLTWH(33, 48, 10, 8), math.pi * 1.2,
          math.pi * .6, false, mark);
      canvas.drawCircle(const Offset(38, 55), 1, Paint()..color = ink);
      canvas.drawLine(const Offset(30, 44), const Offset(46, 58), mark);
    }
  }

  @override
  bool shouldRepaint(covariant _MascotPainter oldDelegate) =>
      playing != oldDelegate.playing ||
      loading != oldDelegate.loading ||
      disconnected != oldDelegate.disconnected ||
      pausing != oldDelegate.pausing ||
      antennaFrom != oldDelegate.antennaFrom ||
      phase != oldDelegate.phase ||
      look != oldDelegate.look ||
      greeting != oldDelegate.greeting ||
      screen != oldDelegate.screen ||
      ink != oldDelegate.ink;
}
