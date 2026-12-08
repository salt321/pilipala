import 'package:pilipala/models/video/play/quality.dart';
import 'package:pilipala/models/video/play/url.dart';

class OfflineDownloadOption {
  const OfflineDownloadOption(this.label, this.video, this.audio,
      {this.audioOnly = false, this.quality});
  final String label, video, audio;
  final bool audioOnly;
  final int? quality;
}

List<OfflineDownloadOption> offlineDownloadOptions(PlayUrlModel data) {
  if (data.acceptDesc?.any((e) => e.toString().contains('试看')) == true) {
    throw StateError('仅提供试看，不能缓存为完整视频');
  }
  String address(String? primary, String? backup) {
    for (final value in [primary, backup]) {
      final uri = Uri.tryParse(value ?? '');
      if (uri != null &&
          uri.hasAuthority &&
          (uri.scheme == 'https' || uri.scheme == 'http')) {
        return uri.toString();
      }
    }
    return '';
  }

  final audios = data.dash?.audio ?? <AudioItem>[];
  final audio = audios
      .map((a) => address(a.baseUrl, a.backupUrl))
      .firstWhere((url) => url.isNotEmpty, orElse: () => '');
  final videos = <int, VideoItem>{};
  for (final video in data.dash?.video ?? <VideoItem>[]) {
    if (video.id == null || address(video.baseUrl, video.backupUrl).isEmpty) {
      continue;
    }
    if (!videos.containsKey(video.id) ||
        video.codecs?.startsWith('avc') == true) {
      videos[video.id!] = video;
    }
  }
  final qualities = videos.keys.toList()..sort((a, b) => b.compareTo(a));
  final result = <OfflineDownloadOption>[
    for (final quality in qualities)
      OfflineDownloadOption(
        videos[quality]!.quality?.description as String? ??
            '${videos[quality]!.height ?? 0}P',
        address(videos[quality]!.baseUrl, videos[quality]!.backupUrl),
        audio,
        quality: quality,
      ),
  ];
  if (result.isEmpty && data.durl?.length == 1) {
    final url = address(data.durl!.single.url, null);
    if (url.isNotEmpty) {
      result.add(OfflineDownloadOption('视频', url, '', quality: data.quality));
    }
  }
  if (audio.isNotEmpty) {
    result.add(OfflineDownloadOption('仅音频', '', audio, audioOnly: true));
  }
  if (result.isEmpty) throw StateError('没有可下载的完整媒体源');
  return result;
}
