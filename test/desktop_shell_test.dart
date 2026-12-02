import 'dart:io';
import 'dart:ui' show ViewFocusEvent, ViewFocusState, ViewFocusDirection;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:hive/hive.dart';
import 'package:pilipala/common/widgets/desktop_shell.dart';
import 'package:pilipala/common/widgets/desktop_shortcuts.dart';
import 'package:pilipala/models/common/nav_bar_config.dart';
import 'package:pilipala/common/widgets/desktop_page_frame.dart';
import 'package:pilipala/pages/main/controller.dart';
import 'package:pilipala/utils/storage.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory directory;
  setUpAll(() async {
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(
        const MethodChannel('dev.fluttercommunity.plus/connectivity'),
        (_) async => ['wifi']);
    messenger.setMockMethodCallHandler(
        const MethodChannel('dev.fluttercommunity.plus/connectivity_status'),
        (_) async => null);
    directory = await Directory.systemTemp.createTemp('desktop-shell-');
    Hive.init(directory.path);
    GStrorage.setting = await Hive.openBox('setting');
    GStrorage.userInfo = await Hive.openBox('user');
  });
  setUp(() {
    Get.testMode = true;
    Get.put<MainController>(_TestMainController());
    DesktopShell.ready.value = true;
    DesktopShell.selectedIndex.value = 0;
  });
  tearDown(() async {
    DesktopShell.ready.value = false;
    DesktopShell.onSelectTab = null;
    Get.reset();
  });
  tearDownAll(() async {
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(
        const MethodChannel('dev.fluttercommunity.plus/connectivity'), null);
    messenger.setMockMethodCallHandler(
        const MethodChannel('dev.fluttercommunity.plus/connectivity_status'),
        null);
    await Hive.close();
    await directory.delete(recursive: true);
  });

  test('every default sidebar destination has a shortcut slot', () {
    expect(desktopSidebarCommands.length,
        greaterThanOrEqualTo(defaultNavigationBars.length));
  });

  testWidgets(
      'modifier reveals live sidebar bindings without moving navigation',
      (tester) async {
    var selected = -1;
    DesktopShell.onSelectTab = (index) => selected = index;
    await tester.pumpWidget(GetMaterialApp(
      builder: (_, child) => DesktopShell(child: child!),
      home: const Scaffold(body: SizedBox.expand()),
    ));
    await tester.pumpAndSettle();
    final navigator = Get.key.currentState;
    final rail = tester.getRect(find.byType(NavigationRail));
    final hint = find.byKey(const ValueKey('sidebar-shortcut-hint-0'));
    final opacity = find.byKey(const ValueKey('sidebar-hint-opacity-0'));
    expect(tester.widget<AnimatedOpacity>(opacity).opacity, 0);
    final modifier = Platform.isMacOS
        ? LogicalKeyboardKey.metaLeft
        : LogicalKeyboardKey.controlLeft;
    await tester.sendKeyDownEvent(modifier);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 120));
    expect(hint, findsOneWidget);
    expect(find.text(Platform.isMacOS ? '⌘ 1' : 'Ctrl+1'), findsOneWidget);
    final colors = Theme.of(tester.element(hint)).colorScheme;
    expect((tester.widget<Container>(hint).decoration as BoxDecoration).color,
        colors.primaryContainer);
    final otherHint = find.byKey(const ValueKey('sidebar-shortcut-hint-1'));
    expect(
        (tester.widget<Container>(otherHint).decoration as BoxDecoration).color,
        colors.surfaceContainerHighest);
    expect(tester.getRect(find.byType(NavigationRail)), rail);
    expect(Get.key.currentState, same(navigator));
    await tester.sendKeyEvent(LogicalKeyboardKey.digit2);
    await tester.pump();
    expect(selected, 1);
    await tester.runAsync(() => DesktopShortcutBindings.save(
        DesktopCommand.sidebar1,
        const SingleActivator(LogicalKeyboardKey.keyA,
            control: true, shift: true)));
    await tester.pump();
    expect(find.text('Ctrl+Shift+A'), findsOneWidget);
    expect(tester.widget<AnimatedOpacity>(opacity).duration,
        const Duration(milliseconds: 120));
    await tester.pump(const Duration(milliseconds: 120));
    await tester.sendKeyUpEvent(modifier);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 60));
    final fade = tester.widget<FadeTransition>(find
        .descendant(of: opacity, matching: find.byType(FadeTransition))
        .first);
    expect(fade.opacity.value, greaterThan(0));
    expect(fade.opacity.value, lessThan(1));
    await tester.pump(const Duration(milliseconds: 60));
    await tester.pump();
    expect(tester.widget<AnimatedOpacity>(opacity).opacity, 0);
    await tester.sendKeyDownEvent(modifier);
    await tester.pump();
    expect(hint, findsOneWidget);
    tester.binding.handleViewFocusChanged(ViewFocusEvent(
        viewId: tester.view.viewId,
        state: ViewFocusState.unfocused,
        direction: ViewFocusDirection.undefined));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 120));
    await tester.pump();
    expect(tester.widget<AnimatedOpacity>(opacity).opacity, 0);
    tester.binding.handleViewFocusChanged(ViewFocusEvent(
        viewId: tester.view.viewId,
        state: ViewFocusState.focused,
        direction: ViewFocusDirection.undefined));
    await tester.sendKeyUpEvent(modifier);
    await tester.pumpWidget(const SizedBox());
    await tester.sendKeyDownEvent(modifier);
    await tester.sendKeyUpEvent(modifier);
    expect(tester.takeException(), isNull);
    await tester.runAsync(() => DesktopShortcutBindings.reset());
  });

  testWidgets('sidebar keys follow current order and respect input and dialogs',
      (tester) async {
    var selected = -1;
    DesktopShell.onSelectTab = (index) => selected = index;
    await tester.pumpWidget(GetMaterialApp(
      builder: (_, child) => DesktopShell(child: child!),
      home: const Scaffold(body: TextField()),
    ));
    await tester.pumpAndSettle();
    final modifier = Platform.isMacOS
        ? LogicalKeyboardKey.metaLeft
        : LogicalKeyboardKey.controlLeft;
    Future<void> press(LogicalKeyboardKey digit) async {
      await tester.sendKeyDownEvent(modifier);
      await tester.sendKeyEvent(digit);
      await tester.sendKeyUpEvent(modifier);
      await tester.pump();
    }

    await press(LogicalKeyboardKey.digit2);
    expect(selected, 1);
    await press(LogicalKeyboardKey.digit1);
    expect(selected, 0);
    await press(LogicalKeyboardKey.digit4);
    expect(selected, 0); // Test shell has only two destinations.
    await tester.tap(find.byType(TextField));
    await tester.pump();
    await press(LogicalKeyboardKey.digit2);
    expect(selected, 0);
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pump();
    showDialog<void>(
        context: Get.key.currentContext!,
        builder: (_) => const AlertDialog(title: Text('modal')));
    await tester.pumpAndSettle();
    await press(LogicalKeyboardKey.digit2);
    expect(selected, 0);
    expect(find.text('modal'), findsOneWidget);
    Get.key.currentState!.pop();
    await tester.pumpAndSettle();
    Get.key.currentState!.push(MaterialPageRoute<void>(
        builder: (_) => const Scaffold(body: Text('detail'))));
    await tester.pumpAndSettle();
    await press(LogicalKeyboardKey.digit2);
    await tester.pumpAndSettle();
    expect(selected, 1);
    expect(Get.key.currentState!.canPop(), isFalse);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('sidebar persists across routes and restores after fullscreen',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(1200, 760));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final fullScreen = ValueNotifier(false);
    var selected = -1;
    DesktopShell.onSelectTab = (index) => selected = index;
    await tester.pumpWidget(GetMaterialApp(
      builder: (context, child) => DesktopShell(child: child!),
      home: Scaffold(
          body: Builder(
              builder: (context) => TextButton(
                  child: const Text('打开详情'),
                  onPressed: () =>
                      Navigator.of(context).push(MaterialPageRoute<void>(
                          builder: (_) => ValueListenableBuilder<bool>(
                                valueListenable: fullScreen,
                                builder: (_, active, __) =>
                                    DesktopImmersiveScope(
                                        active: active,
                                        child: const Scaffold(
                                            body: Center(child: Text('详情内容')))),
                              )))))),
    ));
    await tester.pumpAndSettle();
    expect(find.byType(NavigationRail), findsOneWidget);
    final navigator = Get.key.currentState;
    await tester.tap(find.text('打开详情'));
    await tester.pumpAndSettle();
    expect(find.text('详情内容'), findsOneWidget);
    expect(find.byType(NavigationRail), findsOneWidget);
    fullScreen.value = true;
    await tester.pumpAndSettle();
    expect(find.byType(NavigationRail), findsNothing);
    expect(Get.key.currentState, same(navigator));
    expect(find.text('详情内容'), findsOneWidget);
    fullScreen.value = false;
    await tester.pumpAndSettle();
    expect(find.byType(NavigationRail), findsOneWidget);
    await tester.tap(find.text('动态'));
    await tester.pumpAndSettle();
    expect(selected, 1);
    expect(find.text('打开详情'), findsOneWidget);
    await tester.tap(find.text('打开详情'));
    await tester.pumpAndSettle();
    fullScreen.value = true;
    await tester.pumpAndSettle();
    Get.key.currentState!.pop();
    await tester.pumpAndSettle();
    expect(find.byType(NavigationRail), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    await tester.pumpAndSettle();
    fullScreen.dispose();
  });

  testWidgets('desktop content frame limits reading width', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1400, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(const MaterialApp(
        home: DesktopPageFrame(
            maxWidth: 860,
            child: Scaffold(body: SizedBox.expand(key: ValueKey('content'))))));
    expect(tester.getSize(find.byKey(const ValueKey('content'))).width, 860);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });
}

/// Avoid account requests: tests exercise navigation, not the unread API.
class _TestMainController extends MainController {
  @override
  // Deliberately skip production account/unread initialization in this double.
  // ignore: must_call_super
  void onInit() {
    navigationBars.assignAll([
      {
        'label': '首页',
        'icon': const Icon(Icons.home_outlined),
        'selectIcon': const Icon(Icons.home),
        'count': 0
      },
      {
        'label': '动态',
        'icon': const Icon(Icons.feed_outlined),
        'selectIcon': const Icon(Icons.feed),
        'count': 0
      },
    ]);
  }
}
