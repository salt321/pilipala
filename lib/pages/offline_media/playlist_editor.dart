import 'dart:io';

import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:pilipala/common/widgets/playlist_item_actions.dart';
import 'package:pilipala/common/widgets/pilist_transfer.dart';
import 'package:pilipala/common/widgets/settled_bottom_sheet.dart';
import 'package:pilipala/models/offline_media.dart';
import 'package:pilipala/models/offline_playlist.dart';
import 'package:pilipala/pages/offline_media/media_selector.dart';
import 'package:pilipala/plugin/pl_player/controller.dart';
import 'package:pilipala/services/offline_playlist_service.dart';

class OfflinePlaylistEditorSheet extends StatefulWidget {
  const OfflinePlaylistEditorSheet({
    required this.playlist,
    required this.items,
    required this.onSave,
    required this.onPlay,
    required this.onModeChanged,
    this.availableItems = const [],
    this.onDeleteCache,
    this.resumeProgress,
    this.onResumeProgressChanged,
    this.onPlayWithProgress,
    this.readCacheRemovalImpact,
    super.key,
  });

  final OfflinePlaylist playlist;
  final Future<String> Function(Iterable<String>)? readCacheRemovalImpact;
  final void Function(int, List<OfflineMediaItem>, OfflinePlayMode, bool)?
      onPlayWithProgress;
  final RxBool? resumeProgress;
  final Future<void> Function(bool)? onResumeProgressChanged;
  final List<OfflineMediaItem> availableItems;
  final Future<void> Function(OfflineMediaItem)? onDeleteCache;
  final List<OfflineMediaItem> items;
  final Future<void> Function(List<OfflineMediaItem> items) onSave;
  final void Function(
          int startIndex, List<OfflineMediaItem> items, OfflinePlayMode mode)
      onPlay;
  final Future<void> Function(OfflinePlayMode mode) onModeChanged;

  @override
  State<OfflinePlaylistEditorSheet> createState() =>
      _OfflinePlaylistEditorSheetState();
}

class _OfflinePlaylistEditorSheetState
    extends State<OfflinePlaylistEditorSheet> {
  late final List<OfflineMediaItem> _items = List.of(widget.items);
  int _startIndex = 0;
  bool _saving = false;
  bool _choosing = false;
  bool get _mobile =>
      Theme.of(context).platform == TargetPlatform.android ||
      Theme.of(context).platform == TargetPlatform.iOS;
  bool _awaitingRetry = false;
  late OfflinePlayMode _playMode = widget.playlist.playMode;
  Worker? _playlistChanges;

  @override
  void initState() {
    super.initState();
    _playlistChanges = ever(
        OfflinePlaylistService.instance.revision, (_) => _syncRemovedItems());
  }

  Future<void> _syncRemovedItems() async {
    if (_saving) return;
    try {
      final lists = await OfflinePlaylistService.instance.listPlaylists();
      if (!mounted || _saving) return;
      final matches = lists.where((p) => p.id == widget.playlist.id);
      if (matches.isEmpty) return;
      final keys = matches.first.cacheKeys.toSet();
      final current = _items.isEmpty ? null : _items[_startIndex].cacheKey;
      setState(() {
        _items.removeWhere((item) => !keys.contains(item.cacheKey));
        final index = _items.indexWhere((item) => item.cacheKey == current);
        _startIndex = index < 0 ? 0 : index;
      });
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('列表更新失败，请重新打开')));
      }
    }
  }

  @override
  void dispose() {
    _playlistChanges?.dispose();
    super.dispose();
  }

  Future<void> _changePlayMode(OfflinePlayMode? mode) async {
    if (mode == null || mode == _playMode || _saving) return;
    setState(() => _saving = true);
    try {
      while (mounted) {
        try {
          await widget.onModeChanged(mode);
          if (mounted) setState(() => _playMode = mode);
          break;
        } catch (_) {
          if (!await _offerSaveRetry('播放模式保存失败，请重新打开列表检查')) break;
        }
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _sharePlaylist() async {
    if (_saving || _choosing) return;
    // The editor may omit legacy entries that cannot be resolved. Do not
    // silently turn that incomplete view into a supposedly complete export.
    final resolved = widget.items.map((item) => item.cacheKey).toSet();
    if (widget.playlist.cacheKeys.any((key) => !resolved.contains(key))) {
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('列表中有缺少视频信息的旧项目，暂时无法完整分享')));
      return;
    }
    setState(() => _choosing = true);
    try {
      await sharePilist(
          context,
          widget.playlist.copyWith(
              cacheKeys: _items.map((item) => item.cacheKey).toList(),
              playMode: _playMode),
          List.of(_items));
    } finally {
      if (mounted) setState(() => _choosing = false);
    }
  }

  Future<bool> _offerSaveRetry(String message) async {
    if (!mounted) return false;
    setState(() => _awaitingRetry = true);
    try {
      return await showDialog<bool>(
                context: context,
                barrierDismissible: false,
                builder: (context) => AlertDialog(
                  title: Text(message),
                  content: const Text('本次修改尚未保存，旧列表仍保留。可重试本次修改，或取消。'
                      '若空间不足或存储权限异常，请先处理后再试。'),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(context, false),
                        child: const Text('取消')),
                    FilledButton(
                        onPressed: () => Navigator.pop(context, true),
                        child: const Text('重试')),
                  ],
                ),
              ) ==
              true &&
          mounted;
    } finally {
      if (mounted) setState(() => _awaitingRetry = false);
    }
  }

  Future<void> _manageItems(String action) async {
    if (_saving) return;
    final keys = _items.map((e) => e.cacheKey).toSet();
    final choices = action == 'add'
        ? widget.availableItems
            .where((e) => !keys.contains(e.cacheKey))
            .toList()
        : _items
            .where((item) => action != 'delete' || item.videoPath.isNotEmpty)
            .toList();
    final selected = await showDialog<List<OfflineMediaItem>>(
        context: context, builder: (_) => OfflineMediaSelector(items: choices));
    if (!mounted || selected == null) return;
    String impact = '';
    if (action == 'delete') {
      try {
        impact = await OfflinePlaylistService.instance
            .cacheRemovalImpact(selected.map((item) => item.cacheKey));
      } catch (_) {
        if (mounted) {
          ScaffoldMessenger.of(context)
              .showSnackBar(const SnackBar(content: Text('未能读取缓存引用，请重试')));
        }
        return;
      }
      if (!mounted) return;
    }
    if (action == 'delete' || (action == 'remove' && selected.length > 1)) {
      final confirmed = await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
                  title: Text(action == 'delete'
                      ? '删除 ${selected.length} 个缓存？'
                      : '删除 ${selected.length} 个列表项目？'),
                  content: Text(action == 'delete'
                      ? '将停止当前播放。\n$impact'
                      : '将从当前列表删除所选项目并自动保存，本地缓存文件仍保留。'),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(context, false),
                        child: const Text('取消')),
                    FilledButton(
                        onPressed: () => Navigator.pop(context, true),
                        child: Text(action == 'delete' ? '删除缓存' : '确认删除'))
                  ]));
      if (!mounted || confirmed != true) return;
    }
    if (action != 'delete') {
      final removed = selected.map((e) => e.cacheKey).toSet();
      final next = action == 'add'
          ? [..._items, ...selected]
          : _items.where((e) => !removed.contains(e.cacheKey)).toList();
      await _persistItems(next);
      return;
    }
    setState(() => _saving = true);
    final current = _items.isEmpty ? null : _items[_startIndex].cacheKey;
    try {
      // Stop releases the media source before deleting shared cache files.
      await PlPlayerController(videoType: 'none').videoPlayerController?.stop();
      for (final item in selected) {
        await widget.onDeleteCache!(item);
        final metadata = widget.playlist.videos[item.cacheKey];
        final index = _items.indexWhere((e) => e.cacheKey == item.cacheKey);
        if (metadata != null && index >= 0) {
          _items[index] = metadata.toMedia();
        } else {
          _items.removeWhere((e) => e.cacheKey == item.cacheKey);
        }
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('操作未全部完成，请检查剩余项目后重试')));
      }
    } finally {
      final index = _items.indexWhere((e) => e.cacheKey == current);
      _startIndex = index < 0 ? 0 : index;
      if (mounted) setState(() => _saving = false);
    }
  }

  void _reorder(int oldIndex, int newIndex) {
    if (_saving) return;
    if (newIndex > oldIndex) newIndex--;
    if (oldIndex == newIndex) return;
    final next = List<OfflineMediaItem>.of(_items);
    next.insert(newIndex, next.removeAt(oldIndex));
    _persistItems(next);
  }

  Future<void> _remove(int index) async {
    if (_saving) return;
    if (_mobile) {
      await _confirmRemove(index);
      return;
    }
    _persistItems(List<OfflineMediaItem>.of(_items)..removeAt(index));
  }

  Future<void> _confirmRemove(int index) async {
    if (_choosing) return;
    final item = _items[index];
    final hasCache = widget.onDeleteCache != null && item.videoPath.isNotEmpty;
    setState(() => _choosing = true);
    String? choice;
    try {
      choice = await showPlaylistRemovalChoice(context,
          cacheKey: item.cacheKey,
          hasCache: hasCache,
          readImpact: widget.readCacheRemovalImpact);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('无法读取缓存影响范围，未进行移除，请重试')));
      }
    } finally {
      if (mounted) setState(() => _choosing = false);
    }
    if (!mounted || choice == null) return;
    await _persistItems(
        _items.where((entry) => entry.cacheKey != item.cacheKey).toList());
    // A failed/cancelled save must never cause cache deletion.
    if (!mounted ||
        _items.any((entry) => entry.cacheKey == item.cacheKey) ||
        choice != 'delete') {
      return;
    }
    setState(() => _saving = true);
    try {
      await PlPlayerController.activePlayer?.videoPlayerController?.stop();
      await widget.onDeleteCache!(item);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('列表项目已移除，但缓存删除失败，可在离线缓存中重试')));
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _startPlayback() async {
    if (_saving || _choosing || _items.isEmpty) return;
    if (!_mobile || widget.onPlayWithProgress == null) {
      widget.onPlay(_startIndex, List.of(_items), _playMode);
      return;
    }
    setState(() => _choosing = true);
    try {
      final inherit = await _showPlaylistChoice<bool>(
        title: '播放进度',
        firstLabel: '从头播放',
        firstValue: false,
        secondLabel: '继续播放',
        secondValue: true,
      );
      if (mounted && inherit != null) {
        setState(() => _choosing = false);
        widget.onPlayWithProgress!(
            _startIndex, List.of(_items), _playMode, inherit);
      }
    } finally {
      if (mounted) setState(() => _choosing = false);
    }
  }

  Future<T?> _showPlaylistChoice<T>({
    required String title,
    required String firstLabel,
    required T firstValue,
    required String? secondLabel,
    required T secondValue,
    String? warning,
  }) {
    return showSettledBottomSheet<T>(
      context: context,
      isScrollControlled: true,
      builder: (context) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 8),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text(title, style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 20),
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: () => Navigator.pop(context, firstValue),
                  child: Text(firstLabel, textAlign: TextAlign.center),
                ),
              ),
              if (secondLabel != null) ...[
                const SizedBox(width: 12),
                Expanded(
                  child: FilledButton.tonal(
                    onPressed: () => Navigator.pop(context, secondValue),
                    child: Text(secondLabel, textAlign: TextAlign.center),
                  ),
                ),
              ],
            ]),
            if (warning != null) ...[
              const SizedBox(height: 12),
              Text(warning, style: Theme.of(context).textTheme.bodySmall),
            ],
            const SizedBox(height: 8),
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('取消'),
            ),
          ]),
        ),
      ),
    );
  }

  /// Commit before replacing the visible list; a failed write is not success.
  Future<void> _persistItems(List<OfflineMediaItem> next) async {
    if (_saving) return;
    final current = _items.isEmpty ? null : _items[_startIndex].cacheKey;
    setState(() => _saving = true);
    try {
      while (mounted) {
        try {
          await widget.onSave(List.of(next));
          if (!mounted) return;
          _items
            ..clear()
            ..addAll(next);
          final index = _items.indexWhere((item) => item.cacheKey == current);
          _startIndex = index < 0 ? 0 : index;
          break;
        } catch (_) {
          if (!await _offerSaveRetry('自动保存失败，请重新打开列表检查')) break;
        }
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Widget _cover(OfflineMediaItem item) {
    final File file = File(item.coverPath);
    if (item.coverPath.isEmpty || !file.existsSync()) {
      return const SizedBox(
        width: 88,
        child: Center(child: Icon(Icons.video_file_outlined)),
      );
    }
    return ClipRRect(
      borderRadius: BorderRadius.circular(6),
      child: Image.file(
        file,
        width: 88,
        height: 50,
        fit: BoxFit.cover,
        cacheWidth: 264,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
        canPop: !_saving && !_choosing,
        child: AbsorbPointer(
            absorbing: _saving || _choosing,
            child: SafeArea(
              child: SizedBox(
                height: MediaQuery.sizeOf(context).height * 0.82,
                child: Column(
                  children: [
                    ListTile(
                      title: Text(widget.playlist.name),
                      subtitle: Text('${_items.length} 个视频 · 拖动调整顺序'),
                      trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                        IconButton(
                          tooltip: '分享播放列表',
                          onPressed: _sharePlaylist,
                          icon: const Icon(Icons.share_outlined),
                        ),
                        if (_mobile)
                          IconButton(
                              tooltip: '添加视频',
                              onPressed: () => _manageItems('add'),
                              icon: const Icon(Icons.add)),
                        if (!_mobile)
                          IconButton(
                            tooltip: '关闭',
                            onPressed: () => Navigator.pop(context),
                            icon: const Icon(Icons.close),
                          )
                      ]),
                    ),
                    const Divider(height: 1),
                    if (!_mobile && widget.resumeProgress != null)
                      Obx(() => SwitchListTile(
                            secondary: const Icon(Icons.history),
                            title: const Text('继承历史进度'),
                            subtitle: const Text('所有播放列表共用，在线与缓存一致；下次播放生效'),
                            value: widget.resumeProgress!.value,
                            onChanged: widget.onResumeProgressChanged,
                          )),
                    if (_saving && !_awaitingRetry)
                      const LinearProgressIndicator(),
                    if (!_mobile)
                      Wrap(children: [
                        TextButton(
                            onPressed: () => _manageItems('add'),
                            child: const Text('添加')),
                        TextButton(
                            onPressed: () => _manageItems('remove'),
                            child: const Text('删除')),
                        if (widget.onDeleteCache != null)
                          TextButton(
                              onPressed: () => _manageItems('delete'),
                              child: const Text('移除并删除缓存')),
                      ]),
                    ListTile(
                      title: const Text('播放模式'),
                      subtitle:
                          _mobile ? null : const Text('为此列表自动保存；随机模式一轮内不重复'),
                      trailing: DropdownButton<OfflinePlayMode>(
                        value: _playMode,
                        onChanged: _changePlayMode,
                        items: [
                          for (final mode in OfflinePlayMode.values)
                            DropdownMenuItem(
                                value: mode, child: Text(mode.label)),
                        ],
                      ),
                    ),
                    Expanded(
                      child: _items.isEmpty
                          ? const Center(child: Text('播放列表为空'))
                          : ReorderableListView.builder(
                              buildDefaultDragHandles: false,
                              itemCount: _items.length,
                              onReorder: _reorder,
                              itemBuilder: (context, index) {
                                final OfflineMediaItem item = _items[index];
                                final bool selected = index == _startIndex;
                                return ListTile(
                                  key: ValueKey(item.cacheKey),
                                  selected: selected,
                                  onTap: () =>
                                      setState(() => _startIndex = index),
                                  leading: _cover(item),
                                  title: Text(
                                    item.title,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  subtitle:
                                      selected ? const Text('从这里开始') : null,
                                  trailing: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      IconButton(
                                        tooltip: '从列表移除',
                                        onPressed: () => _remove(index),
                                        icon: const Icon(
                                            Icons.remove_circle_outline),
                                      ),
                                      ReorderableDragStartListener(
                                        index: index,
                                        child: const Padding(
                                          padding: EdgeInsets.all(12),
                                          child: Icon(Icons.drag_handle),
                                        ),
                                      ),
                                    ],
                                  ),
                                );
                              },
                            ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
                      child: Row(
                        children: [
                          Expanded(
                            child: FilledButton.icon(
                              onPressed: _items.isEmpty ? null : _startPlayback,
                              icon: const Icon(Icons.play_arrow),
                              label: Text('播放第 ${_startIndex + 1} 项'),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            )));
  }
}
