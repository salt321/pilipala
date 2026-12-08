import 'dart:async';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

/// Shared in-app/system video chrome. Gestures never open the playback page.
class MiniVideoControls extends StatefulWidget {
  const MiniVideoControls(
      {super.key,
      required this.video,
      required this.transport,
      required this.onOpen,
      required this.onSettings,
      required this.onClose});
  final Widget video, transport;
  final VoidCallback onOpen, onSettings, onClose;

  @override
  State<MiniVideoControls> createState() => _MiniVideoControlsState();
}

class _MiniVideoControlsState extends State<MiniVideoControls> {
  bool _visible = false;
  Timer? _hideTimer;
  Offset? _origin;
  int _pointers = 0;
  bool _gestureMoved = false;

  void _hide() {
    _hideTimer?.cancel();
    if (_visible && mounted) setState(() => _visible = false);
  }

  void _scheduleHide() {
    _hideTimer?.cancel();
    if (_visible && !MediaQuery.accessibleNavigationOf(context)) {
      _hideTimer = Timer(const Duration(seconds: 3), _hide);
    }
  }

  void _toggle() {
    if (_gestureMoved) return;
    setState(() => _visible = !_visible);
    _scheduleHide();
  }

  @override
  void dispose() {
    _hideTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Listener(
        onPointerDown: (event) {
          _hideTimer?.cancel();
          _pointers++;
          if (_pointers == 1) {
            _origin = event.position;
            _gestureMoved = false;
          } else {
            _gestureMoved = true;
            _hide();
          }
        },
        onPointerMove: (event) {
          if (_origin != null &&
              (event.position - _origin!).distance > kTouchSlop) {
            _gestureMoved = true;
            _hide();
          }
        },
        onPointerUp: (_) {
          _pointers = (_pointers - 1).clamp(0, 10);
          if (_pointers == 0) {
            _origin = null;
            _scheduleHide();
          }
        },
        onPointerCancel: (_) {
          _pointers = 0;
          _origin = null;
          _gestureMoved = true;
          _hide();
        },
        child: GestureDetector(
          key: const ValueKey('mini-video-tap-surface'),
          behavior: HitTestBehavior.opaque,
          onTap: _toggle,
          child: AspectRatio(
            aspectRatio: 16 / 9,
            child: Stack(fit: StackFit.expand, children: [
              widget.video,
              ExcludeSemantics(
                excluding: !_visible,
                child: IgnorePointer(
                  ignoring: !_visible,
                  child: AnimatedOpacity(
                    key: const ValueKey('mini-video-controls'),
                    opacity: _visible ? 1 : 0,
                    duration: MediaQuery.disableAnimationsOf(context)
                        ? Duration.zero
                        : const Duration(milliseconds: 150),
                    child: ColoredBox(
                      color: Colors.black.withValues(alpha: .4),
                      child: Stack(children: [
                        Positioned(
                            top: 0,
                            left: 0,
                            right: 0,
                            child: Row(children: [
                              IconButton(
                                  tooltip: '返回播放页',
                                  onPressed: widget.onOpen,
                                  color: Colors.white,
                                  constraints: const BoxConstraints.tightFor(
                                      width: 40, height: 40),
                                  icon:
                                      const Icon(Icons.open_in_full, size: 20)),
                              const Spacer(),
                              IconButton(
                                  tooltip: '播放设置',
                                  onPressed: widget.onSettings,
                                  color: Colors.white,
                                  constraints: const BoxConstraints.tightFor(
                                      width: 40, height: 40),
                                  icon: const Icon(Icons.more_vert, size: 20)),
                              IconButton(
                                  tooltip: '关闭播放',
                                  onPressed: widget.onClose,
                                  color: Colors.white,
                                  constraints: const BoxConstraints.tightFor(
                                      width: 40, height: 40),
                                  icon: const Icon(Icons.close, size: 20)),
                            ])),
                        Positioned(
                            top: 40,
                            bottom: 4,
                            left: 8,
                            right: 8,
                            child: Center(
                                child: FittedBox(
                                    fit: BoxFit.scaleDown,
                                    child: widget.transport))),
                      ]),
                    ),
                  ),
                ),
              ),
            ]),
          ),
        ),
      );
}
