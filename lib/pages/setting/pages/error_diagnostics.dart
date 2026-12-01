import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:pilipala/utils/load_diagnostics.dart';

class ErrorDiagnosticsPage extends StatelessWidget {
  const ErrorDiagnosticsPage({super.key});

  Future<void> _copyReport(BuildContext context) async {
    try {
      await Clipboard.setData(
          ClipboardData(text: LoadDiagnostics.exportReport()));
      if (!context.mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('诊断报告已复制，请确认内容后再分享')));
    } catch (_) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('复制失败，请重试')));
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('错误诊断'), actions: [
          Obx(() => IconButton(
              tooltip: '复制报告',
              icon: const Icon(Icons.copy_outlined),
              onPressed: LoadDiagnostics.entries.isEmpty
                  ? null
                  : () => _copyReport(context))),
          Obx(() => IconButton(
              tooltip: '清空记录',
              icon: const Icon(Icons.delete_outline),
              onPressed: LoadDiagnostics.entries.isEmpty
                  ? null
                  : LoadDiagnostics.clear)),
        ]),
        body: Obx(() {
          final entries = LoadDiagnostics.entries;
          return Column(children: [
            SwitchListTile(
                title: const Text('记录本次运行的错误'),
                value: LoadDiagnostics.enabled,
                onChanged: LoadDiagnostics.setEnabled),
            const Padding(
                padding: EdgeInsets.symmetric(horizontal: 16),
                child: Text(
                    '开启后复现问题，再返回这里复制报告。仅记录评论、直播和收藏的加载接口错误；不记录账号、网址或内容，不自动上传。关闭或重启即清空，最多保留 100 条。')),
            Padding(
                padding: const EdgeInsets.all(12),
                child: Text('当前 ${entries.length}/100 条 · 时间为 UTC')),
            Expanded(
                child: entries.isEmpty
                    ? const Center(child: Text('暂无错误记录'))
                    : ListView.separated(
                        itemCount: entries.length,
                        separatorBuilder: (_, __) => const Divider(height: 1),
                        itemBuilder: (context, index) {
                          final entry = entries[index];
                          return ListTile(
                              title: Text(entry.operation.label),
                              subtitle: SelectableText(
                                  '${entry.time.toIso8601String()}\n错误类别：${entry.kind}\n接口状态码：${entry.apiCode ?? "未知"} · HTTP：${entry.httpStatus ?? "未知"}'));
                        })),
          ]);
        }),
      );
}
