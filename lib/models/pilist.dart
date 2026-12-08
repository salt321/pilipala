import 'dart:convert';
import 'offline_media.dart';
import 'offline_playlist.dart';
import 'playlist_video.dart';

/// Portable allowlisted metadata, never local paths or account state.
class Pilist {
  const Pilist(this.name, this.mode, this.videos);
  static const maxBytes = 2 * 1024 * 1024;
  static const maxItems = 10000;
  final String name;
  final OfflinePlayMode mode;
  final List<PlaylistVideo> videos;

  factory Pilist.fromPlaylist(
      OfflinePlaylist playlist, Iterable<OfflineMediaItem> media) {
    final cached = {for (final item in media) item.cacheKey: item};
    final videos = <PlaylistVideo>[];
    for (final key in playlist.cacheKeys) {
      final item = cached[key];
      final video = playlist.videos[key] ??
          (item == null
              ? null
              : PlaylistVideo(
                  bvid: item.bvid,
                  cid: item.cid,
                  title: item.title,
                  ownerName: item.ownerName,
                  durationSeconds: item.durationSeconds));
      if (video == null) throw const FormatException('部分旧缓存缺少在线视频信息，无法完整分享');
      videos.add(video);
    }
    return Pilist.decode(
        Pilist(playlist.name, playlist.playMode, videos).encode());
  }

  List<int> encode() {
    final bytes = utf8.encode(jsonEncode({
      'format': 'pilist',
      'version': 1,
      'name': name,
      'playMode': mode.name,
      'videos': videos.map((v) => v.toJson()).toList(),
    }));
    if (bytes.length > maxBytes) throw const FormatException('列表文件超过 2 MiB');
    return bytes;
  }

  factory Pilist.decode(List<int> bytes) {
    if (bytes.length > maxBytes) throw const FormatException('列表文件超过 2 MiB');
    final dynamic data;
    try {
      data = jsonDecode(utf8.decode(bytes));
    } catch (_) {
      throw const FormatException('不是有效的 .pilist 文件');
    }
    if (data is! Map || data['format'] != 'pilist' || data['version'] != 1) {
      throw const FormatException('不支持的播放列表格式或版本');
    }
    String text(Object? value, int max) {
      if (value is! String ||
          value.length > max ||
          RegExp(r'[\x00-\x08\x0B\x0C\x0E-\x1F]').hasMatch(value)) {
        throw const FormatException('列表文本字段无效');
      }
      return value;
    }

    final name = text(data['name'], 80).trim();
    if (name.isEmpty) throw const FormatException('列表名称不能为空');
    final modes =
        OfflinePlayMode.values.where((mode) => mode.name == data['playMode']);
    if (modes.isEmpty) throw const FormatException('播放模式无效');
    final entries = data['videos'];
    if (entries is! List || entries.length > maxItems) {
      throw const FormatException('列表项目数量无效或超过 10000 项');
    }
    final videos = <String, PlaylistVideo>{};
    for (final entry in entries) {
      if (entry is! Map) throw const FormatException('视频项目无效');
      final duration = entry['durationSeconds'];
      if (duration is! int || duration < 0 || duration > 31536000) {
        throw const FormatException('视频时长无效');
      }
      final video = PlaylistVideo.fromJson({
        'bvid': entry['bvid'],
        'cid': entry['cid'],
        'title': text(entry['title'], 500),
        'ownerName': text(entry['ownerName'], 100),
        'durationSeconds': duration,
      });
      videos.putIfAbsent(video.key, () => video);
    }
    return Pilist(name, modes.first, List.unmodifiable(videos.values));
  }
}
