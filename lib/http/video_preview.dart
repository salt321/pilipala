import 'package:dio/dio.dart';
import 'init.dart';

/// Bilibili storyboard metadata, not frame-accurate decoded video.
class VideoPreview {
  VideoPreview._(this.times, this.images, this.columns, this.rows, this.width,
      this.height);
  final List<int> times;
  final List<String> images;
  final int columns, rows, width, height;

  factory VideoPreview.fromJson(Map data) {
    int dimension(String key) {
      final value = data[key];
      if (value is! int || value <= 0 || value > 4096) {
        throw const FormatException('Invalid preview dimensions');
      }
      return value;
    }

    final columns = dimension('img_x_len');
    final rows = dimension('img_y_len');
    final width = dimension('img_x_size');
    final height = dimension('img_y_size');
    if (columns * width > 16384 || rows * height > 16384) {
      throw const FormatException('Preview image too large');
    }
    final rawImages = data['image'];
    final rawTimes = data['index'];
    if (rawImages is! List ||
        rawImages.isEmpty ||
        rawImages.length > 1000 ||
        rawTimes is! List ||
        rawTimes.length < 2 ||
        rawTimes.length > 100000) {
      throw const FormatException('Missing preview index');
    }
    final images = rawImages.map((value) {
      final uri = Uri.tryParse(value is String ? value : '');
      if (uri == null ||
          !(uri.host.endsWith('.hdslb.com')) ||
          (uri.hasScheme && uri.scheme != 'https' && uri.scheme != 'http')) {
        throw const FormatException('Invalid preview host');
      }
      return uri.replace(scheme: 'https').toString();
    }).toList(growable: false);
    // The first index entry is a sentinel; frame zero starts at index[1].
    final times = <int>[];
    for (final value in rawTimes.skip(1)) {
      if (value is! int ||
          value < 0 ||
          (times.isNotEmpty && value < times.last)) {
        throw const FormatException('Invalid preview timestamps');
      }
      times.add(value);
    }
    if (times.length > images.length * columns * rows) {
      throw const FormatException('Incomplete preview sheets');
    }
    return VideoPreview._(List.unmodifiable(times), List.unmodifiable(images),
        columns, rows, width, height);
  }

  /// Selects the last available snapshot at or before the requested time.
  int frameAt(int seconds) {
    var low = 0;
    var high = times.length;
    while (low < high) {
      final mid = (low + high) ~/ 2;
      if (times[mid] <= seconds) {
        low = mid + 1;
      } else {
        high = mid;
      }
    }
    return (low - 1).clamp(0, times.length - 1);
  }

  static Future<VideoPreview> load(
      String bvid, int cid, CancelToken token) async {
    if (!RegExp(r'^BV[0-9A-Za-z]+$').hasMatch(bvid) || cid <= 0) {
      throw const FormatException('Missing video identity');
    }
    final response = await Request().get(
        'https://api.bilibili.com/x/player/videoshot',
        data: {'bvid': bvid, 'cid': cid, 'index': 1},
        cancelToken: token);
    final body = response.data;
    if (body is! Map || body['code'] != 0 || body['data'] is! Map) {
      throw const FormatException('Preview unavailable');
    }
    return VideoPreview.fromJson(body['data'] as Map);
  }
}
