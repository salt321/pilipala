import 'package:flutter/material.dart';

/// The playlist editor and playing queue share handles, gestures and index rules.
class PlaylistReorderableList extends StatefulWidget {
  const PlaylistReorderableList(
      {super.key,
      required this.itemCount,
      required this.itemBuilder,
      required this.onReorder,
      this.canDrag,
      this.canReorder});
  final int itemCount;
  final Widget Function(BuildContext, int, Widget) itemBuilder;
  final void Function(int, int) onReorder;
  final bool Function(int)? canDrag;
  final bool Function(int, int)? canReorder;

  @override
  State<PlaylistReorderableList> createState() =>
      _PlaylistReorderableListState();
}

class _PlaylistReorderableListState extends State<PlaylistReorderableList> {
  void Function(int, int)? _commitDrag;
  bool Function(int, int)? _allowDrop;

  @override
  Widget build(BuildContext context) => ReorderableListView.builder(
        buildDefaultDragHandles: false,
        itemCount: widget.itemCount,
        onReorderStart: (_) {
          // Freeze the callback's queue revision so an automatic next video invalidates a stale drag.
          _commitDrag = widget.onReorder;
          _allowDrop = widget.canReorder;
        },
        onReorder: (from, to) {
          if (to > from) to--;
          final commit = _commitDrag ?? widget.onReorder;
          final allow = _allowDrop ?? widget.canReorder;
          _commitDrag = null;
          _allowDrop = null;
          if (from != to && (allow?.call(from, to) ?? true)) commit(from, to);
        },
        itemBuilder: (context, index) => widget.itemBuilder(
            context,
            index,
            ReorderableDragStartListener(
              index: index,
              enabled: widget.canDrag?.call(index) ?? true,
              child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Icon(Icons.drag_handle,
                      color: (widget.canDrag?.call(index) ?? true)
                          ? null
                          : Theme.of(context).disabledColor)),
            )),
      );
}
