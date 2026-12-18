import 'dart:async';
import 'dart:ui' show FramePhase, FrameTiming;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/widgets.dart';

import '../common/widgets/video_card_v.dart';

/// Observes the initial, stationary grid without requesting extra frames or
/// resolving images again. Release engines deliver frame timings in batches.
class CoverMetrics {
  CoverMetrics(this._grid, this._count, this._source, this._startMicros) {
    _binding.addTimingsCallback(_timings);
    _binding.addPostFrameCallback(_sample);
    _timeout = Timer(const Duration(seconds: 6), _expire);
    _report('target', _now);
  }

  final _binding = WidgetsBinding.instance;
  BuildContext? _grid;
  final int _count;
  final String _source;
  final int _startMicros;
  final _pending = <int, List<String>>{};
  late final Timer _timeout;
  bool _first = false;
  bool _all = false;
  int get _now => DateTime.now().microsecondsSinceEpoch;

  void _report(String name, int micros) {
    final elapsed = (micros - _startMicros) ~/ 1000;
    // No URLs, identifiers or image bytes in performance logs.
    // ignore: avoid_print
    print(
        'PiliStartup stage=${_source}_cover_$name elapsed_ms=$elapsed count=$_count');
  }

  // The asset placeholder and the decoded network image can both be painted
  // during the fade. Only count RawImage below the network provider.
  double _opacity(Element card) {
    double result = 0;
    void visit(Element node, bool network, double alpha) {
      final widget = node.widget;
      if (widget is Image) {
        final provider = widget.image;
        network = (provider is ResizeImage ? provider.imageProvider : provider)
            is CachedNetworkImageProvider;
        if (!network) return;
      }
      if (network && widget is FadeTransition) {
        alpha *= widget.opacity.value;
      }
      if (network && widget is RawImage && widget.image != null) {
        result = alpha;
        return;
      }
      node.visitChildren((child) {
        if (result == 0) visit(child, network, alpha);
      });
    }

    visit(card, false, 1);
    return result;
  }

  void _sample(Duration _) {
    final grid = _grid;
    if (grid == null) return;
    if (!grid.mounted) {
      interrupt();
      return;
    }
    int cards = 0, visible = 0, opaque = 0;
    void visit(Element node) {
      if (cards >= _count) return;
      if (node.widget is VideoCardV) {
        cards++;
        final alpha = _opacity(node);
        if ((alpha * 255).round() > 0) visible++;
        if (alpha >= 1) opaque++;
      } else {
        node.visitChildren(visit);
      }
    }

    grid.visitChildElements(visit);
    final frame = _binding.platformDispatcher.frameData.frameNumber;
    void mark(String stage) => (_pending[frame] ??= []).add(stage);
    if (!_first && visible > 0) {
      _first = true;
      mark('first');
    }
    if (!_all && visible == _count) {
      _all = true;
      mark('all');
    }
    if (opaque == _count) {
      mark('opaque');
      _grid = null;
    } else {
      _binding.addPostFrameCallback(_sample);
    }
  }

  void _timings(List<FrameTiming> timings) {
    for (final timing in timings) {
      final stages = _pending.remove(timing.frameNumber);
      if (stages == null) continue;
      for (final stage in stages) {
        _report(stage,
            timing.timestampInMicroseconds(FramePhase.rasterFinishWallTime));
      }
    }
    if (_grid == null && _pending.isEmpty) _close();
  }

  void interrupt() {
    if (_grid == null) return;
    _report('interrupted', _now);
    _grid = null;
    if (_pending.isEmpty) _close();
  }

  void _expire() {
    _report('timeout', _now);
    _close();
  }

  void _close() {
    _grid = null;
    _pending.clear();
    _timeout.cancel();
    _binding.removeTimingsCallback(_timings);
  }
}
