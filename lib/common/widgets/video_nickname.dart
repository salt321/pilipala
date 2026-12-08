import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:pilipala/services/video_nicknames.dart';
import 'playback_options_sheet.dart';

class VideoNicknameTitle extends StatelessWidget {
  const VideoNicknameTitle(
      {super.key,
      required this.bvid,
      required this.cid,
      required this.originalTitle,
      this.style,
      this.maxLines = 2});
  final String bvid, originalTitle;
  final int cid, maxLines;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) => Obx(() {
        VideoNicknames.revision.value;
        final nickname = VideoNicknames.read(bvid, cid);
        return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(nickname ?? originalTitle,
                  style: style,
                  maxLines: maxLines,
                  overflow: TextOverflow.ellipsis),
              if (nickname != null)
                Text('昵称 · 原标题：$originalTitle',
                    maxLines: maxLines,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: Theme.of(context).colorScheme.primary)),
            ]);
      });
}

Future<void> editVideoNickname(BuildContext context,
    {required String bvid,
    required int cid,
    required String originalTitle}) async {
  final input =
      TextEditingController(text: VideoNicknames.read(bvid, cid) ?? '');
  var saving = false;
  String? error;
  try {
    await showPlaybackOptionsSheet<void>(
      context: context,
      builder: (context) => StatefulBuilder(
          builder: (context, update) => Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('视频昵称',
                          style: Theme.of(context).textTheme.titleMedium),
                      const SizedBox(height: 8),
                      Text('原标题：$originalTitle'),
                      const SizedBox(height: 12),
                      TextField(
                          controller: input,
                          enabled: !saving,
                          maxLength: 100,
                          decoration: InputDecoration(
                              hintText: '输入本地昵称', errorText: error)),
                      ListTile(
                          title: const Text('恢复原标题'),
                          enabled: !saving,
                          onTap: () {
                            input.clear();
                            update(() => error = null);
                          }),
                      ListTile(
                          title: Text(saving ? '正在保存…' : '保存'),
                          enabled: !saving,
                          onTap: () async {
                            update(() {
                              saving = true;
                              error = null;
                            });
                            try {
                              await VideoNicknames.save(bvid, cid, input.text);
                              if (context.mounted) Navigator.pop(context);
                            } catch (_) {
                              if (context.mounted) {
                                update(() {
                                  saving = false;
                                  error = '保存失败，请检查昵称后重试';
                                });
                              }
                            }
                          }),
                    ]),
              )),
    );
  } finally {
    input.dispose();
  }
}

Future<void> showVideoItemActions(BuildContext context,
    {required String bvid,
    required int cid,
    required String originalTitle,
    required Future<void> Function() onRemove}) async {
  final action = await showPlaybackOptionsSheet<String>(
      context: context,
      builder: (context) => Column(mainAxisSize: MainAxisSize.min, children: [
            ListTile(
                leading: const Icon(Icons.edit_outlined),
                title: const Text('重命名（昵称）'),
                onTap: () => Navigator.pop(context, 'rename')),
            ListTile(
                leading: const Icon(Icons.playlist_remove),
                title: const Text('移除'),
                onTap: () => Navigator.pop(context, 'remove')),
          ]));
  if (!context.mounted) return;
  if (action == 'rename') {
    await editVideoNickname(context,
        bvid: bvid, cid: cid, originalTitle: originalTitle);
  } else if (action == 'remove') {
    await onRemove();
  }
}
