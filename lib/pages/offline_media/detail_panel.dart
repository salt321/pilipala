import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:pilipala/models/offline_media.dart';
import 'package:pilipala/models/offline_playlist.dart';
import 'package:pilipala/pages/video/detail/controller.dart';
import 'package:pilipala/services/offline_cache_service.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:pilipala/common/widgets/playback_options_sheet.dart';
import 'package:pilipala/common/widgets/add_to_playlist.dart';
import 'package:pilipala/common/widgets/playlist_item_actions.dart';
import 'package:pilipala/common/widgets/playlist_reorderable_list.dart';
import 'package:pilipala/common/widgets/video_nickname.dart';

class OfflineVideoDetailPanel extends StatelessWidget {
  const OfflineVideoDetailPanel({
    required this.controller,
    super.key,
  });

  final VideoDetailController controller;

  Future<void> _reorderPlayback(BuildContext context, List<int> indices,
      int revision, int currentPosition, int from, int to) async {
    // Reorder occurrences rather than values: repeat modes can show a video twice.
    final positions = List.generate(indices.length, (index) => index);
    positions.insert(to, positions.removeAt(from));
    final newCurrentPosition = positions.indexOf(currentPosition);
    final order = [...indices];
    order.insert(to, order.removeAt(from));
    var save = false;
    if (controller.offlineQueue.mode != OfflinePlayMode.shuffle &&
        controller.offlinePlaylistId != null) {
      final choice = await showPlaybackOptionsSheet<bool>(
        context: context,
        builder: (context) => Column(mainAxisSize: MainAxisSize.min, children: [
          const ListTile(title: Text('保存调整后的顺序？')),
          ListTile(
              title: const Text('保存到播放列表'),
              onTap: () => Navigator.pop(context, true)),
          ListTile(
              title: const Text('仅本次播放'),
              onTap: () => Navigator.pop(context, false)),
        ]),
      );
      if (!context.mounted || controller.isClosed || choice == null) return;
      save = choice;
    }
    await controller.reorderPlaybackQueue(order, revision,
        currentPosition: newCurrentPosition, save: save);
  }

  Future<void> _showPlaylistControls(BuildContext context) async {
    final item = controller.offlineCurrentItem.value;
    final action = await showPlaybackOptionsSheet<String>(
      context: context,
      builder: (context) => Column(mainAxisSize: MainAxisSize.min, children: [
        const ListTile(title: Text('列表控制')),
        for (final entry in const {
          'mode': (Icons.repeat, '播放顺序'),
          'history': (Icons.history, '继承历史进度'),
          'add': (Icons.playlist_add, '加入其他播放列表'),
          'remove': (Icons.playlist_remove, '从当前列表移除'),
        }.entries)
          ListTile(
            leading: Icon(entry.value.$1),
            title: Text(entry.value.$2),
            onTap: () => Navigator.pop(context, entry.key),
          ),
      ]),
    );
    if (!context.mounted || controller.isClosed || action == null) return;
    if (action == 'mode') {
      final mode = await showPlaybackOptionsSheet<OfflinePlayMode>(
        context: context,
        builder: (context) => Column(mainAxisSize: MainAxisSize.min, children: [
          const ListTile(title: Text('播放顺序')),
          for (final mode in OfflinePlayMode.values)
            ListTile(
              title: Text(mode.label),
              trailing: controller.offlineQueue.mode == mode
                  ? const Icon(Icons.check)
                  : null,
              onTap: () => Navigator.pop(context, mode),
            ),
        ]),
      );
      if (!controller.isClosed && mode != null) {
        await controller.setPlaylistMode(mode);
      }
    } else if (action == 'history') {
      final enabled = await showPlaybackOptionsSheet<bool>(
        context: context,
        builder: (context) => Column(mainAxisSize: MainAxisSize.min, children: [
          const ListTile(title: Text('继承历史进度')),
          for (final enabled in [true, false])
            ListTile(
              title: Text(enabled ? '开启' : '关闭'),
              trailing: controller.resumePlaylistProgress.value == enabled
                  ? const Icon(Icons.check)
                  : null,
              onTap: () => Navigator.pop(context, enabled),
            ),
        ]),
      );
      if (!controller.isClosed &&
          enabled != null &&
          enabled != controller.resumePlaylistProgress.value) {
        await controller.togglePlaylistProgressResume();
      }
    } else if (action == 'add' && item != null) {
      await addCachedVideoToPlaylist(context, item);
    } else if (action == 'remove' && item != null) {
      await _removePlaylistItem(context, item);
    }
  }

  Future<void> _removePlaylistItem(
      BuildContext context, OfflineMediaItem item) async {
    if (controller.queueBusy.value) return;
    try {
      final choice = await showPlaylistRemovalChoice(context,
          cacheKey: item.cacheKey,
          hasCache: item.videoPath.isNotEmpty ||
              OfflineCacheService.instance.isDownloaded(item.cacheKey));
      if (!context.mounted || controller.isClosed || choice == null) return;
      final index = controller.offlineItems
          .indexWhere((entry) => entry.cacheKey == item.cacheKey);
      if (index >= 0) {
        await controller.removeOfflineQueueItem(index,
            deleteCache: choice == 'delete');
      }
    } catch (_) {
      if (context.mounted) SmartDialog.showToast('无法读取缓存影响，未进行移除，请重试');
    }
  }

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
              VideoNicknameTitle(
                bvid: item.bvid,
                cid: item.cid,
                originalTitle: item.title,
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
                  IconButton(
                    tooltip: '列表控制',
                    onPressed:
                        busy ? null : () => _showPlaylistControls(context),
                    icon: const Icon(Icons.tune),
                  ),
                  if (controller.offlineQueue.mode == OfflinePlayMode.shuffle)
                    IconButton(
                      tooltip: '重新随机',
                      onPressed: () {
                        if (busy) {
                          ScaffoldMessenger.of(context)
                              .showSnackBar(const SnackBar(
                            content: Text('正在切换或更新队列，请稍后重试'),
                          ));
                        } else {
                          controller.reshufflePlaylist();
                        }
                      },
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
                  child: PlaylistReorderableList(
                    key: const PageStorageKey('playing-playlist'),
                    itemCount: order.indices.length,
                    canDrag: (_) => ready && !busy,
                    onReorder: (from, to) => _reorderPlayback(
                        context,
                        order.indices,
                        revision,
                        order.currentPosition,
                        from,
                        to),
                    itemBuilder: (context, index, dragHandle) {
                      final sourceIndex = order.indices[index];
                      final entry = controller.offlineItems[sourceIndex];
                      final current = index == order.currentPosition;
                      return ListTile(
                        key: ValueKey('$index-${entry.cacheKey}-$revision'),
                        selected: current,
                        leading: current
                            ? const Icon(Icons.equalizer)
                            : Text('${index + 1}'),
                        title: VideoNicknameTitle(
                            bvid: entry.bvid,
                            cid: entry.cid,
                            originalTitle: entry.title),
                        subtitle: current ? const Text('正在播放') : null,
                        enabled: ready && !busy,
                        trailing: dragHandle,
                        onTap: () => controller.playQueueItem(sourceIndex),
                        onLongPress: () => showVideoItemActions(context,
                            bvid: entry.bvid,
                            cid: entry.cid,
                            originalTitle: entry.title,
                            onRemove: () =>
                                _removePlaylistItem(context, entry)),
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
