import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:pilipala/common/widgets/add_to_playlist.dart';
import 'package:pilipala/models/offline_media.dart';
import 'package:pilipala/pages/video/detail/controller.dart';
import 'package:pilipala/utils/utils.dart';

class OfflineVideoDetailPanel extends StatelessWidget {
  const OfflineVideoDetailPanel({
    required this.controller,
    super.key,
  });

  final VideoDetailController controller;

  String _formatBytes(int bytes) {
    if (bytes < 1024) return '$bytes B';
    final double kibibytes = bytes / 1024;
    if (kibibytes < 1024) return '${kibibytes.toStringAsFixed(1)} KB';
    final double mebibytes = kibibytes / 1024;
    if (mebibytes < 1024) return '${mebibytes.toStringAsFixed(1)} MB';
    return '${(mebibytes / 1024).toStringAsFixed(2)} GB';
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
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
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
              Material(
                color: Theme.of(context).colorScheme.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(12),
                clipBehavior: Clip.antiAlias,
                child: ListTile(
                  dense: true,
                  leading: const Icon(Icons.playlist_add_rounded),
                  title: const Text('加入播放列表'),
                  subtitle: const Text('添加当前视频，无需重复下载'),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => addCachedVideoToPlaylist(context, item),
                ),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                secondary: const Icon(Icons.history),
                title: const Text('继承历史进度'),
                subtitle: const Text('在线与缓存共用，下次播放生效'),
                value: controller.resumePlaylistProgress.value,
                onChanged: (_) => controller.togglePlaylistProgressResume(),
              ),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  const Chip(
                    avatar: Icon(Icons.playlist_play, size: 18),
                    label: Text('本地播放列表 · 缓存优先'),
                  ),
                  if (item.qualityLabel.isNotEmpty)
                    Chip(label: Text(item.qualityLabel)),
                  Chip(label: Text(Utils.timeFormat(item.durationSeconds))),
                  if (item.sizeBytes > 0)
                    Chip(label: Text(_formatBytes(item.sizeBytes))),
                ],
              ),
              const SizedBox(height: 12),
              Text(
                '此队列按你保存的具体视频和分 P 播放；有缓存时优先读取文件，否则需要联网。'
                '简化详情不加载原始合集、评论或互动状态，在线互动请从视频原页面操作。',
                style: TextStyle(
                  color: Theme.of(context).colorScheme.outline,
                  height: 1.5,
                ),
              ),
            ],
          );
        }),
      ),
    );
  }
}
