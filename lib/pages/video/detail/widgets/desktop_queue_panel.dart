import 'package:flutter/material.dart';

/// Presentation for the existing session queues, not a new playlist store.
class DesktopQueuePanel extends StatefulWidget {
  const DesktopQueuePanel(
      {super.key,
      required this.count,
      required this.current,
      required this.revision,
      required this.busy,
      required this.title,
      required this.itemAt,
      required this.onPlay,
      required this.onNext,
      required this.onEdit,
      required this.resumeProgress,
      required this.onResume,
      this.locked = true,
      this.onLock,
      this.onLoadMore});
  final int count, current, revision;
  final bool busy, resumeProgress, locked;
  final String title;
  final (String, String, String) Function(int) itemAt;
  final ValueChanged<int> onPlay, onNext;
  final ValueChanged<List<int>> onEdit;
  final VoidCallback onResume;
  final VoidCallback? onLock;
  final VoidCallback? onLoadMore;
  @override
  State<DesktopQueuePanel> createState() => _DesktopQueuePanelState();
}

class _DesktopQueuePanelState extends State<DesktopQueuePanel> {
  final Set<int> _selected = {};
  final ScrollController _scroll = ScrollController();
  @override
  void didUpdateWidget(covariant DesktopQueuePanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.revision != widget.revision ||
        oldWidget.count != widget.count) {
      _selected.clear();
    }
    _selected.remove(widget.current);
  }

  void _reorder(int from, int to) {
    if (widget.busy) return;
    if (to > from) to--;
    final order = List<int>.generate(widget.count, (i) => i);
    order.insert(to, order.removeAt(from));
    widget.onEdit(order);
  }

  Future<void> _removeSelected() async {
    final revision = widget.revision;
    final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
              title: Text('移除 ${_selected.length} 项？'),
              content: const Text('仅从当前播放队列移除，不删除缓存，也不修改收藏或已保存的播放列表。'),
              actions: [
                TextButton(
                    onPressed: () => Navigator.pop(context, false),
                    child: const Text('取消')),
                TextButton(
                    onPressed: () => Navigator.pop(context, true),
                    child: const Text('移除'))
              ],
            ));
    if (!mounted || confirmed != true || widget.busy) return;
    if (revision != widget.revision) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('队列已变化，请重新选择')));
      return;
    }
    widget.onEdit([
      for (var i = 0; i < widget.count; i++)
        if (i == widget.current || !_selected.contains(i)) i
    ]);
    setState(_selected.clear);
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Column(children: [
        ListTile(
            dense: true,
            title: Text(widget.title.isEmpty ? '播放队列' : widget.title,
                maxLines: 1, overflow: TextOverflow.ellipsis),
            subtitle: Text('${widget.count} 项 · 当前会话队列',
                maxLines: 1, overflow: TextOverflow.ellipsis),
            trailing: Row(mainAxisSize: MainAxisSize.min, children: [
              IconButton(
                  tooltip: widget.resumeProgress ? '继承历史进度' : '从头播放',
                  onPressed: widget.onResume,
                  icon: Icon(widget.resumeProgress
                      ? Icons.history
                      : Icons.restart_alt)),
              if (widget.onLock != null)
                IconButton(
                    tooltip: widget.locked ? '解锁并使用原始列表' : '锁定当前队列',
                    onPressed: widget.onLock,
                    icon: Icon(widget.locked ? Icons.lock : Icons.lock_open)),
            ])),
        Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Wrap(
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 4,
                runSpacing: 4,
                children: [
                  TextButton(
                      onPressed: widget.busy
                          ? null
                          : () => setState(() {
                                if (_selected.length == widget.count - 1) {
                                  _selected.clear();
                                } else {
                                  _selected.addAll([
                                    for (var i = 0; i < widget.count; i++)
                                      if (i != widget.current) i
                                  ]);
                                }
                              }),
                      child: Text(_selected.length == widget.count - 1
                          ? '取消全选'
                          : '全选')),
                  Text('已选 ${_selected.length}'),
                  if (widget.onLoadMore != null)
                    TextButton(
                        onPressed: widget.busy ? null : widget.onLoadMore,
                        child: const Text('加载更多')),
                  TextButton.icon(
                      onPressed: widget.busy || _selected.isEmpty
                          ? null
                          : _removeSelected,
                      icon: const Icon(Icons.playlist_remove),
                      label: const Text('移除')),
                ])),
        if (widget.busy) const LinearProgressIndicator(minHeight: 2),
        const Divider(height: 1),
        Expanded(
            child: widget.count == 0
                ? const Center(child: Text('当前队列为空'))
                : ReorderableListView.builder(
                    scrollController: _scroll,
                    // Uniform scaled row height preserves lazy layout at large text sizes.
                    itemExtent: 84 *
                        (MediaQuery.textScalerOf(context).scale(14) / 14)
                            .clamp(1.0, double.infinity),
                    buildDefaultDragHandles: false,
                    itemCount: widget.count,
                    onReorder: _reorder,
                    itemBuilder: (context, index) {
                      final item = widget.itemAt(index);
                      final active = index == widget.current;
                      return Material(
                          key: ValueKey(item.$1),
                          color: active
                              ? Theme.of(context).colorScheme.secondaryContainer
                              : Theme.of(context).colorScheme.surface,
                          child: Row(children: [
                            Checkbox(
                                value: _selected.contains(index),
                                onChanged: active || widget.busy
                                    ? null
                                    : (value) => setState(() {
                                          if (value == true) {
                                            _selected.add(index);
                                          } else {
                                            _selected.remove(index);
                                          }
                                        })),
                            Expanded(
                                child: InkWell(
                                    onTap: widget.busy
                                        ? null
                                        : () => widget.onPlay(index),
                                    child: Padding(
                                        padding: const EdgeInsets.symmetric(
                                            vertical: 8),
                                        child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            mainAxisAlignment:
                                                MainAxisAlignment.center,
                                            children: [
                                              Text(
                                                  '${active ? '▶ ' : ''}${item.$2}',
                                                  maxLines: 2,
                                                  overflow:
                                                      TextOverflow.ellipsis),
                                              const SizedBox(height: 4),
                                              Text(item.$3,
                                                  maxLines: 1,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: Theme.of(context)
                                                      .textTheme
                                                      .labelSmall),
                                            ])))),
                            IconButton(
                                tooltip: '下一首播放',
                                onPressed: active || widget.busy
                                    ? null
                                    : () => widget.onNext(index),
                                icon:
                                    const Icon(Icons.playlist_play, size: 20)),
                            ReorderableDragStartListener(
                                index: index,
                                enabled: !widget.busy,
                                child: const MouseRegion(
                                    cursor: SystemMouseCursors.grab,
                                    child: Padding(
                                        padding: EdgeInsets.all(8),
                                        child: Icon(Icons.drag_handle,
                                            size: 20)))),
                          ]));
                    })),
      ]);
}
