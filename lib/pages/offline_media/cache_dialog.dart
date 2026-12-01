import 'package:flutter/material.dart';
import 'package:get/get.dart';
import '../../services/playlist_cache_task.dart';
import '../../services/offline_cache_service.dart';

class PlaylistCacheDialog extends StatefulWidget {
  const PlaylistCacheDialog({super.key, required this.task});
  final PlaylistCacheTask task;
  @override
  State<PlaylistCacheDialog> createState() => _PlaylistCacheDialogState();
}

class _PlaylistCacheDialogState extends State<PlaylistCacheDialog> {
  @override
  void initState() {
    super.initState();
    widget.task.run();
  }

  @override
  void dispose() {
    widget.task.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Obx(() {
        final task = widget.task;
        final running = task.running.value;
        final done = task.processed.value;
        final total = task.items.length;
        final progress = running && done < total
            ? OfflineCacheService.instance.progressOf(task.items[done].cacheKey)
            : 0.0;
        return PopScope(
            canPop: !running,
            child: AlertDialog(
              title: Text(running
                  ? '正在批量缓存'
                  : task.cancelled
                      ? '已停止缓存'
                      : '批量缓存完成'),
              content: SizedBox(
                  width: 460,
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    LinearProgressIndicator(
                        value: total == 0 ? 1 : (done + progress) / total),
                    const SizedBox(height: 12),
                    Text(
                        '已处理 $done / $total · 成功 ${task.completed.value} · 已缓存跳过 ${task.skipped.value}'),
                    if (running)
                      Text(
                          task.cancelled
                              ? '正在取消当前项目…'
                              : task.currentTitle.value,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis),
                    if (task.failures.isNotEmpty) ...[
                      const SizedBox(height: 12),
                      const Text('未完成项目（重试会跳过成功项目，未完成文件重新下载）'),
                      SizedBox(
                          height: 160,
                          child: ListView.builder(
                              itemCount: task.failures.length,
                              itemBuilder: (_, index) =>
                                  Text(task.failures[index]))),
                    ],
                  ])),
              actions: [
                if (!running && !task.canContinue())
                  const Text('账号已变化，请关闭后重新创建缓存任务'),
                if (!running &&
                    task.canContinue() &&
                    (task.cancelled || task.failures.isNotEmpty))
                  TextButton(
                    onPressed: task.retryUnfinished,
                    child: Text(task.cancelled ? '继续未完成' : '重试未完成'),
                  ),
                TextButton(
                    onPressed: running
                        ? task.cancelled
                            ? null
                            : () {
                                task.cancel();
                                setState(() {});
                              }
                        : () => Navigator.pop(context),
                    child: Text(running ? '停止缓存' : '关闭'))
              ],
            ));
      });
}
