import 'package:flutter/material.dart';
import 'desktop_shortcuts.dart';
import 'desktop_shell.dart';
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
      child: DesktopShortcutHints(
          builder: (context, held) => IconButton(
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                tooltip: _busy
                    ? '正在刷新…'
                    : '${widget.tooltip}（${DesktopShortcutBindings.hint(DesktopCommand.refresh)}）',
                onPressed: _busy ? null : _refresh,
                icon: SizedBox(
                    width: 72,
                    height: 44,
                    child: Stack(children: [
                      AnimatedAlign(
                        alignment:
                            held ? Alignment.topCenter : Alignment.center,
                        duration: MediaQuery.disableAnimationsOf(context)
                            ? Duration.zero
                            : const Duration(milliseconds: 120),
                        child: _busy
                            ? const SizedBox(
                                width: 20,
                                height: 20,
                                child:
                                    CircularProgressIndicator(strokeWidth: 2))
                            : const Icon(Icons.refresh),
                      ),
                      Align(
                          alignment: Alignment.bottomCenter,
                          child: DesktopShortcutKeycap(
                            text: DesktopShortcutBindings.hint(
                                DesktopCommand.refresh),
                            visible: held,
                            width: 72,
                            opacityKey: const ValueKey('refresh-hint-opacity'),
                            labelKey: const ValueKey('refresh-shortcut-hint'),
                          )),
                    ])),
              )));
}
