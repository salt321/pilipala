import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:pilipala/common/widgets/desktop_shortcuts.dart';

class DesktopShortcutSettingsPage extends StatelessWidget {
  const DesktopShortcutSettingsPage({super.key});

  Future<void> _editBinding(
      BuildContext context, DesktopCommand command) async {
    final binding = await showDialog<SingleActivator>(
        context: context, builder: (_) => _ShortcutRecorder(command: command));
    if (binding == null) return;
    try {
      await DesktopShortcutBindings.save(command, binding);
      SmartDialog.showToast('快捷键已保存');
    } catch (_) {
      SmartDialog.showToast('快捷键保存失败，请检查冲突或稍后重试');
    }
  }

  Future<void> _resetBindings(BuildContext context) async {
    final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
                title: const Text('恢复默认快捷键？'),
                content: const Text('这会清除所有自定义绑定，恢复内置的默认按键。'),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(context, false),
                      child: const Text('取消')),
                  FilledButton(
                      onPressed: () => Navigator.pop(context, true),
                      child: const Text('恢复默认'))
                ]));
    if (confirmed != true) return;
    try {
      await DesktopShortcutBindings.reset();
      SmartDialog.showToast('已恢复默认快捷键');
    } catch (_) {
      SmartDialog.showToast('恢复默认失败，请重试');
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('桌面快捷键')),
        body: Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 800),
              child: ValueListenableBuilder<int>(
                valueListenable: DesktopShortcutBindings.revision,
                builder: (context, _, __) {
                  final bindings = DesktopShortcutBindings.current;
                  return ListView(padding: const EdgeInsets.all(24), children: [
                    Text('自定义键盘操作',
                        style: Theme.of(context).textTheme.headlineSmall),
                    const SizedBox(height: 12),
                    const Text('点击一项后按下新的按键组合。保存后立即生效，并保存在本机。\n'
                        '输入框编辑时不触发快捷键；播放操作需要先点击播放器。部分系统快捷键可能无法被应用捕获。'),
                    if (DesktopShortcutBindings.loadError != null)
                      Padding(
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          child: Text(DesktopShortcutBindings.loadError!,
                              style: TextStyle(
                                  color: Theme.of(context).colorScheme.error))),
                    const SizedBox(height: 20),
                    for (final command in DesktopCommand.values)
                      Card(
                          child: ListTile(
                        title: Text(DesktopShortcutBindings.labels[command]!),
                        subtitle: Text(bindings[command]!
                            .map(DesktopShortcutBindings.describe)
                            .join(' / ')),
                        trailing: const Icon(Icons.edit_outlined),
                        onTap: () => _editBinding(context, command),
                      )),
                    const SizedBox(height: 20),
                    Align(
                        alignment: Alignment.centerRight,
                        child: OutlinedButton.icon(
                            onPressed: () => _resetBindings(context),
                            icon: const Icon(Icons.restore),
                            label: const Text('恢复默认'))),
                  ]);
                },
              ),
            )),
      );
}

/// Owns key capture only while the modal is open; no global keyboard listener.
class _ShortcutRecorder extends StatefulWidget {
  const _ShortcutRecorder({required this.command});
  final DesktopCommand command;
  @override
  State<_ShortcutRecorder> createState() => _ShortcutRecorderState();
}

class _ShortcutRecorderState extends State<_ShortcutRecorder> {
  SingleActivator? _binding;
  String? _error;

  KeyEventResult _recordKey(FocusNode node, KeyEvent event) {
    // Consume key-up/repeat too, so recording cannot invoke the underlying page.
    if (event is KeyDownEvent) {
      final keyboard = HardwareKeyboard.instance;
      final key = SingleActivator(event.logicalKey,
          control: keyboard.isControlPressed,
          meta: keyboard.isMetaPressed,
          alt: keyboard.isAltPressed,
          shift: keyboard.isShiftPressed);
      setState(() {
        _binding = key;
        _error = DesktopShortcutBindings.conflict(widget.command, key);
      });
    }
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: Text('设置${DesktopShortcutBindings.labels[widget.command]}'),
        content: Focus(
            autofocus: true,
            onKeyEvent: _recordKey,
            child: SizedBox(
                width: 380,
                child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('请按下新的组合键（可使用 Ctrl / ⌘ / Alt / Shift）'),
                      const SizedBox(height: 20),
                      Text(
                          _binding == null
                              ? '等待按键…'
                              : DesktopShortcutBindings.describe(_binding!),
                          style: Theme.of(context).textTheme.titleLarge),
                      if (_error != null)
                        Padding(
                            padding: const EdgeInsets.only(top: 12),
                            child: Text(_error!,
                                style: TextStyle(
                                    color:
                                        Theme.of(context).colorScheme.error))),
                    ]))),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context), child: const Text('取消')),
          FilledButton(
              onPressed: _binding == null || _error != null
                  ? null
                  : () => Navigator.pop(context, _binding),
              child: const Text('保存'))
        ],
      );
}
