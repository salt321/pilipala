import 'dart:io';

import 'package:flutter/material.dart';
import 'package:pilipala/common/widgets/video_nickname.dart';
import 'package:pilipala/common/widgets/desktop_refresh_button.dart';
import 'package:pilipala/common/widgets/desktop_shell.dart';
import 'package:get/get.dart';
import 'package:pilipala/common/widgets/add_to_playlist.dart';
import 'package:pilipala/common/widgets/offline_download_options.dart';
import 'package:pilipala/common/widgets/pilist_transfer.dart';
import 'package:pilipala/models/offline_media.dart';
import 'package:pilipala/models/offline_playlist.dart';
import 'package:pilipala/models/video/play/url.dart';
import 'package:pilipala/http/video.dart';
import 'package:pilipala/pages/offline_media/controller.dart';
import 'package:pilipala/pages/offline_media/playlist_editor.dart';
import 'package:pilipala/utils/utils.dart';
import 'package:pilipala/utils/storage.dart';
import '../../services/playlist_cache_task.dart';
import '../../services/playlist_progress.dart';
import 'cache_dialog.dart';

class OfflineMediaPage extends StatefulWidget {
  const OfflineMediaPage({super.key, this.playlistsOnly = false});

  final bool playlistsOnly;

  @override
  State<OfflineMediaPage> createState() => _OfflineMediaPageState();
}

class _OfflineMediaPageState extends State<OfflineMediaPage> {
  late final OfflineMediaController _controller;
  bool _cachingPlaylist = false;
  bool _importing = false;

  Future<void> _importPlaylist() async {
    if (_importing) return;
    setState(() => _importing = true);
    try {
      await importPilist(context);
    } finally {
      if (mounted) setState(() => _importing = false);
    }
  }

  late final String _controllerTag = 'media_library_${identityHashCode(this)}';

  @override
  void initState() {
    super.initState();
    PlaylistProgress.initialize();
    _controller = Get.put(OfflineMediaController(), tag: _controllerTag);
  }

  @override
  void dispose() {
    Get.delete<OfflineMediaController>(tag: _controllerTag);
    super.dispose();
  }

  String _formatBytes(int bytes) {
    if (bytes < 1024) return '$bytes B';
    final double kibibytes = bytes / 1024;
    if (kibibytes < 1024) return '${kibibytes.toStringAsFixed(1)} KB';
    final double mebibytes = kibibytes / 1024;
    if (mebibytes < 1024) return '${mebibytes.toStringAsFixed(1)} MB';
    return '${(mebibytes / 1024).toStringAsFixed(2)} GB';
  }

  Future<void> _confirmDelete(OfflineMediaItem item) async {
    String impact;
    try {
      impact =
          await _controller.playlistService.cacheRemovalImpact([item.cacheKey]);
    } catch (_) {
      if (mounted) Get.snackbar('无法删除', '未能读取缓存引用，请重试');
      return;
    }
    if (!mounted) return;
    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('删除离线缓存'),
        content: Text('确定删除“${item.title}”吗？\n$impact'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('删除'),
          ),
        ],
      ),
    );
    if (confirmed == true) await _controller.delete(item);
  }

  Future<void> _showCreatePlaylist() async {
    final nameController = TextEditingController();
    try {
      final name = await showDialog<String>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('新建播放列表'),
          content: TextField(
              controller: nameController,
              maxLength: 40,
              decoration: const InputDecoration(labelText: '列表名称')),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('取消')),
            FilledButton(
                onPressed: () {
                  if (nameController.text.trim().isNotEmpty) {
                    Navigator.pop(context, nameController.text.trim());
                  }
                },
                child: const Text('创建')),
          ],
        ),
      );
      if (name != null && mounted) {
        await _controller.createPlaylist(name, const []);
      }
    } catch (_) {
      Get.snackbar('创建失败', '未能保存列表，请重试');
    } finally {
      nameController.dispose();
    }
  }

  Future<void> _openPlaylist(OfflinePlaylist playlist) async {
    final List<OfflineMediaItem> items = _controller.itemsOf(playlist);
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      // The editor's PopScope protects in-flight saves; idle sheets may dismiss.
      isDismissible: true,
      enableDrag: false,
      builder: (_) => OfflinePlaylistEditorSheet(
        playlist: playlist,
        resumeProgress: PlaylistProgress.enabled,
        onResumeProgressChanged: (value) async {
          try {
            await PlaylistProgress.setEnabled(value);
          } catch (_) {
            if (mounted) Get.snackbar('保存失败', '进度开关未保存，请重试');
          }
        },
        items: items,
        availableItems: List.of(_controller.mediaList),
        onDeleteCache: _controller.delete,
        onSave: (items) => _controller.updatePlaylist(playlist, items),
        onModeChanged: (mode) => _controller.updatePlaylistMode(playlist, mode),
        onPlayWithProgress: (startIndex, items, mode, inherit) =>
            _controller.playPlaylist(playlist, items,
                startIndex: startIndex,
                playMode: mode,
                resumeProgress: inherit),
        onPlay: (startIndex, items, mode) => _controller.playPlaylist(
          playlist,
          items,
          startIndex: startIndex,
          playMode: mode,
        ),
      ),
    );
  }

  Future<void> _cachePlaylist(OfflinePlaylist playlist) async {
    if (_cachingPlaylist) return;
    _cachingPlaylist = true;
    try {
      await _controller.loadMedia();
      if (!mounted) return;
      final items = _controller.itemsOf(playlist);
      final missing = playlist.cacheKeys.length - items.length;
      if (items.isEmpty) {
        Get.snackbar('无法缓存', '列表为空或项目缺少视频信息，请重新加入视频');
        return;
      }
      final free = await _controller.cacheService.availableBytes();
      if (!mounted) return;
      final confirmed = await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
                  title: const Text('批量缓存播放列表'),
                  content: Text('将依次处理 ${items.length} 个项目，已缓存项目会跳过。'
                      '\n${free == null ? '可用空间未知，请确认设备存储空间。' : '当前可用空间：${_formatBytes(free)}。'}'
                      '\n总下载大小取决于实际视频源；至少保留 32 MiB 安全余量。\n'
                      '需要网络并占用本机存储空间，建议使用 Wi-Fi。'
                      '${missing > 0 ? '\n另有 $missing 个旧项目缺少信息，无法缓存，请重新加入。' : ''}'
                      '\n请保持此页面打开；停止后保留已经完成的缓存。'),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(context, false),
                        child: const Text('取消')),
                    FilledButton(
                        onPressed: () => Navigator.pop(context, true),
                        child: const Text('开始缓存'))
                  ]));
      if (!mounted || confirmed != true) return;
      final downloadAccount = GStrorage.userInfo.get('userInfoCache')?.mid;
      final source = await VideoHttp.videoUrl(
          bvid: items.first.bvid, cid: items.first.cid, qn: 127);
      if (!mounted) return;
      if (source['status'] != true) {
        Get.snackbar('无法获取版本', '请检查网络或视频权限后重试');
        return;
      }
      final options = offlineDownloadOptions(source['data'] as PlayUrlModel);
      final choice = await showModalBottomSheet<OfflineDownloadOption>(
        context: context,
        useSafeArea: true,
        builder: (context) => Column(mainAxisSize: MainAxisSize.min, children: [
          const Padding(padding: EdgeInsets.all(16), child: Text('批量下载版本')),
          const Padding(
              padding: EdgeInsets.symmetric(horizontal: 16),
              child: Text('按首项可用版本选择；其他项目不支持时报告失败，已有缓存跳过。')),
          Flexible(
              child: ListView(shrinkWrap: true, children: [
            for (final option in options)
              ListTile(
                  title: Text(option.label),
                  onTap: () => Navigator.pop(context, option)),
          ])),
          TextButton(
              onPressed: () => Navigator.pop(context), child: const Text('取消')),
        ]),
      );
      if (!mounted || choice == null) return;
      if (GStrorage.userInfo.get('userInfoCache')?.mid != downloadAccount) {
        Get.snackbar('账号已变化', '请重新选择下载版本');
        return;
      }
      final task = PlaylistCacheTask.production(items,
          quality: choice.quality, audioOnly: choice.audioOnly);
      await showDialog<void>(
          context: context,
          barrierDismissible: false,
          builder: (_) => PlaylistCacheDialog(task: task));
      if (mounted) await _controller.loadMedia();
    } catch (_) {
      if (mounted) Get.snackbar('缓存失败', '未能准备缓存任务，请检查存储空间后重试');
    } finally {
      _cachingPlaylist = false;
    }
  }

  Future<void> _renamePlaylist(OfflinePlaylist playlist) async {
    final TextEditingController textController =
        TextEditingController(text: playlist.name);
    final String? name = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('重命名播放列表'),
        content: TextField(
          controller: textController,
          autofocus: true,
          maxLength: 40,
          onSubmitted: (value) => Navigator.pop(context, value),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, textController.text),
            child: const Text('保存'),
          ),
        ],
      ),
    );
    textController.dispose();
    if (name != null && name.trim().isNotEmpty) {
      await _controller.renamePlaylist(playlist, name);
    }
  }

  Future<void> _confirmDeletePlaylist(OfflinePlaylist playlist) async {
    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('删除播放列表'),
        content: Text('删除“${playlist.name}”？已缓存的视频文件不会被删除。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('删除'),
          ),
        ],
      ),
    );
    if (confirmed == true) await _controller.deletePlaylist(playlist);
  }

  Widget _buildCover(BuildContext context, OfflineMediaItem item) {
    final File cover = File(item.coverPath);
    if (item.coverPath.isEmpty || !cover.existsSync()) {
      return Container(
        width: 128,
        height: 72,
        color: Theme.of(context).colorScheme.surfaceContainerHighest,
        alignment: Alignment.center,
        child: const Icon(Icons.video_file_outlined),
      );
    }
    return ClipRRect(
      borderRadius: BorderRadius.circular(8),
      child: Image.file(
        cover,
        width: 128,
        height: 72,
        fit: BoxFit.cover,
        cacheWidth: 384,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.playlistsOnly ? '播放列表' : '离线缓存'),
        actions: [
          if (widget.playlistsOnly && Platform.isAndroid)
            IconButton(
              tooltip: '导入 .pilist',
              onPressed: _importing ? null : _importPlaylist,
              icon: const Icon(Icons.file_open_outlined),
            ),
          if (widget.playlistsOnly)
            IconButton(
              tooltip: '新建播放列表',
              onPressed: _showCreatePlaylist,
              icon: const Icon(Icons.playlist_add),
            ),
          if (DesktopShell.supported)
            DesktopRefreshButton(
                tooltip: widget.playlistsOnly ? '刷新播放列表' : '刷新离线缓存',
                onRefresh: () async {
                  await _controller.loadMedia();
                  await _controller.loadPlaylists();
                })
          else
            IconButton(
              tooltip: '刷新',
              onPressed: () async {
                await _controller.loadMedia();
                await _controller.loadPlaylists();
              },
              icon: const Icon(Icons.refresh_rounded),
            ),
        ],
      ),
      body: widget.playlistsOnly ? _buildPlaylists() : _buildMediaList(),
    );
  }

  Widget _buildMediaList() {
    return Obx(() {
      if (_controller.isLoading.value) {
        return const Center(child: CircularProgressIndicator());
      }
      if (_controller.mediaList.isEmpty) {
        return const Center(child: Text('暂无离线缓存'));
      }
      return ListView.builder(
        itemCount: _controller.mediaList.length,
        itemBuilder: (context, index) {
          final OfflineMediaItem item = _controller.mediaList[index];
          return InkWell(
            onTap: () => _controller.play(item),
            onLongPress: () => showVideoItemActions(context,
                bvid: item.bvid,
                cid: item.cid,
                originalTitle: item.title,
                onRemove: () => _confirmDelete(item)),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              child: Row(
                children: [
                  _buildCover(context, item),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        VideoNicknameTitle(
                          bvid: item.bvid,
                          cid: item.cid,
                          originalTitle: item.title,
                          style: const TextStyle(fontWeight: FontWeight.w500),
                        ),
                        const SizedBox(height: 5),
                        Text(
                          item.ownerName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                        const SizedBox(height: 3),
                        Text(
                          '${item.qualityLabel} · '
                          '${Utils.timeFormat(item.durationSeconds)} · '
                          '${_formatBytes(item.sizeBytes)}',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: '加入播放列表',
                    onPressed: () => addCachedVideoToPlaylist(context, item),
                    icon: const Icon(Icons.playlist_add_rounded),
                  ),
                  PopupMenuButton<String>(
                    tooltip: '缓存操作',
                    onSelected: (value) {
                      if (value == 'replace') {
                        showOfflineDownloadOptions(context, item);
                      } else {
                        _confirmDelete(item);
                      }
                    },
                    itemBuilder: (_) => const [
                      PopupMenuItem(value: 'replace', child: Text('更换下载版本')),
                      PopupMenuItem(value: 'delete', child: Text('删除缓存')),
                    ],
                  ),
                ],
              ),
            ),
          );
        },
      );
    });
  }

  Widget _buildPlaylists() {
    return Obx(() {
      if (_controller.playlists.isEmpty) {
        return Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.playlist_add, size: 48),
              const SizedBox(height: 12),
              const Text('暂无播放列表'),
              const SizedBox(height: 8),
              const Text('创建后可从视频详情加入视频，也可添加已有缓存'),
              const SizedBox(height: 8),
              FilledButton.icon(
                onPressed: _showCreatePlaylist,
                icon: const Icon(Icons.add),
                label: const Text('新建播放列表'),
              ),
            ],
          ),
        );
      }
      return ListView.builder(
        itemCount: _controller.playlists.length,
        itemBuilder: (context, index) {
          final OfflinePlaylist playlist = _controller.playlists[index];
          // Membership is independent of the asynchronously loaded cache index.
          final int itemCount = playlist.cacheKeys.length;
          return ListTile(
            leading: const CircleAvatar(child: Icon(Icons.queue_music)),
            title: Text(playlist.name),
            subtitle: Text('$itemCount 个视频 · 缓存优先播放'),
            onTap: () => _openPlaylist(playlist),
            trailing: PopupMenuButton<String>(
              onSelected: (value) {
                if (value == 'rename') _renamePlaylist(playlist);
                if (value == 'delete') _confirmDeletePlaylist(playlist);
                if (value == 'cache') _cachePlaylist(playlist);
              },
              itemBuilder: (context) => const [
                PopupMenuItem(value: 'cache', child: Text('批量缓存')),
                PopupMenuItem(value: 'rename', child: Text('重命名')),
                PopupMenuItem(value: 'delete', child: Text('删除列表')),
              ],
            ),
          );
        },
      );
    });
  }
}
