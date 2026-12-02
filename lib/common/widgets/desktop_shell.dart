import 'dart:io';
import 'dart:ui' show ViewFocusEvent, ViewFocusState;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'desktop_shortcuts.dart';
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
        child: _SidebarShortcutHints(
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
                        leading: const Padding(
                            padding: EdgeInsets.symmetric(vertical: 24),
                            child: Text('PiliPala',
                                style: TextStyle(fontWeight: FontWeight.w700))),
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
                          final colors = Theme.of(context).colorScheme;
                          final selected = selectedIndex.value == index;
                          final displayHint =
                              hint.length == 3 && hint.startsWith('⌘+')
                                  ? hint.replaceFirst('+', ' ')
                                  : hint;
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
                                    SizedBox(
                                        height: 20,
                                        width: 76,
                                        child: AnimatedOpacity(
                                            key: ValueKey(
                                                'sidebar-hint-opacity-$index'),
                                            opacity: held ? 1 : 0,
                                            duration:
                                                MediaQuery.disableAnimationsOf(
                                                        context)
                                                    ? Duration.zero
                                                    : const Duration(
                                                        milliseconds: 120),
                                            child: ExcludeSemantics(
                                                excluding: !held,
                                                child: IgnorePointer(
                                                    child: Center(
                                                        child: Container(
                                                  key: ValueKey(
                                                      'sidebar-shortcut-hint-$index'),
                                                  padding: const EdgeInsets
                                                      .symmetric(
                                                      horizontal: 5,
                                                      vertical: 1),
                                                  decoration: BoxDecoration(
                                                      color: selected
                                                          ? colors
                                                              .primaryContainer
                                                          : colors
                                                              .surfaceContainerHighest,
                                                      border: Border.all(
                                                          color: colors
                                                              .outlineVariant,
                                                          width: 0.5),
                                                      borderRadius:
                                                          BorderRadius.circular(
                                                              4)),
                                                  child: FittedBox(
                                                      fit: BoxFit.scaleDown,
                                                      child: Text(
                                                          displayHint.isEmpty
                                                              ? '未绑定'
                                                              : displayHint,
                                                          style: TextStyle(
                                                              fontSize: 11,
                                                              color: selected
                                                                  ? colors
                                                                      .onPrimaryContainer
                                                                  : colors
                                                                      .onSurfaceVariant))),
                                                )))))),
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

/// Observes in-app modifier state without consuming navigation shortcuts.
class _SidebarShortcutHints extends StatefulWidget {
  const _SidebarShortcutHints({required this.builder});
  final Widget Function(BuildContext, bool) builder;
  @override
  State<_SidebarShortcutHints> createState() => _SidebarShortcutHintsState();
}

class _SidebarShortcutHintsState extends State<_SidebarShortcutHints>
    with WidgetsBindingObserver {
  bool _held = false;
  bool _focused = true;
  bool _active = true;

  @override
  void initState() {
    super.initState();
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
    if (mounted && _held) setState(() {});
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
