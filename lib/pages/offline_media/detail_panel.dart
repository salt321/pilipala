import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:pilipala/models/offline_media.dart';
import 'package:pilipala/models/offline_playlist.dart';
import 'package:pilipala/pages/video/detail/controller.dart';
import 'package:pilipala/services/offline_cache_service.dart';

class OfflineVideoDetailPanel extends StatelessWidget {
  const OfflineVideoDetailPanel({
    required this.controller,
    super.key,
  });

  final VideoDetailController controller;

  @override
  Widget build(BuildContext context) {
    return SliverPadding(
      padding: const EdgeInsets.fromLTRB(12, 16, 12, 24),
      sliver: SliverToBoxAdapter(
        child: Obx(() {
          final OfflineMediaItem? item = controller.offlineCurrentItem.value;
          if (item == null) {
            return const Center(child: Text('离线媒体信息不可用'));
          }
          final local = controller.playingLocalFile.value;
          final ready = controller.offlineSourceReady.value;
          final cache = OfflineCacheService.instance;
          final downloading = cache.isDownloading(item.cacheKey);
          final saved = cache.isDownloaded(item.cacheKey);
          // Queue revision also covers reordering without a current-item change.
          final revision = controller.queueRevision.value;
          final order = controller.queueDisplayOrder;
          final expanded = controller.queueExpanded.value;
          final busy = controller.queueBusy.value;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(children: [
                Icon(local ? Icons.offline_pin_outlined : Icons.cloud_outlined,
                    size: 18),
                const SizedBox(width: 8),
                Text(!ready
                    ? '正在加载'
                    : local
                        ? '本地缓存'
                        : '在线播放'),
              ]),
              const SizedBox(height: 12),
              Text(
                item.title,
                style: Theme.of(context).textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
              ),
              if (item.ownerName.isNotEmpty) ...[
                const SizedBox(height: 8),
                Text(
                  item.ownerName,
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
              ],
              const SizedBox(height: 14),
              if (!local && ready)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.download_for_offline_outlined),
                  title: Text(downloading
                      ? '正在保存 ${(cache.progressOf(item.cacheKey) * 100).round()}%'
                      : saved
                          ? '已保存到本地'
                          : '保存到本地'),
                  trailing: downloading ? const Icon(Icons.close) : null,
                  onTap: downloading
                      ? () => cache.cancel(item.cacheKey)
                      : saved
                          ? null
                          : controller.cacheCurrentQueueVideo,
                ),
              const SizedBox(height: 12),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.playlist_play),
                title: Text(controller.watchLaterTitle.value),
                subtitle: Text('${controller.queueLength} 个视频'),
                trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                  if (controller.offlineQueue.mode == OfflinePlayMode.shuffle)
                    IconButton(
                      tooltip: '重新随机',
                      onPressed: busy ? null : controller.reshufflePlaylist,
                      icon: Icon(Icons.shuffle,
                          color: Theme.of(context).colorScheme.primary),
                    ),
                  Icon(expanded ? Icons.expand_less : Icons.expand_more),
                ]),
                onTap: () => controller.queueExpanded.toggle(),
              ),
              if (expanded)
                SizedBox(
                  height: 320,
                  child: ListView.builder(
                    key: const PageStorageKey('playing-playlist'),
                    itemCount: order.indices.length,
                    itemBuilder: (context, index) {
                      final sourceIndex = order.indices[index];
                      final entry = controller.offlineItems[sourceIndex];
                      final current = index == order.currentPosition;
                      return ListTile(
                        key: ValueKey('$index-${entry.cacheKey}-$revision'),
                        selected: current,
                        leading: current
                            ? const Icon(Icons.equalizer)
                            : Text('${index + 1}'),
                        title: Text(entry.title,
                            maxLines: 2, overflow: TextOverflow.ellipsis),
                        subtitle: current
                            ? const Text('正在播放')
                            : index < order.currentPosition
                                ? const Text('已播放')
                                : null,
                        enabled: ready && !busy,
                        onTap: () => controller.playQueueItem(sourceIndex),
                      );
                    },
                  ),
                ),
            ],
          );
        }),
      ),
    );
  }
}
