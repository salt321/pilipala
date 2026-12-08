import 'package:get/get.dart';
import '../http/video.dart';
import '../models/offline_media.dart';
import '../models/video/play/url.dart';
import '../utils/storage.dart';
import 'offline_cache_service.dart';
import '../common/widgets/offline_download_options.dart';

typedef PlaylistCacheSource = ({String video, String audio, String quality});

/// Refuse incomplete multi-segment media rather than caching only its first part.
PlaylistCacheSource selectPlaylistCacheSource(PlayUrlModel data) {
  if (data.acceptDesc?.contains('试看') == true) {
    throw const PlaylistCacheFailure('仅提供试看，未缓存为完整视频');
  }
  final segments = data.durl;
  if (segments != null && segments.isNotEmpty) {
    if (segments.length != 1 || (segments.first.url ?? '').isEmpty) {
      throw const PlaylistCacheFailure('暂不支持多段视频缓存');
    }
    return (video: segments.first.url!, audio: '', quality: '默认画质');
  }
  final videos = data.dash?.video ?? <VideoItem>[];
  if (videos.isEmpty) throw const PlaylistCacheFailure('没有可缓存的视频源');
  // API 请求默认 1080P；优先兼容性较好的 AVC，再使用首个可用源。
  final video = videos.firstWhere((v) => v.codecs?.startsWith('avc') == true,
      orElse: () => videos.first);
  final audio = data.dash?.audio;
  final videoUrl = video.baseUrl ?? video.backupUrl ?? '';
  final audioUrl = audio?.isNotEmpty == true
      ? (audio!.first.baseUrl ?? audio.first.backupUrl ?? '')
      : '';
  if (videoUrl.isEmpty || (audio?.isNotEmpty == true && audioUrl.isEmpty)) {
    throw const PlaylistCacheFailure('音视频地址不可用');
  }
  return (video: videoUrl, audio: audioUrl, quality: '${video.height ?? 0}P');
}

class PlaylistCacheFailure implements Exception {
  const PlaylistCacheFailure(this.message);
  final String message;
}

/// One modal owns one sequential task; cancellation never targets other downloads.
class PlaylistCacheTask {
  PlaylistCacheTask(
      {required Iterable<OfflineMediaItem> items,
      required this.isCached,
      required this.isBusy,
      required this.downloadOne,
      required this.cancelDownload,
      this.accountChanges,
      bool Function()? canContinue})
      : items = List.unmodifiable(
            {for (final item in items) item.cacheKey: item}.values),
        _canContinue = canContinue ?? (() => true);
  factory PlaylistCacheTask.production(Iterable<OfflineMediaItem> items,
      {int? quality, bool audioOnly = false}) {
    final cache = OfflineCacheService.instance;
    final account = GStrorage.userInfo.get('userInfoCache')?.mid;
    return PlaylistCacheTask(
        items: items,
        isCached: cache.isDownloaded,
        isBusy: cache.isDownloading,
        cancelDownload: cache.cancel,
        accountChanges: GStrorage.userInfo
            .watch(key: 'userInfoCache')
            .where((event) => event.value?.mid != account)
            .map<void>((_) {}),
        canContinue: () =>
            account == GStrorage.userInfo.get('userInfoCache')?.mid,
        downloadOne: (item, task) async {
          final result = await VideoHttp.videoUrl(
              bvid: item.bvid, cid: item.cid, qn: quality);
          if (task.cancelled || !task.canContinue()) return false;
          if (result['status'] != true) {
            throw const PlaylistCacheFailure('获取地址失败，请检查网络或视频权限');
          }
          final data = result['data'] as PlayUrlModel;
          final PlaylistCacheSource source;
          if (quality != null || audioOnly) {
            final choices = offlineDownloadOptions(data).where((choice) =>
                audioOnly
                    ? choice.audioOnly
                    : !choice.audioOnly && choice.quality == quality);
            if (choices.isEmpty) {
              throw const PlaylistCacheFailure('此视频不提供所选下载版本');
            }
            final choice = choices.first;
            source = (
              video: choice.video,
              audio: choice.audio,
              quality: choice.label
            );
          } else {
            source = selectPlaylistCacheSource(data);
          }
          return cache.download(
              bvid: item.bvid,
              cid: item.cid,
              title: item.title,
              ownerName: item.ownerName,
              coverUrl: '',
              videoUrl: source.video,
              audioUrl: source.audio,
              qualityLabel: source.quality,
              durationSeconds: item.durationSeconds,
              audioOnly: audioOnly,
              shouldCancel: () => task.cancelled || !task.canContinue(),
              onStarted: () => task._ownedKey = item.cacheKey);
        });
  }
  final List<OfflineMediaItem> items;
  final bool Function(String) isCached;
  final bool Function(String) isBusy;
  final Future<bool> Function(OfflineMediaItem, PlaylistCacheTask) downloadOne;
  final void Function(String) cancelDownload;
  final bool Function() _canContinue;
  bool canContinue() => !_accountInvalidated && _canContinue();
  final Stream<void>? accountChanges;
  final running = false.obs;
  final currentTitle = ''.obs;
  final completed = 0.obs;
  final skipped = 0.obs;
  final processed = 0.obs;
  final failures = <String>[].obs;
  bool cancelled = false;
  bool _started = false;
  bool _accountInvalidated = false;
  String? _ownedKey;
  final Set<String> _finishedKeys = {};

  /// Retry within this dialog session; partial files restart via the downloader.
  Future<void> retryUnfinished() async {
    if (running.value || _accountInvalidated || !canContinue()) return;
    cancelled = false;
    _started = false;
    processed.value = 0;
    completed.value = 0;
    skipped.value = 0;
    failures.clear();
    await run();
  }

  void cancel() {
    cancelled = true;
    final key = _ownedKey;
    if (key != null) cancelDownload(key);
  }

  Future<void> run() async {
    if (_started) return;
    _started = true;
    running.value = true;
    final subscription = accountChanges?.listen((_) {
      _accountInvalidated = true;
      failures.add('账号已变化，旧任务已停止；请关闭后重新发起缓存');
      cancel();
    });
    try {
      for (final item in items) {
        if (cancelled || !canContinue()) {
          cancel();
          break;
        }
        currentTitle.value = item.title;
        try {
          if (_finishedKeys.contains(item.cacheKey) ||
              isCached(item.cacheKey)) {
            skipped.value++;
          } else if (isBusy(item.cacheKey)) {
            failures.add('${item.title}：其他任务正在下载，请稍后重试');
          } else if (await downloadOne(item, this)) {
            _finishedKeys.add(item.cacheKey);
            completed.value++;
          } else if (!cancelled && canContinue()) {
            failures.add('${item.title}：未完成，请重试');
          }
        } on OfflineStorageFullException {
          failures.add('${item.title}：存储空间不足，请清理空间后重试');
          cancel();
        } on PlaylistCacheFailure catch (error) {
          if (!cancelled) failures.add('${item.title}：${error.message}');
        } catch (_) {
          if (!cancelled) failures.add('${item.title}：缓存失败，请检查网络和存储空间');
        } finally {
          _ownedKey = null;
          processed.value++;
        }
      }
      if (!canContinue()) cancel();
    } finally {
      await subscription?.cancel();
      running.value = false;
    }
  }
}
