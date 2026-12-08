import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:pilipala/models/pilist.dart';
import 'package:pilipala/models/offline_media.dart';
import 'package:pilipala/models/offline_playlist.dart';
import 'package:pilipala/services/offline_playlist_service.dart';

void _showTransferMessage(BuildContext context, String message) {
  if (!context.mounted) return;
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
}

Future<void> sharePilist(BuildContext context, OfflinePlaylist playlist,
    List<OfflineMediaItem> items) async {
  final render = context.findRenderObject();
  final origin = render is RenderBox && render.hasSize
      ? render.localToGlobal(Offset.zero) & render.size
      : null;
  try {
    final document = Pilist.fromPlaylist(playlist, items);
    final temp = await getTemporaryDirectory();
    final directory =
        await Directory('${temp.path}/pilist-share').create(recursive: true);
    final expiry = DateTime.now().subtract(const Duration(days: 1));
    await for (final entity in directory.list()) {
      if (entity is File && (await entity.lastModified()).isBefore(expiry)) {
        await entity.delete();
      }
    }
    final file = File(
        '${directory.path}/playlist-${DateTime.now().microsecondsSinceEpoch}.pilist');
    await file.writeAsBytes(document.encode(), flush: true);
    if (!context.mounted) return;
    await Share.shareXFiles(
        [XFile(file.path, mimeType: 'application/octet-stream')],
        subject: playlist.name, sharePositionOrigin: origin);
  } on FormatException catch (error) {
    if (context.mounted) {
      _showTransferMessage(context, error.message);
    }
  } catch (_) {
    if (context.mounted) {
      _showTransferMessage(context, '分享失败，请检查存储空间后重试');
    }
  }
}

Future<void> importPilist(BuildContext context) async {
  try {
    final bytes = await const MethodChannel('pilipala/playlist')
        .invokeMethod<Uint8List>('pickPilist');
    if (bytes == null || !context.mounted) return;
    final document = Pilist.decode(bytes);
    final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
              title: Text(document.name),
              content: Text(
                  '${document.videos.length} 个视频 · ${document.mode.label}\n导入为新列表，播放时需要网络。'),
              actions: [
                TextButton(
                    onPressed: () => Navigator.pop(context, false),
                    child: const Text('取消')),
                FilledButton(
                    onPressed: () => Navigator.pop(context, true),
                    child: const Text('导入')),
              ],
            ));
    if (confirmed != true || !context.mounted) return;
    await OfflinePlaylistService.instance.importPilist(document);
    if (context.mounted) {
      _showTransferMessage(context, '已导入为新播放列表');
    }
  } on FormatException catch (error) {
    if (context.mounted) {
      _showTransferMessage(context, error.message);
    }
  } on MissingPluginException {
    if (context.mounted) {
      _showTransferMessage(context, '当前平台暂不支持文件导入');
    }
  } on PlatformException catch (error) {
    if (context.mounted) {
      _showTransferMessage(context, error.message ?? '文件读取失败，请重试');
    }
  } catch (_) {
    if (context.mounted) {
      _showTransferMessage(context, '导入失败，原列表未改变，请重试');
    }
  }
}
