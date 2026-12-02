import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:pilipala/http/user.dart';
import 'package:pilipala/http/video.dart';
import 'package:pilipala/models/video_detail_res.dart';
import 'package:pilipala/models/playlist_video.dart';
import 'package:pilipala/pages/offline_media/cache_dialog.dart';
import 'package:pilipala/services/playlist_cache_task.dart';
import 'add_to_playlist.dart';
import 'desktop_shell.dart';

enum DesktopVideoAction { playlist, later, copy, cache }

/// Adds desktop interactions without replacing the card's existing activation.
class DesktopVideoActions extends StatefulWidget {
  const DesktopVideoActions(
      {super.key,
      required this.bvid,
      required this.child,
      this.cid,
      this.onAction});
  final String bvid;
  final int? cid;
  final Widget child;
  final Future<void> Function(DesktopVideoAction)? onAction;
  @override
  State<DesktopVideoActions> createState() => _DesktopVideoActionsState();
}

class _DesktopVideoActionsState extends State<DesktopVideoActions> {
  bool _busy = false;

  Future<PlaylistVideo> _resolvePart() async {
    final bvid = widget.bvid;
    final cid = widget.cid;
    final result = await VideoHttp.videoIntro(bvid: bvid);
    if (result['status'] != true) {
      throw StateError('Video information unavailable');
    }
    final detail = result['data'] as VideoDetailData;
    final pages = detail.pages;
    if (pages == null || pages.isEmpty) throw StateError('Video has no parts');
    final part = cid != null && cid > 0
        ? pages.firstWhere((part) => part.cid == cid)
        : pages.first;
    return PlaylistVideo(
        bvid: bvid,
        cid: part.cid!,
        title: pages.length > 1
            ? (part.pagePart ?? detail.title ?? bvid)
            : (detail.title ?? bvid),
        ownerName: detail.owner?.name ?? '',
        durationSeconds: part.duration ?? 0);
  }

  Future<void> _perform(DesktopVideoAction action) async {
    if (widget.onAction != null) return widget.onAction!(action);
    if (action == DesktopVideoAction.copy) {
      await Clipboard.setData(
          ClipboardData(text: 'https://www.bilibili.com/video/${widget.bvid}'));
      SmartDialog.showToast('已复制视频链接');
      return;
    }
    if (action == DesktopVideoAction.later) {
      final result = await UserHttp.toViewLater(bvid: widget.bvid);
      SmartDialog.showToast(
          result['status'] == true ? '已加入稍后再看' : '加入稍后再看失败，请检查登录状态后重试');
      return;
    }
    final video = await _resolvePart();
    if (!mounted) return;
    if (action == DesktopVideoAction.playlist) {
      await addVideoToPlaylist(context, video);
      return;
    }
    final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
                title: const Text('缓存此视频'),
                content: Text('${video.title}\n仅缓存此分 P，需要网络并占用本机存储空间。'),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(context, false),
                      child: const Text('取消')),
                  FilledButton(
                      onPressed: () => Navigator.pop(context, true),
                      child: const Text('开始缓存'))
                ]));
    if (!mounted || confirmed != true) return;
    final task = PlaylistCacheTask.production([video.toMedia()]);
    await showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (_) => PlaylistCacheDialog(task: task));
  }

  Future<void> _showMenu(Offset position) async {
    if (_busy) return;
    _busy = true;
    try {
      final overlay =
          Overlay.of(context).context.findRenderObject() as RenderBox;
      final point = overlay.globalToLocal(position);
      final action = await showMenu<DesktopVideoAction>(
          context: context,
          requestFocus: true,
          position: RelativeRect.fromRect(
              Rect.fromLTWH(point.dx, point.dy, 0, 0),
              Offset.zero & overlay.size),
          items: const [
            PopupMenuItem(
                value: DesktopVideoAction.playlist, child: Text('加入播放列表')),
            PopupMenuItem(value: DesktopVideoAction.later, child: Text('稍后再看')),
            PopupMenuItem(value: DesktopVideoAction.copy, child: Text('复制链接')),
            PopupMenuItem(value: DesktopVideoAction.cache, child: Text('离线缓存')),
          ]);
      if (mounted && action != null) await _perform(action);
    } catch (_) {
      SmartDialog.showToast('视频操作失败，请检查网络、登录状态或存储空间后重试');
    } finally {
      _busy = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!DesktopShell.supported ||
        !RegExp(r'^BV[0-9A-Za-z]{10}$').hasMatch(widget.bvid)) {
      return widget.child;
    }
    return Focus(
        skipTraversal: true,
        onKeyEvent: (_, event) {
          if (event is KeyDownEvent &&
              (event.logicalKey == LogicalKeyboardKey.contextMenu ||
                  (event.logicalKey == LogicalKeyboardKey.f10 &&
                      HardwareKeyboard.instance.isShiftPressed))) {
            final box = context.findRenderObject() as RenderBox?;
            if (box != null && box.hasSize) {
              _showMenu(box.localToGlobal(box.size.center(Offset.zero)));
            }
            return KeyEventResult.handled;
          }
          return KeyEventResult.ignored;
        },
        child: GestureDetector(
            onSecondaryTapDown: (event) => _showMenu(event.globalPosition),
            child: widget.child));
  }
}
