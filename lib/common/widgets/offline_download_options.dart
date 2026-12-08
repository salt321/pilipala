import 'package:flutter/material.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:pilipala/http/video.dart';
import 'package:pilipala/models/offline_media.dart';
import 'package:pilipala/models/video/play/quality.dart';
import 'package:pilipala/models/video/play/url.dart';
import 'package:pilipala/services/offline_cache_service.dart';
import 'package:pilipala/utils/storage.dart';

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

Future<void> showOfflineDownloadOptions(
    BuildContext context, OfflineMediaItem item,
    {int? preferredQuality, String coverUrl = ''}) async {
  final account = GStrorage.userInfo.get('userInfoCache')?.mid;
  final cache = OfflineCacheService.instance;
  Future<PlayUrlModel> load() async {
    final result =
        await VideoHttp.videoUrl(bvid: item.bvid, cid: item.cid, qn: 127);
    if (result['status'] != true) throw StateError('无法获取下载选项');
    return result['data'] as PlayUrlModel;
  }

  var future = load();
  PlayUrlModel? loaded;
  final option = await showModalBottomSheet<OfflineDownloadOption>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (context) => StatefulBuilder(
          builder: (context, setState) => SizedBox(
              height: MediaQuery.sizeOf(context).height * 0.55,
              child: Column(children: [
                const Padding(padding: EdgeInsets.all(16), child: Text('下载版本')),
                if (cache.isDownloaded(item.cacheKey))
                  const Padding(
                      padding: EdgeInsets.symmetric(horizontal: 16),
                      child:
                          Text('下载成功后替换原缓存', style: TextStyle(fontSize: 12))),
                Expanded(
                    child: FutureBuilder<PlayUrlModel>(
                        future: future,
                        builder: (context, snapshot) {
                          if (snapshot.connectionState !=
                              ConnectionState.done) {
                            return const Center(
                                child: CircularProgressIndicator());
                          }
                          List<OfflineDownloadOption>? options;
                          if (snapshot.hasData) {
                            try {
                              options = offlineDownloadOptions(snapshot.data!);
                            } catch (_) {
                              options = null;
                            }
                          }
                          if (options == null) {
                            return Center(
                                child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                  const Text('无法获取可下载版本，请检查网络或视频权限'),
                                  TextButton(
                                      onPressed: () =>
                                          setState(() => future = load()),
                                      child: const Text('重试')),
                                ]));
                          }
                          loaded = snapshot.data;
                          return ListView.builder(
                              itemCount: options.length,
                              itemBuilder: (context, index) {
                                final choice = options![index];
                                return ListTile(
                                  leading: Icon(choice.audioOnly
                                      ? Icons.headphones
                                      : Icons.video_file_outlined),
                                  title: Text(choice.label),
                                  trailing:
                                      choice.quality == preferredQuality &&
                                              !choice.audioOnly
                                          ? const Icon(Icons.check)
                                          : null,
                                  onTap: () => Navigator.pop(context, choice),
                                );
                              });
                        })),
                TextButton(
                    onPressed: () => Navigator.pop(context),
                    child: const Text('取消')),
              ]))));
  if (option == null) return;
  if (GStrorage.userInfo.get('userInfoCache')?.mid != account) {
    SmartDialog.showToast('账号已变化，请重新选择下载版本');
    return;
  }
  try {
    final saved = await cache.download(
      bvid: item.bvid,
      cid: item.cid,
      title: item.title,
      ownerName: item.ownerName,
      coverUrl: coverUrl,
      videoUrl: option.video,
      audioUrl: option.audio,
      qualityLabel: option.label,
      durationSeconds: item.durationSeconds > 0
          ? item.durationSeconds
          : (loaded?.timeLength ?? 0) ~/ 1000,
      audioOnly: option.audioOnly,
      replaceExisting: true,
    );
    if (saved) SmartDialog.showToast('已保存到离线缓存');
  } catch (error) {
    SmartDialog.showToast(OfflineCacheService.isStorageFull(error)
        ? '空间不足，下载未完成'
        : '下载未完成，请检查网络或存储空间后重试');
  }
}
