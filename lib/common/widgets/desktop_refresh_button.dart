import 'package:flutter/material.dart';
import 'desktop_shortcuts.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';

/// Explicit desktop refresh with one owned in-flight operation per button.
class DesktopRefreshButton extends StatefulWidget {
  const DesktopRefreshButton(
      {super.key, required this.onRefresh, this.tooltip = '刷新当前页面'});
  final Future<void> Function() onRefresh;
  final String tooltip;
  @override
  State<DesktopRefreshButton> createState() => _DesktopRefreshButtonState();
}

class _DesktopRefreshButtonState extends State<DesktopRefreshButton> {
  bool _busy = false;
  Future<void> _refresh() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await widget.onRefresh();
    } catch (_) {
      SmartDialog.showToast('刷新失败，请稍后重试');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => DesktopCommandTarget(
      commands: {DesktopCommand.refresh: _refresh},
      child: ValueListenableBuilder<int>(
          valueListenable: DesktopShortcutBindings.revision,
          builder: (_, __, ___) => IconButton(
                tooltip: _busy
                    ? '正在刷新…'
                    : '${widget.tooltip}（${DesktopShortcutBindings.hint(DesktopCommand.refresh)}）',
                onPressed: _busy ? null : _refresh,
                icon: _busy
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2))
                    : const Icon(Icons.refresh),
              )));
}
