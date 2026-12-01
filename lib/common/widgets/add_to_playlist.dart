import 'package:flutter/material.dart';
import '../../models/playlist_video.dart';
import '../../services/offline_playlist_service.dart';

/// Uses the existing local list store for both cached and online videos.
Future<void> addVideoToPlaylist(
    BuildContext context, PlaylistVideo video) async {
  final service = OfflinePlaylistService.instance;
  try {
    final lists = await service.listPlaylists();
    if (!context.mounted) return;
    final selected = await showDialog<String>(
        context: context,
        builder: (context) =>
            SimpleDialog(title: const Text('加入播放列表'), children: [
              SimpleDialogOption(
                  onPressed: () => Navigator.pop(context, ''),
                  child: const Text('新建播放列表')),
              for (final list in lists)
                SimpleDialogOption(
                    onPressed: () => Navigator.pop(context, list.id),
                    child: Text(list.name)),
            ]));
    if (selected == null || !context.mounted) return;
    var id = selected;
    if (id.isEmpty) {
      final input = TextEditingController();
      String? name;
      try {
        name = await showDialog<String>(
            context: context,
            builder: (context) => AlertDialog(
                    title: const Text('新建播放列表'),
                    content: TextField(
                        controller: input,
                        maxLength: 40,
                        decoration: const InputDecoration(labelText: '列表名称')),
                    actions: [
                      TextButton(
                          onPressed: () => Navigator.pop(context),
                          child: const Text('取消')),
                      FilledButton(
                          onPressed: () {
                          if (input.text.trim().isNotEmpty) {
                              Navigator.pop(context, input.text.trim());
                          }
                          },
                          child: const Text('创建'))
                    ]));
      } finally {
        input.dispose();
      }
      if (name == null) return;
      id = (await service.create(name: name, cacheKeys: const [])).id;
    }
    await service.addVideo(id, video);
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('已加入播放列表，可在“离线缓存 → 本地列表”管理')));
    }
  } catch (_) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('播放列表保存失败，请重试；已有列表内容不会被覆盖')));
    }
  }
}
