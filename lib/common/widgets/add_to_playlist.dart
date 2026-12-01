import 'package:flutter/material.dart';
import '../../models/offline_media.dart';
import '../../models/playlist_video.dart';
import '../../services/offline_playlist_service.dart';

/// Keep the exact cached part identity without copying or downloading media.
Future<void> addCachedVideoToPlaylist(
    BuildContext context, OfflineMediaItem item) {
  return addVideoToPlaylist(
      context,
      PlaylistVideo(
        bvid: item.bvid,
        cid: item.cid,
        title: item.title,
        ownerName: item.ownerName,
        durationSeconds: item.durationSeconds,
      ));
}

/// Uses the existing local list store for both cached and online videos.
Future<void> addVideoToPlaylist(
    BuildContext context, PlaylistVideo video) async {
  final service = OfflinePlaylistService.instance;
  try {
    final lists = await service.listPlaylists();
    if (!context.mounted) return;
    var query = '';
    final selected = await showModalBottomSheet<String>(
        context: context,
        isScrollControlled: true,
        showDragHandle: true,
        builder: (context) => StatefulBuilder(builder: (context, setState) {
              final visible = lists
                  .where((list) =>
                      list.name.toLowerCase().contains(query.toLowerCase()))
                  .toList();
              return SafeArea(
                child: Padding(
                  padding: EdgeInsets.only(
                      bottom: MediaQuery.viewInsetsOf(context).bottom),
                  child: SizedBox(
                    height: MediaQuery.sizeOf(context).height * .6,
                    child: Column(children: [
                      ListTile(
                        title: const Text('加入播放列表'),
                        subtitle: Text(video.title,
                            maxLines: 2, overflow: TextOverflow.ellipsis),
                        trailing: IconButton(
                            tooltip: '关闭',
                            icon: const Icon(Icons.close),
                            onPressed: () => Navigator.pop(context)),
                      ),
                      Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          child: TextField(
                            decoration: const InputDecoration(
                                hintText: '搜索播放列表',
                                prefixIcon: Icon(Icons.search),
                                border: OutlineInputBorder()),
                            onChanged: (value) =>
                                setState(() => query = value.trim()),
                          )),
                      ListTile(
                          leading: const Icon(Icons.playlist_add),
                          title: const Text('新建播放列表'),
                          trailing: const Icon(Icons.chevron_right),
                          onTap: () => Navigator.pop(context, '')),
                      const Divider(height: 1),
                      Expanded(
                          child: visible.isEmpty
                              ? Center(
                                  child: Text(lists.isEmpty
                                      ? '还没有播放列表，点击上方新建'
                                      : '没有匹配的播放列表'))
                              : ListView.builder(
                                  itemCount: visible.length,
                                  itemBuilder: (context, index) {
                                    final list = visible[index];
                                    final added =
                                        list.cacheKeys.contains(video.key);
                                    return ListTile(
                                      leading: const Icon(Icons.queue_music),
                                      title: Text(list.name,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis),
                                      subtitle:
                                          Text('${list.cacheKeys.length} 个视频'),
                                      trailing: added
                                          ? const Text('已加入')
                                          : const Icon(Icons.add),
                                      enabled: !added,
                                      onTap: added
                                          ? null
                                          : () =>
                                              Navigator.pop(context, list.id),
                                    );
                                  })),
                    ]),
                  ),
                ),
              );
            }));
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
          const SnackBar(content: Text('已加入播放列表，可在“我的 → 播放列表”管理')));
    }
  } catch (_) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('播放列表保存失败，请重试；已有列表内容不会被覆盖')));
    }
  }
}
