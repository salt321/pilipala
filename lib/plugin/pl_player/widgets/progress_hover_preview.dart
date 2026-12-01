import 'dart:math' as math;
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:pilipala/http/video_preview.dart';

/// Overlay avoids the animated control bar's ClipRect; never seeks the player.
class ProgressHoverPreview extends StatefulWidget {
  const ProgressHoverPreview(
      {super.key,
      required this.bvid,
      required this.cid,
      required this.duration,
      required this.enabled,
      required this.child,
      this.loadPreview = VideoPreview.load});
  final String bvid;
  final int cid;
  final Duration duration;
  final bool enabled;
  final Widget child;
  final Future<VideoPreview> Function(String, int, CancelToken) loadPreview;
  @override
  State<ProgressHoverPreview> createState() => _ProgressHoverPreviewState();
}

class _ProgressHoverPreviewState extends State<ProgressHoverPreview> {
  final _overlay = OverlayPortalController();
  final _token = CancelToken();
  VideoPreview? _data;
  bool _loading = false;
  bool _failed = false;
  double _fraction = 0;

  Future<void> _load() async {
    if (_loading || _data != null) return;
    setState(() {
      _loading = true;
      _failed = false;
    });
    try {
      final data = await widget.loadPreview(widget.bvid, widget.cid, _token);
      if (mounted) setState(() => _data = data);
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _move(Offset position) {
    final box = context.findRenderObject() as RenderBox;
    if (!widget.enabled || box.size.width <= 0) return;
    setState(() => _fraction = (position.dx / box.size.width).clamp(0, 1));
    _overlay.show();
  }

  @override
  void didUpdateWidget(covariant ProgressHoverPreview oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.enabled) _overlay.hide();
  }

  @override
  void dispose() {
    _token.cancel('Preview disposed');
    super.dispose();
  }

  Widget _preview(BuildContext overlayContext) {
    final box = context.findRenderObject() as RenderBox;
    final origin = box.localToGlobal(Offset.zero);
    final screen = MediaQuery.sizeOf(overlayContext);
    final width = math.min(192.0, math.max(1.0, screen.width - 16));
    final seconds = (_fraction * widget.duration.inSeconds).floor();
    final data = _data;
    final height =
        (data == null ? width * 9 / 16 : width * data.height / data.width)
            .clamp(60.0, 160.0);
    final left = (origin.dx + box.size.width * _fraction - width / 2)
        .clamp(8.0, math.max(8.0, screen.width - width - 8))
        .toDouble();
    return Positioned(
      left: left,
      top: math.max(8, origin.dy - height - 42),
      width: width,
      child: IgnorePointer(
          child: Material(
        color: const Color(0xEE202020),
        elevation: 6,
        borderRadius: BorderRadius.circular(6),
        clipBehavior: Clip.antiAlias,
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          SizedBox(
              width: width,
              height: height,
              child: data != null
                  ? _frame(data, seconds, width, height)
                  : Center(
                      child: Text(_failed ? '预览暂不可用\n移开后重试' : '正在加载预览…',
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                              color: Colors.white70, fontSize: 12)))),
          Padding(
              padding: const EdgeInsets.symmetric(vertical: 5),
              child: Text(
                  '${seconds ~/ 60}:${(seconds % 60).toString().padLeft(2, '0')}',
                  style: const TextStyle(color: Colors.white, fontSize: 12))),
        ]),
      )),
    );
  }

  Widget _frame(VideoPreview data, int seconds, double width, double height) {
    final frame = data.frameAt(seconds);
    final cells = data.columns * data.rows;
    final cell = frame % cells;
    return ClipRect(
        child: Stack(children: [
      Positioned(
          left: -(cell % data.columns) * width,
          top: -(cell ~/ data.columns) * height,
          width: width * data.columns,
          height: height * data.rows,
          child: Image.network(
            data.images[frame ~/ cells],
            fit: BoxFit.fill,
            errorBuilder: (_, __, ___) => Stack(children: [
              Positioned(
                  left: (cell % data.columns) * width,
                  top: (cell ~/ data.columns) * height,
                  width: width,
                  height: height,
                  child: const Center(
                      child: Text('预览图片加载失败',
                          style:
                              TextStyle(color: Colors.white70, fontSize: 12)))),
            ]),
          )),
    ]));
  }

  @override
  Widget build(BuildContext context) => OverlayPortal(
        controller: _overlay,
        overlayChildBuilder: _preview,
        child: MouseRegion(
          onEnter: (event) {
            if (widget.enabled) {
              _move(event.localPosition);
              _load();
            }
          },
          onHover: (event) => _move(event.localPosition),
          onExit: (_) => _overlay.hide(),
          child: widget.child,
        ),
      );
}
