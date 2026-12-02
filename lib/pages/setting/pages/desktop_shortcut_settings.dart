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
        appBar: AppBar(
            centerTitle: false,
            titleSpacing: 0,
            title:
                Text('桌面快捷键', style: Theme.of(context).textTheme.titleMedium)),
        body: ValueListenableBuilder<int>(
          valueListenable: DesktopShortcutBindings.revision,
          builder: (context, _, __) {
            final bindings = DesktopShortcutBindings.current;
            final titleStyle = Theme.of(context).textTheme.titleMedium;
            final subtitleStyle = Theme.of(context)
                .textTheme
                .labelMedium!
                .copyWith(color: Theme.of(context).colorScheme.outline);
            return ListView(children: [
              ListTile(
                  dense: false,
                  title: Text('使用说明', style: titleStyle),
                  subtitle: Text(
                      '点击操作录入按键，保存后立即生效并保存在本机。'
                      '当前视频页无需先点击播放器；输入框编辑时不触发。部分系统按键无法被应用捕获。',
                      style: subtitleStyle)),
              if (DesktopShortcutBindings.loadError != null)
                Padding(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    child: Text(DesktopShortcutBindings.loadError!,
                        style: TextStyle(
                            color: Theme.of(context).colorScheme.error))),
              for (final command in DesktopCommand.values)
                ListTile(
                  dense: false,
                  title: Text(DesktopShortcutBindings.labels[command]!,
                      style: titleStyle),
                  subtitle: Text(
                      bindings[command]!
                          .map(DesktopShortcutBindings.describe)
                          .join(' / '),
                      style: subtitleStyle),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => _editBinding(context, command),
                ),
              const Divider(height: 1),
              ListTile(
                  dense: false,
                  title: Text('恢复默认', style: titleStyle),
                  subtitle: Text('清除自定义绑定，恢复所有默认按键', style: subtitleStyle),
                  trailing: const Icon(Icons.restore),
                  onTap: () => _resetBindings(context)),
            ]);
          },
        ),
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
