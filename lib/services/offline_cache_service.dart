import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pilipala/http/constants.dart';
import 'package:pilipala/models/offline_media.dart';
import 'package:pilipala/services/offline_playlist_service.dart';
import 'package:pilipala/utils/storage.dart';

class OfflineStorageFullException implements Exception {
  const OfflineStorageFullException();
}

class OfflineCacheService {
  OfflineCacheService._();

  /// Isolated filesystem root for download/replacement regression tests.
  OfflineCacheService.forTesting(Directory root) : _rootDirectory = root;

  static final OfflineCacheService instance = OfflineCacheService._();

  /// Null means unsupported/unavailable, never an assumed capacity.
  Future<int?> availableBytes() async {
    if (!Platform.isAndroid) return null;
    try {
      return await const MethodChannel('pilipala/storage')
          .invokeMethod<int>('availableBytes');
    } on PlatformException {
      return null;
    } on MissingPluginException {
      return null;
    }
  }

  static bool isStorageFull(Object error) {
    if (error is OfflineStorageFullException) return true;
    if (error is FileSystemException) return error.osError?.errorCode == 28;
    if (error is DioException && error.error != null && error.error != error) {
      return isStorageFull(error.error!);
    }
    return false;
  }

  static const int _maxAttempts = 5;
  static const String _manifestName = 'manifest.json';
  static const Map<String, String> _downloadHeaders = {
    'user-agent':
        'Mozilla/5.0 (Macintosh; Intel Mac OS X 13_3_1) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/16.4 Safari/605.1.15',
    'referer': HttpString.baseUrl,
  };

  final Dio _dio = Dio();
  final RxMap<String, double> activeProgress = <String, double>{}.obs;
  final RxSet<String> completedKeys = <String>{}.obs;
  final RxInt revision = 0.obs;
  final Map<String, CancelToken> _cancelTokens = {};

  Directory? _rootDirectory;
  Future<void>? _initialization;

  bool isDownloading(String cacheKey) => activeProgress.containsKey(cacheKey);

  bool isDownloaded(String cacheKey) => completedKeys.contains(cacheKey);

  double progressOf(String cacheKey) => activeProgress[cacheKey] ?? 0;

  Future<void> ensureInitialized() {
    return _initialization ??= _loadCompletedKeys();
  }

  Future<Directory> _getRootDirectory() async {
    if (_rootDirectory != null) return _rootDirectory!;
    final Directory documents = await getApplicationDocumentsDirectory();
    final Directory root = Directory(
      '${documents.path}${Platform.pathSeparator}offline_media',
    );
    await root.create(recursive: true);
    _rootDirectory = root;
    return root;
  }

  Future<void> _loadCompletedKeys() async {
    final Directory root = await _getRootDirectory();
    // Recover a crash between moving the old cache aside and installing the new.
    await for (final entity in root.list()) {
      if (entity is Directory && entity.path.endsWith('.previous')) {
        final target =
            Directory(entity.path.substring(0, entity.path.length - 9));
        if (await target.exists()) {
          await entity.delete(recursive: true);
        } else {
          await entity.rename(target.path);
        }
      }
    }
    final Set<String> keys = {};
    await for (final FileSystemEntity entity in root.list()) {
      if (entity is! Directory) {
        continue;
      }
      if (entity.path.endsWith('.downloading')) {
        await entity.delete(recursive: true);
        continue;
      }
      final File manifest = File(
        '${entity.path}${Platform.pathSeparator}$_manifestName',
      );
      if (!await manifest.exists()) continue;
      try {
        final Map<String, dynamic> json =
            jsonDecode(await manifest.readAsString()) as Map<String, dynamic>;
        final OfflineMediaItem item = OfflineMediaItem.fromJson(json);
        final bool hasVideo = await File(item.videoPath).exists();
        final bool hasRequiredAudio =
            !item.hasAudio || await File(item.audioPath).exists();
        if (hasVideo && hasRequiredAudio) keys.add(item.cacheKey);
      } catch (_) {
        // 损坏或不完整的缓存不加入已完成索引。
      }
    }
    completedKeys.assignAll(keys);
  }

  Future<bool> download({
    required String bvid,
    required int cid,
    required String title,
    required String ownerName,
    required String coverUrl,
    required String videoUrl,
    required String audioUrl,
    required String qualityLabel,
    required int durationSeconds,
    bool audioOnly = false,
    bool replaceExisting = false,
    bool Function()? shouldCancel,
    void Function()? onStarted,
  }) async {
    final account = GStrorage.userInfo.get('userInfoCache')?.mid;
    final key = OfflineMediaItem.makeCacheKey(bvid, cid);
    var invalidated = false;
    var owned = false;
    // Inspect each event, including A -> B -> A, not only the final account.
    final subscription =
        GStrorage.userInfo.watch(key: 'userInfoCache').listen((event) {
      if (event.value?.mid != account) {
        invalidated = true;
        if (owned) cancel(key);
      }
    });
    try {
      return await _downloadForAccount(
        bvid: bvid,
        cid: cid,
        title: title,
        ownerName: ownerName,
        coverUrl: coverUrl,
        videoUrl: videoUrl,
        audioUrl: audioUrl,
        qualityLabel: qualityLabel,
        durationSeconds: durationSeconds,
        audioOnly: audioOnly,
        replaceExisting: replaceExisting,
        shouldCancel: () =>
            invalidated ||
            GStrorage.userInfo.get('userInfoCache')?.mid != account ||
            shouldCancel?.call() == true,
        onStarted: () {
          owned = true;
          onStarted?.call();
        },
      );
    } finally {
      owned = false;
      await subscription.cancel();
    }
  }

  Future<bool> _downloadForAccount({
    required String bvid,
    required int cid,
    required String title,
    required String ownerName,
    required String coverUrl,
    required String videoUrl,
    required String audioUrl,
    required String qualityLabel,
    required int durationSeconds,
    bool audioOnly = false,
    bool replaceExisting = false,
    bool Function()? shouldCancel,
    void Function()? onStarted,
  }) async {
    await ensureInitialized();
    if (shouldCancel?.call() == true) return false;
    final String cacheKey = OfflineMediaItem.makeCacheKey(bvid, cid);
    if (!RegExp(r'^BV[0-9A-Za-z]+$').hasMatch(bvid) || cid <= 0) {
      throw ArgumentError('无效的视频标识');
    }
    if (isDownloaded(cacheKey) && !replaceExisting) return true;
    if (isDownloading(cacheKey)) throw StateError('此视频正在下载');
    final primaryUrl = audioOnly ? audioUrl : videoUrl;
    if (primaryUrl.isEmpty) throw StateError('所选媒体没有可下载的地址');

    final Directory root = await _getRootDirectory();
    final Directory finalDirectory = Directory(
      '${root.path}${Platform.pathSeparator}$cacheKey',
    );
    final Directory temporaryDirectory = Directory(
      '${root.path}${Platform.pathSeparator}$cacheKey.downloading',
    );
    // Recheck after awaiting the root path, then reserve before further IO.
    if (isDownloading(cacheKey) || shouldCancel?.call() == true) return false;
    final CancelToken cancelToken = CancelToken();
    _cancelTokens[cacheKey] = cancelToken;
    activeProgress[cacheKey] = 0;

    try {
      onStarted?.call();
      if (shouldCancel?.call() == true) cancelToken.cancel('Batch cancelled');
      if (await temporaryDirectory.exists()) {
        await temporaryDirectory.delete(recursive: true);
      }
      await temporaryDirectory.create(recursive: true);
      final File temporaryVideo = File(
        '${temporaryDirectory.path}${Platform.pathSeparator}video.cache',
      );
      final bool hasAudio = !audioOnly && audioUrl.isNotEmpty;
      await _downloadFileWithRetry(
        url: primaryUrl,
        destination: temporaryVideo,
        cancelToken: cancelToken,
        onProgress: (received, total) {
          final double fraction = total > 0 ? received / total : 0;
          activeProgress[cacheKey] = fraction * (hasAudio ? 0.8 : 1);
        },
      );

      File? temporaryAudio;
      if (hasAudio) {
        temporaryAudio = File(
          '${temporaryDirectory.path}${Platform.pathSeparator}audio.cache',
        );
        await _downloadFileWithRetry(
          url: audioUrl,
          destination: temporaryAudio,
          cancelToken: cancelToken,
          onProgress: (received, total) {
            final double fraction = total > 0 ? received / total : 0;
            activeProgress[cacheKey] = 0.8 + fraction * 0.2;
          },
        );
      }

      String coverPath = '';
      if (coverUrl.isNotEmpty && !cancelToken.isCancelled) {
        final File temporaryCover = File(
          '${temporaryDirectory.path}${Platform.pathSeparator}cover.cache',
        );
        try {
          await _downloadFileWithRetry(
            url: coverUrl.startsWith('//') ? 'https:$coverUrl' : coverUrl,
            destination: temporaryCover,
            cancelToken: cancelToken,
            onProgress: (_, __) {},
          );
          coverPath =
              '${finalDirectory.path}${Platform.pathSeparator}cover.cache';
        } catch (_) {
          if (cancelToken.isCancelled) rethrow;
        }
      }

      if (coverPath.isEmpty) {
        final previousCover =
            File('${finalDirectory.path}${Platform.pathSeparator}cover.cache');
        if (await previousCover.exists()) {
          await previousCover.copy(
              '${temporaryDirectory.path}${Platform.pathSeparator}cover.cache');
          coverPath = previousCover.path;
        }
      }

      final int videoBytes = await temporaryVideo.length();
      final int audioBytes =
          temporaryAudio == null ? 0 : await temporaryAudio.length();
      if (videoBytes == 0 || (hasAudio && audioBytes == 0)) {
        throw StateError('下载文件为空，已保留原缓存');
      }
      final OfflineMediaItem item = OfflineMediaItem(
        cacheKey: cacheKey,
        bvid: bvid,
        cid: cid,
        title: title,
        ownerName: ownerName,
        coverPath: coverPath,
        videoPath: '${finalDirectory.path}${Platform.pathSeparator}video.cache',
        audioPath: hasAudio
            ? '${finalDirectory.path}${Platform.pathSeparator}audio.cache'
            : '',
        qualityLabel: qualityLabel,
        durationSeconds: durationSeconds,
        sizeBytes: videoBytes + audioBytes,
        createdAt: DateTime.now(),
        audioOnly: audioOnly,
      );
      final File manifest = File(
        '${temporaryDirectory.path}${Platform.pathSeparator}$_manifestName',
      );
      await manifest.writeAsString(jsonEncode(item.toJson()), flush: true);
      if (shouldCancel?.call() == true) cancelToken.cancel('Batch cancelled');
      if (cancelToken.isCancelled) throw cancelToken.cancelError!;

      await _commitDownload(temporaryDirectory, finalDirectory);
      completedKeys.add(cacheKey);
      revision.value++;
      return true;
    } catch (error) {
      if (await temporaryDirectory.exists()) {
        await temporaryDirectory.delete(recursive: true);
      }
      if (error is DioException && CancelToken.isCancel(error)) return false;
      rethrow;
    } finally {
      activeProgress.remove(cacheKey);
      _cancelTokens.remove(cacheKey);
    }
  }

  Future<void> _commitDownload(Directory temporary, Directory target) async {
    final backup = Directory('${target.path}.previous');
    if (await backup.exists()) {
      throw StateError('缓存备份待恢复，请重启应用后重试');
    }
    final hadPrevious = await target.exists();
    if (hadPrevious) await target.rename(backup.path);
    try {
      await temporary.rename(target.path);
    } catch (_) {
      if (hadPrevious) await backup.rename(target.path);
      rethrow;
    }
    if (hadPrevious) await backup.delete(recursive: true);
  }

  Future<void> _downloadFileWithRetry({
    required String url,
    required File destination,
    required CancelToken cancelToken,
    required ProgressCallback onProgress,
  }) async {
    Object? lastError;
    for (int attempt = 1; attempt <= _maxAttempts; attempt++) {
      if (cancelToken.isCancelled) {
        throw DioException.requestCancelled(
          requestOptions: RequestOptions(path: url),
          reason: cancelToken.cancelError,
        );
      }
      try {
        final free = await availableBytes();
        if (free != null && free < 32 * 1024 * 1024) {
          throw const OfflineStorageFullException();
        }
        await _dio.download(
          url,
          destination.path,
          cancelToken: cancelToken,
          deleteOnError: true,
          onReceiveProgress: onProgress,
          options: Options(headers: _downloadHeaders),
        );
        return;
      } catch (error) {
        if (error is DioException && CancelToken.isCancel(error)) rethrow;
        if (isStorageFull(error)) throw const OfflineStorageFullException();
        lastError = error;
        if (attempt < _maxAttempts) {
          await Future<void>.delayed(Duration(seconds: attempt));
        }
      }
    }
    throw lastError ?? StateError('离线文件下载失败');
  }

  void cancel(String cacheKey) {
    _cancelTokens[cacheKey]?.cancel('用户取消离线缓存');
  }

  Future<List<OfflineMediaItem>> listMedia() async {
    await ensureInitialized();
    final Directory root = await _getRootDirectory();
    final List<OfflineMediaItem> items = [];
    for (final String cacheKey in completedKeys) {
      final File manifest = File(
        '${root.path}${Platform.pathSeparator}$cacheKey'
        '${Platform.pathSeparator}$_manifestName',
      );
      try {
        final Map<String, dynamic> json =
            jsonDecode(await manifest.readAsString()) as Map<String, dynamic>;
        final OfflineMediaItem item = OfflineMediaItem.fromJson(json);
        if (await File(item.videoPath).exists()) items.add(item);
      } catch (_) {
        // 损坏的 manifest 不展示，删除时仍可通过 cacheKey 清理目录。
      }
    }
    items.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return items;
  }

  /// Resolve the latest committed variant without scanning the entire library.
  Future<OfflineMediaItem?> findCachedMedia(String cacheKey) async {
    await ensureInitialized();
    if (!completedKeys.contains(cacheKey)) return null;
    if (!RegExp(r'^BV[0-9A-Za-z]+_[0-9]+$').hasMatch(cacheKey)) {
      throw ArgumentError('无效的缓存标识');
    }
    final root = await _getRootDirectory();
    final manifest = File('${root.path}/$cacheKey/$_manifestName');
    if (!await manifest.exists()) return null;
    final item = OfflineMediaItem.fromJson(
        jsonDecode(await manifest.readAsString()) as Map<String, dynamic>);
    if (item.cacheKey != cacheKey) throw StateError('缓存清单标识不一致');
    return item;
  }

  Future<void> updateMetadata({
    required String cacheKey,
    required String title,
    required int durationSeconds,
  }) async {
    if (isDownloading(cacheKey)) throw StateError('下载期间不能修改缓存');
    await ensureInitialized();
    final Directory root = await _getRootDirectory();
    final File manifest = File(
      '${root.path}${Platform.pathSeparator}$cacheKey'
      '${Platform.pathSeparator}$_manifestName',
    );
    if (!await manifest.exists()) return;
    try {
      final Map<String, dynamic> json =
          jsonDecode(await manifest.readAsString()) as Map<String, dynamic>;
      final OfflineMediaItem current = OfflineMediaItem.fromJson(json);
      if (current.title == title &&
          current.durationSeconds == durationSeconds) {
        return;
      }
      final OfflineMediaItem updated = current.copyWith(
        title: title,
        durationSeconds: durationSeconds,
      );
      await manifest.writeAsString(jsonEncode(updated.toJson()), flush: true);
      revision.value++;
    } catch (_) {
      // 损坏的 manifest 继续由缓存扫描逻辑处理，不覆盖原文件。
    }
  }

  Future<void> delete(String cacheKey) async {
    if (isDownloading(cacheKey)) throw StateError('请先取消该视频的下载');
    final Directory root = await _getRootDirectory();
    final Directory directory = Directory(
      '${root.path}${Platform.pathSeparator}$cacheKey',
    );
    if (await directory.exists()) await directory.delete(recursive: true);
    completedKeys.remove(cacheKey);
    await OfflinePlaylistService.instance.removeCacheKey(cacheKey);
    revision.value++;
  }
}
