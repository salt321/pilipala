import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';

enum DesktopCommand {
  refresh,
  back,
  playPause,
  seekBackward,
  seekForward,
  fullscreen,
  exitFullscreen
}

class DesktopCommandIntent extends Intent {
  const DesktopCommandIntent(this.command);
  final DesktopCommand command;
}

/// One default binding table; user overrides can later replace this mapping.
class DesktopShortcutHost extends StatelessWidget {
  const DesktopShortcutHost({super.key, required this.child});
  final Widget child;
  static final Map<Object, _DesktopCommandTargetState> _targets = {};
  static Map<ShortcutActivator, Intent> get defaults => {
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

  static _DesktopCommandTargetState? _target(DesktopCommand command) {
    for (final target in _targets.values.toList().reversed) {
      if (target.accepts(command)) return target;
    }
    return null;
  }

  @override
  Widget build(BuildContext context) => Shortcuts(
      shortcuts: defaults,
      child: Actions(
          actions: {DesktopCommandIntent: _DesktopCommandAction()},
          child: Focus(autofocus: true, child: child)));
}

class _DesktopCommandAction extends Action<DesktopCommandIntent> {
  @override
  bool isEnabled(DesktopCommandIntent intent) =>
      !DesktopShortcutHost._editing &&
      (DesktopShortcutHost._target(intent.command) != null ||
          (intent.command == DesktopCommand.back &&
              (Get.key.currentState?.canPop() ?? false)));
  @override
  Object? invoke(DesktopCommandIntent intent) {
    final target = DesktopShortcutHost._target(intent.command);
    if (target != null) {
      unawaited(target.run(intent.command));
    } else if (intent.command == DesktopCommand.back) {
      Get.key.currentState?.maybePop();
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
      this.requiresFocus = false});
  final Map<DesktopCommand, FutureOr<void> Function()> commands;
  final Widget child;
  final bool requiresFocus;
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
