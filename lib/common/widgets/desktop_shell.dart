import 'dart:io';
import 'dart:ui' show ViewFocusEvent, ViewFocusState;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'desktop_shortcuts.dart';
import 'desktop_mascot.dart';
import 'desktop_network_monitor.dart';
import 'package:pilipala/utils/login.dart';
import 'package:pilipala/plugin/pl_player/controller.dart';
import 'package:get/get.dart';
import 'package:pilipala/models/common/dynamic_badge_mode.dart';
import 'package:pilipala/pages/main/controller.dart';

/// Persistent desktop navigation lives outside the application's Navigator.
class DesktopShell extends StatelessWidget {
  const DesktopShell({super.key, required this.child});
  final Widget child;
  static bool get supported =>
      Platform.isMacOS || Platform.isWindows || Platform.isLinux;
  static final ready = false.obs;
  static final selectedIndex = 0.obs;
  static final _immersiveOwners = <Object>{};
  static final _immersive = false.obs;
  static void Function(int)? onSelectTab;

  static void _selectTab(int index) {
    Get.key.currentState?.popUntil((route) => route.isFirst);
    onSelectTab?.call(index);
  }

  static List<String> _shortcutLabels() {
    if (!ready.value || _immersive.value || onSelectTab == null) return [];
    final bars = Get.find<MainController>().navigationBars;
    assert(bars.length <= desktopSidebarCommands.length,
        'New sidebar destinations require new desktop shortcut commands and bindings.');
    return bars.map<String>((item) => item['label'] as String).toList();
  }

  @override
  Widget build(BuildContext context) {
    if (!supported) return child;
    return DesktopShortcutHost(
        sidebarLabels: _shortcutLabels,
        onSidebarSelect: _selectTab,
        child: DesktopShortcutHints(
            builder: (context, held) => Material(child: Obx(() {
                  final visible = ready.value &&
                      !_immersive.value &&
                      Get.find<MainController>().navigationBars.length > 1;
                  final bindings =
                      visible ? DesktopShortcutBindings.current : null;
                  return Row(children: [
                    if (visible)
                      NavigationRail(
                        minWidth: 96,
                        selectedIndex: selectedIndex.value,
                        labelType: NavigationRailLabelType.all,
                        leading: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            child: DesktopNetworkMonitor(
                                builder: (context, disconnected) => Obx(() {
                                      final player =
                                          PlPlayerController.activePlayer;
                                      return DesktopMascot(
                                          loginSuccessVersion: LoginUtils
                                              .loginSuccessVersion.value,
                                          disconnected: disconnected,
                                          loading: player != null &&
                                              (player.dataStatus.loading ||
                                                  (player.dataStatus.loaded &&
                                                      player
                                                          .isBuffering.value &&
                                                      !player.playerStatus
                                                          .completed)),
                                          playbackIdentity: player == null
                                              ? null
                                              : (
                                                  player,
                                                  player.previewBvid,
                                                  player.previewCid
                                                ),
                                          paused: player != null &&
                                              player.dataStatus.loaded &&
                                              player.playerStatus.paused,
                                          playing: player != null &&
                                              player.playerStatus.playing &&
                                              player.dataStatus.loaded &&
                                              !player.isBuffering.value);
                                    }))),
                        onDestinationSelected: _selectTab,
                        destinations: Get.find<MainController>()
                            .navigationBars
                            .asMap()
                            .entries
                            .map<NavigationRailDestination>((entry) {
                          final item = entry.value;
                          final index = entry.key;
                          final hint = bindings != null &&
                                  index < desktopSidebarCommands.length
                              ? bindings[desktopSidebarCommands[index]]!
                                  .map(DesktopShortcutBindings.describe)
                                  .join(' / ')
                              : '';
                          final controller = Get.find<MainController>();
                          final selected = selectedIndex.value == index;
                          return NavigationRailDestination(
                              icon: Badge(
                                  isLabelVisible:
                                      controller.dynamicBadgeType.value !=
                                              DynamicBadgeMode.hidden &&
                                          item['count'] > 0,
                                  label: controller.dynamicBadgeType.value ==
                                          DynamicBadgeMode.number
                                      ? Text('${item['count']}')
                                      : null,
                                  child: item['icon']),
                              selectedIcon: item['selectIcon'],
                              label: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(item['label']),
                                    DesktopShortcutKeycap(
                                        text: hint,
                                        visible: held,
                                        selected: selected,
                                        opacityKey: ValueKey(
                                            'sidebar-hint-opacity-$index'),
                                        labelKey: ValueKey(
                                            'sidebar-shortcut-hint-$index')),
                                  ]));
                        }).toList(),
                      ),
                    if (visible) const VerticalDivider(width: 1),
                    Expanded(
                        key: const ValueKey('desktop-route-content'),
                        child: LayoutBuilder(builder: (context, constraints) {
                          return MediaQuery(
                              data: MediaQuery.of(context)
                                  .copyWith(size: constraints.biggest),
                              child: child);
                        })),
                  ]);
                }))));
  }
}

/// Shared presentation only; callers supply the resolved user binding.
class DesktopShortcutKeycap extends StatelessWidget {
  const DesktopShortcutKeycap(
      {super.key,
      required this.text,
      required this.visible,
      this.selected = false,
      this.width = 76,
      this.opacityKey,
      this.labelKey});
  final String text;
  final bool visible, selected;
  final double width;
  final Key? opacityKey, labelKey;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final label = text.length == 3 && text.startsWith('⌘+')
        ? text.replaceFirst('+', ' ')
        : text;
    return SizedBox(
        height: 20,
        width: width,
        child: AnimatedOpacity(
          key: opacityKey,
          opacity: visible ? 1 : 0,
          duration: MediaQuery.disableAnimationsOf(context)
              ? Duration.zero
              : const Duration(milliseconds: 120),
          child: ExcludeSemantics(
              excluding: !visible,
              child: IgnorePointer(
                child: Center(
                    child: Container(
                  key: labelKey,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                  decoration: BoxDecoration(
                      color: selected
                          ? colors.primaryContainer
                          : colors.surfaceContainerHighest,
                      border:
                          Border.all(color: colors.outlineVariant, width: 0.5),
                      borderRadius: BorderRadius.circular(4)),
                  child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(label.isEmpty ? '未绑定' : label,
                          style: TextStyle(
                              fontSize: 11,
                              color: selected
                                  ? colors.onPrimaryContainer
                                  : colors.onSurfaceVariant))),
                )),
              )),
        ));
  }
}

/// Observes in-app modifier state without consuming navigation shortcuts.
class DesktopShortcutHints extends StatefulWidget {
  const DesktopShortcutHints({super.key, required this.builder});
  final Widget Function(BuildContext, bool) builder;
  @override
  State<DesktopShortcutHints> createState() => _DesktopShortcutHintsState();
}

class _DesktopShortcutHintsState extends State<DesktopShortcutHints>
    with WidgetsBindingObserver {
  bool _held = false;
  bool _focused = true;
  bool _active = true;

  @override
  void initState() {
    super.initState();
    _held = Platform.isMacOS
        ? HardwareKeyboard.instance.isMetaPressed
        : HardwareKeyboard.instance.isControlPressed;
    HardwareKeyboard.instance.addHandler(_onKey);
    WidgetsBinding.instance.addObserver(this);
    DesktopShortcutBindings.revision.addListener(_bindingsChanged);
  }

  bool _onKey(KeyEvent event) {
    final keyboard = HardwareKeyboard.instance;
    final held = _focused &&
        _active &&
        (Platform.isMacOS ? keyboard.isMetaPressed : keyboard.isControlPressed);
    _setHeld(held);
    return false;
  }

  void _setHeld(bool held) {
    if (mounted && _held != held) setState(() => _held = held);
  }

  void _bindingsChanged() {
    if (mounted) setState(() {});
  }

  @override
  void didChangeViewFocus(ViewFocusEvent event) {
    _focused = event.state == ViewFocusState.focused;
    if (!_focused) _setHeld(false);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _active = state == AppLifecycleState.resumed;
    if (!_active) _setHeld(false);
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_onKey);
    WidgetsBinding.instance.removeObserver(this);
    DesktopShortcutBindings.revision.removeListener(_bindingsChanged);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(context, _held);
}

/// Token-based ownership prevents a closing player restoring another's rail.
class DesktopImmersiveScope extends StatefulWidget {
  const DesktopImmersiveScope(
      {super.key, required this.active, required this.child});
  final bool active;
  final Widget child;
  @override
  State<DesktopImmersiveScope> createState() => _DesktopImmersiveScopeState();
}

class _DesktopImmersiveScopeState extends State<DesktopImmersiveScope> {
  final _owner = Object();
  void _sync() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (widget.active) {
        DesktopShell._immersiveOwners.add(_owner);
      } else {
        DesktopShell._immersiveOwners.remove(_owner);
      }
      DesktopShell._immersive.value = DesktopShell._immersiveOwners.isNotEmpty;
    });
  }

  @override
  void initState() {
    super.initState();
    _sync();
  }

  @override
  void didUpdateWidget(DesktopImmersiveScope oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.active != widget.active) _sync();
  }

  @override
  void dispose() {
    DesktopShell._immersiveOwners.remove(_owner);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      DesktopShell._immersive.value = DesktopShell._immersiveOwners.isNotEmpty;
    });
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
