import 'offline_media.dart';

/// Stable video identity, independent of downloaded files or expiring URLs.
class PlaylistVideo {
  const PlaylistVideo(
      {required this.bvid,
      required this.cid,
      required this.title,
      this.ownerName = '',
      this.durationSeconds = 0});
  final String bvid;
  final int cid;
  final String title;
  final String ownerName;
  final int durationSeconds;
  String get key => OfflineMediaItem.makeCacheKey(bvid, cid);

  factory PlaylistVideo.fromJson(Map<String, dynamic> json) {
    final bvid = json['bvid'];
    final cid = json['cid'];
    if (bvid is! String ||
        !RegExp(r'^BV[0-9A-Za-z]{10}$').hasMatch(bvid) ||
        cid is! int ||
        cid <= 0) {
      throw const FormatException('Invalid playlist video identity');
    }
    return PlaylistVideo(
        bvid: bvid,
        cid: cid,
        title: json['title'] as String? ?? bvid,
        ownerName: json['ownerName'] as String? ?? '',
        durationSeconds: json['durationSeconds'] as int? ?? 0);
  }
  Map<String, dynamic> toJson() => {
        'bvid': bvid,
        'cid': cid,
        'title': title,
        'ownerName': ownerName,
        'durationSeconds': durationSeconds
      };

  // Adapter for the existing editor and queue; empty paths never imply a cache.
  OfflineMediaItem toMedia() => OfflineMediaItem(
      cacheKey: key,
      bvid: bvid,
      cid: cid,
      title: title,
      ownerName: ownerName,
      coverPath: '',
      videoPath: '',
      audioPath: '',
      qualityLabel: '在线播放',
      durationSeconds: durationSeconds,
      sizeBytes: 0,
      createdAt: DateTime.fromMillisecondsSinceEpoch(0));
}
