import 'package:flutter/widgets.dart';
import 'cover_metrics.dart';

/// Process-local milestones relative to Dart main, not Android process creation.
class StartupMetrics {
  static final _clock = Stopwatch();
  static int? _requestStart;
  static bool _cardsScheduled = false;
  static bool _cacheScheduled = false;
  static bool _ready = false;
  static CoverMetrics? _covers;
  static late int _startMicros;

  static void start() {
    _startMicros = DateTime.now().microsecondsSinceEpoch;
    _clock.start();
  }

  static void _report(String stage, {int? since}) {
    final now = _clock.elapsedMilliseconds;
    final duration = since == null ? '' : ' duration_ms=${now - since}';
    // Release builds must expose only fixed stage names and numeric timings.
    // ignore: avoid_print
    print('PiliStartup stage=$stage elapsed_ms=$now$duration');
  }

  static Future<void> measureDatabase(
      Future<void> Function() initialize) async {
    final start = _clock.elapsedMilliseconds;
    await initialize();
    _report('database', since: start);
  }

  static void trackFirstFrame() {
    WidgetsBinding.instance.waitUntilFirstFrameRasterized.then((_) {
      _report('first_raster');
    });
  }

  static Future<dynamic> measureFeed(Future<dynamic> Function() request) async {
    if (!_clock.isRunning || _requestStart != null) return request();
    _requestStart = _clock.elapsedMilliseconds;
    _report('feed_start');
    try {
      final result = await request();
      _ready = result is Map &&
          result['status'] == true &&
          result['data'] is List &&
          (result['data'] as List).isNotEmpty;
      _report(_ready ? 'feed_ready' : 'feed_empty_or_failed',
          since: _requestStart);
      return result;
    } catch (_) {
      _report('feed_error', since: _requestStart);
      rethrow;
    }
  }

  /// Marks Flutter frame submission, not image download or physical display.
  static void trackCardsFrame(
      {bool cached = false, BuildContext? grid, int visible = 0}) {
    if (_requestStart == null || _cardsScheduled) return;
    if (cached ? _cacheScheduled : !_ready) return;
    _covers?.interrupt();
    if (grid != null && visible > 0) {
      _covers =
          CoverMetrics(grid, visible, cached ? 'cache' : 'fresh', _startMicros);
    }
    if (cached) {
      _cacheScheduled = true;
      WidgetsBinding.instance
          .addPostFrameCallback((_) => _report('cache_frame'));
      return;
    }
    _cardsScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) => _report('cards_frame'));
  }
}
