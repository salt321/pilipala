import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';
import 'package:hive/hive.dart';

enum DesktopCommand {
  refresh,
  back,
  playPause,
  seekBackward,
  seekForward,
  fullscreen,
  exitFullscreen,
  sidebar1,
  sidebar2,
  sidebar3,
  sidebar4,
  volumeUp,
  volumeDown,
  mute
}

// Extend this list and the digit bindings when adding sidebar destinations.
const desktopSidebarCommands = [
  DesktopCommand.sidebar1,
  DesktopCommand.sidebar2,
  DesktopCommand.sidebar3,
  DesktopCommand.sidebar4
];

class DesktopCommandIntent extends Intent {
  const DesktopCommandIntent(this.command);
  final DesktopCommand command;
}

/// A non-interactive, window-centered HUD; the latest action replaces the last.
class DesktopShortcutFeedback extends StatefulWidget {
  const DesktopShortcutFeedback({super.key, required this.child});
  final Widget child;
  static final _events = ValueNotifier<(IconData, String)?>(null);
  static void show(IconData icon, String label) {
    // Reset allows repeated identical actions to restart the display interval.
    _events.value = null;
    _events.value = (icon, label);
  }

  @override
  State<DesktopShortcutFeedback> createState() =>
      _DesktopShortcutFeedbackState();
}

class _DesktopShortcutFeedbackState extends State<DesktopShortcutFeedback> {
  Timer? _timer;
  (IconData, String)? _message;
  @override
  void initState() {
    super.initState();
    DesktopShortcutFeedback._events.addListener(_showLatest);
  }

  void _showLatest() {
    _timer?.cancel();
    setState(() => _message = DesktopShortcutFeedback._events.value);
    if (_message != null) {
      _timer = Timer(const Duration(seconds: 2), () {
        if (mounted) setState(() => _message = null);
      });
    }
  }

  @override
  void dispose() {
    DesktopShortcutFeedback._events.removeListener(_showLatest);
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Stack(fit: StackFit.expand, children: [
        widget.child,
        if (_message != null)
          Positioned.fill(
              child: IgnorePointer(
                  child: Center(
            child: Semantics(
                liveRegion: true,
                child: Container(
                  key: const ValueKey('desktop-shortcut-feedback'),
                  constraints:
                      const BoxConstraints(minWidth: 120, maxWidth: 320),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
                  decoration: BoxDecoration(
                      color: const Color(0xCC161616),
                      borderRadius: BorderRadius.circular(12)),
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    Icon(_message!.$1, size: 44, color: Colors.white),
                    const SizedBox(height: 8),
                    Text(_message!.$2,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                            color: Colors.white,
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                            decoration: TextDecoration.none)),
                  ]),
                )),
          ))),
      ]);
}

/// Device-local overrides. Writes finish before listeners are notified.
class DesktopShortcutBindings {
  static const storageKey = 'desktopShortcutsV1';
  static final revision = ValueNotifier<int>(0);
  static bool _saving = false;
  static String? loadError;
  static const labels = {
    DesktopCommand.volumeUp: '增大音量 5%',
    DesktopCommand.volumeDown: '减小音量 5%',
    DesktopCommand.mute: '静音 / 恢复音量',
    DesktopCommand.sidebar1: '侧栏第 1 页',
    DesktopCommand.sidebar2: '侧栏第 2 页',
    DesktopCommand.sidebar3: '侧栏第 3 页',
    DesktopCommand.sidebar4: '侧栏第 4 页',
    DesktopCommand.refresh: '刷新当前页面',
    DesktopCommand.back: '返回上一页',
    DesktopCommand.playPause: '播放 / 暂停',
    DesktopCommand.seekBackward: '后退 5 秒',
    DesktopCommand.seekForward: '前进 5 秒',
    DesktopCommand.fullscreen: '切换全屏',
    DesktopCommand.exitFullscreen: '退出全屏 / 返回',
  };

  static String describe(SingleActivator key) => [
        if (key.control) 'Ctrl',
        if (key.meta) Platform.isMacOS ? '⌘' : 'Meta',
        if (key.alt) 'Alt',
        if (key.shift) 'Shift',
        key.trigger == LogicalKeyboardKey.space
            ? 'Space'
            : key.trigger.keyLabel,
      ].join('+');

  static Map<DesktopCommand, List<SingleActivator>> resolve(Map overrides) {
    final result = <DesktopCommand, List<SingleActivator>>{};
    DesktopShortcutHost.defaults.forEach((key, intent) {
      result
          .putIfAbsent((intent as DesktopCommandIntent).command, () => [])
          .add(key as SingleActivator);
    });
    for (final entry in overrides.entries) {
      final command =
          DesktopCommand.values.firstWhere((c) => c.name == entry.key);
      final value = entry.value;
      if (value is! Map ||
          value['key'] is! int ||
          ['control', 'meta', 'alt', 'shift'].any((k) => value[k] is! bool)) {
        throw const FormatException('Invalid shortcut');
      }
      final key = LogicalKeyboardKey.findKeyByKeyId(value['key']);
      if (key == null) throw const FormatException('Unknown shortcut key');
      final binding = SingleActivator(key,
          control: value['control'],
          meta: value['meta'],
          alt: value['alt'],
          shift: value['shift']);
      if (reserved(binding) != null) {
        throw const FormatException('Reserved shortcut');
      }
      result[command] = [binding];
    }
    // Explicit user bindings take priority over defaults added by later versions.
    final customKeys = {
      for (final entry in result.entries)
        if (overrides.containsKey(entry.key.name))
          for (final key in entry.value) describe(key),
    };
    for (final command in DesktopCommand.values) {
      if (!overrides.containsKey(command.name)) {
        result[command]!
            .removeWhere((key) => customKeys.contains(describe(key)));
      }
    }
    final seen = <String>{};
    for (final keys in result.values) {
      for (final key in keys) {
        if (!seen.add(describe(key))) {
          throw const FormatException('Duplicate shortcut');
        }
      }
    }
    return result;
  }

  static Map get _overrides {
    if (!Hive.isBoxOpen('setting')) return {};
    final raw =
        Hive.box('setting').get(storageKey, defaultValue: <String, dynamic>{});
    if (raw is! Map) throw const FormatException('Invalid shortcut settings');
    return raw;
  }

  static Map<DesktopCommand, List<SingleActivator>> get current {
    try {
      final result = resolve(_overrides);
      loadError = null;
      return result;
    } catch (_) {
      loadError = '快捷键配置无法读取，已使用默认按键；可恢复默认修复。';
      return resolve({});
    }
  }

  static String hint(DesktopCommand command) =>
      current[command]!.map(describe).join(' / ');

  static String? reserved(SingleActivator key) {
    if ({
      LogicalKeyboardKey.controlLeft,
      LogicalKeyboardKey.controlRight,
      LogicalKeyboardKey.shiftLeft,
      LogicalKeyboardKey.shiftRight,
      LogicalKeyboardKey.altLeft,
      LogicalKeyboardKey.altRight,
      LogicalKeyboardKey.metaLeft,
      LogicalKeyboardKey.metaRight,
      LogicalKeyboardKey.capsLock,
      LogicalKeyboardKey.tab
    }.contains(key.trigger)) {
      return '请选择非修饰键，Tab 保留用于界面导航';
    }
    if ((key.meta &&
            {
              LogicalKeyboardKey.keyQ,
              LogicalKeyboardKey.keyW,
              LogicalKeyboardKey.keyH,
              LogicalKeyboardKey.keyM,
              LogicalKeyboardKey.space
            }.contains(key.trigger)) ||
        (key.alt && key.trigger == LogicalKeyboardKey.f4) ||
        (key.control && key.alt && key.trigger == LogicalKeyboardKey.delete)) {
      return '这个组合键保留给操作系统，请选择其他按键';
    }
    return null;
  }

  static String? conflict(DesktopCommand command, SingleActivator key) {
    final error = reserved(key);
    if (error != null) return error;
    for (final entry in current.entries) {
      if (entry.key != command &&
          entry.value.any((v) => describe(v) == describe(key))) {
        return '已用于「${labels[entry.key]}」，请先修改该操作的按键';
      }
    }
    return null;
  }

  static Future<void> save(DesktopCommand command, SingleActivator key) async {
    final error = conflict(command, key);
    if (error != null) throw FormatException(error);
    final values = Map<String, dynamic>.from(_overrides);
    values[command.name] = {
      'key': key.trigger.keyId,
      'control': key.control,
      'meta': key.meta,
      'alt': key.alt,
      'shift': key.shift
    };
    resolve(values);
    await _write(values);
  }

  static Future<void> reset() => _write({});

  static Future<void> _write(Map values) async {
    if (_saving) throw StateError('Shortcut save already running');
    _saving = true;
    try {
      await Hive.box('setting').put(storageKey, values);
      revision.value++;
    } finally {
      _saving = false;
    }
  }
}

/// One default binding table; user overrides can later replace this mapping.
class DesktopShortcutHost extends StatelessWidget {
  const DesktopShortcutHost(
      {super.key,
      required this.child,
      this.sidebarLabels,
      this.onSidebarSelect});
  final Widget child;
  final List<String> Function()? sidebarLabels;
  final ValueChanged<int>? onSidebarSelect;
  static final Map<Object, _DesktopCommandTargetState> _targets = {};
  static Map<ShortcutActivator, Intent> get defaults => {
        const SingleActivator(LogicalKeyboardKey.arrowUp):
            const DesktopCommandIntent(DesktopCommand.volumeUp),
        const SingleActivator(LogicalKeyboardKey.arrowDown):
            const DesktopCommandIntent(DesktopCommand.volumeDown),
        const SingleActivator(LogicalKeyboardKey.keyM):
            const DesktopCommandIntent(DesktopCommand.mute),
        for (final (index, key) in [
          LogicalKeyboardKey.digit1,
          LogicalKeyboardKey.digit2,
          LogicalKeyboardKey.digit3,
          LogicalKeyboardKey.digit4
        ].indexed)
          SingleActivator(key,
                  meta: Platform.isMacOS, control: !Platform.isMacOS):
              DesktopCommandIntent(desktopSidebarCommands[index]),
        SingleActivator(LogicalKeyboardKey.keyR,
                meta: Platform.isMacOS, control: !Platform.isMacOS):
            const DesktopCommandIntent(DesktopCommand.refresh),
        const SingleActivator(LogicalKeyboardKey.f5):
            const DesktopCommandIntent(DesktopCommand.refresh),
        const SingleActivator(LogicalKeyboardKey.arrowLeft, alt: true):
            const DesktopCommandIntent(DesktopCommand.back),
        if (Platform.isMacOS)
          const SingleActivator(LogicalKeyboardKey.bracketLeft, meta: true):
              const DesktopCommandIntent(DesktopCommand.back),
        const SingleActivator(LogicalKeyboardKey.space):
            const DesktopCommandIntent(DesktopCommand.playPause),
        const SingleActivator(LogicalKeyboardKey.arrowLeft):
            const DesktopCommandIntent(DesktopCommand.seekBackward),
        const SingleActivator(LogicalKeyboardKey.arrowRight):
            const DesktopCommandIntent(DesktopCommand.seekForward),
        const SingleActivator(LogicalKeyboardKey.keyF):
            const DesktopCommandIntent(DesktopCommand.fullscreen),
        const SingleActivator(LogicalKeyboardKey.escape):
            const DesktopCommandIntent(DesktopCommand.exitFullscreen),
      };

  static bool get _editing {
    final context = FocusManager.instance.primaryFocus?.context;
    return context?.widget is EditableText ||
        context?.findAncestorStateOfType<EditableTextState>() != null;
  }

  static bool get _controlOwnsKey {
    final keyboard = HardwareKeyboard.instance;
    if (keyboard.isControlPressed ||
        keyboard.isMetaPressed ||
        keyboard.isAltPressed) {
      return false;
    }
    final keys = HardwareKeyboard.instance.logicalKeysPressed;
    if (!keys.any({
      LogicalKeyboardKey.space,
      LogicalKeyboardKey.enter,
      LogicalKeyboardKey.arrowUp,
      LogicalKeyboardKey.arrowDown,
      LogicalKeyboardKey.arrowLeft,
      LogicalKeyboardKey.arrowRight
    }.contains)) {
      return false;
    }
    final context = FocusManager.instance.primaryFocus?.context;
    var owns = false;
    context?.visitAncestorElements((element) {
      final widget = element.widget;
      owns = widget is ButtonStyleButton ||
          widget is InkResponse ||
          widget is Slider ||
          widget is Checkbox ||
          widget is Switch;
      return !owns;
    });
    return owns;
  }

  static _DesktopCommandTargetState? _target(DesktopCommand command) {
    for (final target in _targets.values.toList().reversed) {
      if (target.accepts(command)) return target;
    }
    return null;
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<int>(
      valueListenable: DesktopShortcutBindings.revision,
      builder: (_, __, ___) => Shortcuts(
              shortcuts: {
                for (final entry in DesktopShortcutBindings.current.entries)
                  for (final key in entry.value)
                    key: DesktopCommandIntent(entry.key),
              },
              child: Actions(
                  actions: {
                    DesktopCommandIntent: _DesktopCommandAction(
                        sidebarLabels: sidebarLabels,
                        onSidebarSelect: onSidebarSelect)
                  },
                  child: Focus(
                      autofocus: true,
                      child: DesktopShortcutFeedback(child: child)))));
}

class _DesktopCommandAction extends Action<DesktopCommandIntent> {
  _DesktopCommandAction({this.sidebarLabels, this.onSidebarSelect});
  final List<String> Function()? sidebarLabels;
  final ValueChanged<int>? onSidebarSelect;
  bool get _canEscapeBack {
    final context = FocusManager.instance.primaryFocus?.context;
    return (context == null || ModalRoute.of(context) is! PopupRoute) &&
        (Get.key.currentState?.canPop() ?? false);
  }

  bool _canSelectSidebar(DesktopCommand command) {
    final index = desktopSidebarCommands.indexOf(command);
    final context = FocusManager.instance.primaryFocus?.context;
    if (context != null && ModalRoute.of(context) is PopupRoute) return false;
    return index >= 0 &&
        onSidebarSelect != null &&
        index < (sidebarLabels?.call().length ?? 0);
  }

  @override
  bool isEnabled(DesktopCommandIntent intent) =>
      !DesktopShortcutHost._editing &&
      !DesktopShortcutHost._controlOwnsKey &&
      (_canSelectSidebar(intent.command) ||
          DesktopShortcutHost._target(intent.command) != null ||
          (intent.command == DesktopCommand.exitFullscreen && _canEscapeBack) ||
          (intent.command == DesktopCommand.back &&
              (Get.key.currentState?.canPop() ?? false)));
  @override
  Object? invoke(DesktopCommandIntent intent) {
    if (_canSelectSidebar(intent.command)) {
      final index = desktopSidebarCommands.indexOf(intent.command);
      final label = sidebarLabels!()[index];
      onSidebarSelect!(index);
      DesktopShortcutFeedback.show(Icons.view_sidebar_outlined, label);
      return null;
    }
    final target = DesktopShortcutHost._target(intent.command);
    if (target != null) {
      unawaited(target.run(intent.command));
    } else if (intent.command == DesktopCommand.back ||
        (intent.command == DesktopCommand.exitFullscreen && _canEscapeBack)) {
      Get.key.currentState?.maybePop();
      DesktopShortcutFeedback.show(Icons.arrow_back, '返回上一页');
    }
    return null;
  }
}

/// Registers only existing actions; it never creates page/player controllers.
class DesktopCommandTarget extends StatefulWidget {
  const DesktopCommandTarget(
      {super.key,
      required this.commands,
      required this.child,
      this.feedback = const {},
      this.requiresFocus = false});
  final Map<DesktopCommand, FutureOr<void> Function()> commands;
  final Widget child;
  final bool requiresFocus;
  final Map<DesktopCommand, (IconData, String) Function()> feedback;
  @override
  State<DesktopCommandTarget> createState() => _DesktopCommandTargetState();
}

class _DesktopCommandTargetState extends State<DesktopCommandTarget> {
  final _focus = FocusNode(debugLabel: 'desktop command target');
  final _running = <DesktopCommand>{};
  @override
  void initState() {
    super.initState();
    DesktopShortcutHost._targets[this] = this;
  }

  bool accepts(DesktopCommand command) {
    if (!mounted ||
        !widget.commands.containsKey(command) ||
        (widget.requiresFocus && !_focus.hasFocus) ||
        ModalRoute.of(context)?.isCurrent != true ||
        !TickerMode.of(context)) {
      return false;
    }
    // Kept-alive PageView pages share a route; exclude off-screen toolbar targets.
    final box = context.findRenderObject();
    if (box is! RenderBox ||
        !box.attached ||
        !box.hasSize ||
        box.size.isEmpty) {
      return false;
    }
    final view = View.of(context);
    final viewport = Offset.zero & (view.physicalSize / view.devicePixelRatio);
    return viewport.contains(box.localToGlobal(box.size.center(Offset.zero)));
  }

  Future<void> run(DesktopCommand command) async {
    if (!_running.add(command)) return;
    try {
      await widget.commands[command]?.call();
      if (!mounted && command != DesktopCommand.back) return;
      final feedback = widget.feedback[command]?.call();
      final icon = switch (command) {
        DesktopCommand.volumeUp => Icons.volume_up,
        DesktopCommand.volumeDown => Icons.volume_down,
        DesktopCommand.mute => Icons.volume_off,
        DesktopCommand.refresh => Icons.refresh,
        DesktopCommand.back => Icons.arrow_back,
        DesktopCommand.playPause => Icons.play_arrow,
        DesktopCommand.seekBackward => Icons.replay_5,
        DesktopCommand.seekForward => Icons.forward_5,
        DesktopCommand.fullscreen => Icons.fullscreen,
        DesktopCommand.exitFullscreen => Icons.fullscreen_exit,
        DesktopCommand.sidebar1 ||
        DesktopCommand.sidebar2 ||
        DesktopCommand.sidebar3 ||
        DesktopCommand.sidebar4 =>
          Icons.view_sidebar_outlined,
      };
      DesktopShortcutFeedback.show(feedback?.$1 ?? icon,
          feedback?.$2 ?? DesktopShortcutBindings.labels[command]!);
    } catch (_) {
      SmartDialog.showToast('快捷键操作失败，请重试');
    } finally {
      _running.remove(command);
    }
  }

  @override
  void dispose() {
    DesktopShortcutHost._targets.remove(this);
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Focus(
      focusNode: _focus,
      canRequestFocus: widget.requiresFocus,
      child: TapRegion(
          onTapOutside: widget.requiresFocus ? (_) => _focus.unfocus() : null,
          child: Listener(
              behavior: HitTestBehavior.opaque,
              onPointerDown:
                  widget.requiresFocus ? (_) => _focus.requestFocus() : null,
              child: widget.child)));
}
