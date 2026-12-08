import 'package:flutter/material.dart';
import 'settled_bottom_sheet.dart';
import 'package:pilipala/services/offline_playlist_service.dart';

/// Shared removal choice; persistence and file deletion remain caller-owned.
Future<String?> showPlaylistRemovalChoice(BuildContext context,
    {required String cacheKey,
    required bool hasCache,
    Future<String> Function(Iterable<String>)? readImpact}) async {
  final impact = hasCache
      ? await (readImpact ??
          OfflinePlaylistService.instance.cacheRemovalImpact)([cacheKey])
      : '';
  if (!context.mounted) return null;
  return showSettledBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      builder: (context) => SafeArea(
              child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 8),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Text('移除视频', style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 20),
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Expanded(
                    child: OutlinedButton(
                        onPressed: () => Navigator.pop(context, 'remove'),
                        child: const Text('仅移除'))),
                if (hasCache) ...[
                  const SizedBox(width: 12),
                  Expanded(
                      child: FilledButton.tonal(
                          onPressed: () => Navigator.pop(context, 'delete'),
                          child: const Text('删除缓存'))),
                ],
              ]),
              if (hasCache)
                Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: Text(
                        '删除缓存会同时移除项目、停止该视频播放${impact.isNotEmpty ? '，并影响其他引用列表' : ''}。',
                        style: Theme.of(context).textTheme.bodySmall)),
              TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('取消')),
            ]),
          )));
}
