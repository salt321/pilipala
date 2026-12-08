import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:hive/hive.dart';
import 'package:media_kit_video/media_kit_video.dart';
import 'package:pilipala/common/widgets/floating_playback_host.dart';
import 'package:pilipala/common/widgets/playback_exit_setting.dart';
import 'package:pilipala/plugin/pl_player/index.dart';
import 'package:pilipala/services/playback_session.dart';
import 'package:pilipala/services/android_playback_overlay.dart';
import 'package:pilipala/utils/storage.dart';

class _Video extends Fake implements VideoController {}

class _Player extends Fake implements PlPlayerController {
  _Player({bool withTexture = true})
      : videoController = withTexture ? _Video() : null;
  int disposals = 0;
  int pauses = 0;
  final listeners = <Function(PlayerStatus)>[];
  @override
  final VideoController? videoController;
  @override
  final playerStatus = PlPlayerStatus();
  @override
  final durationSeconds = 120.obs;
  @override
  final positionSeconds = 30.obs;
  @override
  void addStatusLister(Function(PlayerStatus) listener) =>
      listeners.add(listener);
  @override
  void removeStatusLister(Function(PlayerStatus) listener) =>
      listeners.remove(listener);
  @override
  Future<void> dispose({String type = 'single'}) async {
    disposals++;
  }

  @override
  Future<void> pause({bool notify = true, bool isInterrupt = false}) async {
    pauses++;
    playerStatus.status.value = PlayerStatus.paused;
  }

  @override
  Future<void> play(
      {bool repeat = false, bool hideControls = true, dynamic duration}) async {
    playerStatus.status.value = PlayerStatus.playing;
  }

  void emit(PlayerStatus status) {
    for (final listener in List.of(listeners)) {
      listener(status);
    }
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final session = PlaybackSession.instance;
  const systemChannel = MethodChannel('pilipala/system_playback');
  final systemCalls = <MethodCall>[];
  late Directory directory;
  final title = '测试视频'.obs;
  PlaybackLease lease(_Player player,
          {String id = 'video',
          VoidCallback? release,
          VoidCallback? resume,
          bool live = false,
          Future<void> Function(int)? skip,
          bool Function(int)? canSkip,
          Future<void> Function()? completed}) =>
      PlaybackLease(
          id: id,
          player: player,
          title: () => title.value,
          release: release ?? () {},
          resume: resume ?? () {},
          completed: completed,
          skip: skip,
          canSkip: canSkip,
          isLive: live);

  setUpAll(() async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(systemChannel, (call) async {
      systemCalls.add(call);
      return call.method == 'permission' ? true : null;
    });
    directory = await Directory.systemTemp.createTemp('playback-session-');
    Hive.init(directory.path);
    GStrorage.setting = await Hive.openBox('playback-session-setting');
  });
  setUp(() async {
    systemCalls.clear();
    await session.setMode(PlaybackExitMode.audio);
  });
  tearDown(() async {
    AndroidPlaybackOverlay.instance.dispose();
    await session.close();
  });

  testWidgets('直接从播放页切后台显示音频条，关闭不销毁页面播放器', (tester) async {
    final player = _Player(withTexture: false);
    session.attach(lease(player, canSkip: (offset) => offset == 1));
    expect(session.detached.value, false);
    final overlay = AndroidPlaybackOverlay.instance;
    overlay.start();
    await tester.runAsync(() => overlay.setEnabled(true));
    await player.play();
    overlay.setBackground(true);
    await tester.pump(const Duration(milliseconds: 600));
    final state = systemCalls
        .lastWhere((call) => call.method == 'update')
        .arguments as Map;
    expect(state['visible'], true);
    expect(state['playing'], true);
    expect(state['previous'], false);
    expect(state['next'], true);
    expect(state['id'], 'video');
    expect(state['position'], 30);
    expect(state['duration'], 120);
    expect(state['live'], false);
    const codec = StandardMethodCodec();
    final response = Completer<void>();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .handlePlatformMessage(
            'pilipala/system_playback',
            codec.encodeMethodCall(const MethodCall('close', {'id': 'video'})),
            (_) => response.complete());
    await tester.pump();
    await response.future;
    await tester.pump(const Duration(milliseconds: 600));
    expect(player.disposals, 0);
    expect(player.playerStatus.playing, false);
    expect(session.active.value?.player, same(player));
    expect((systemCalls.last.arguments as Map)['visible'], false);
    overlay.setBackground(false);
    await tester.pump();
    expect((systemCalls.last.arguments as Map)['visible'], false);
    await tester.runAsync(() => overlay.setEnabled(false));
    overlay.dispose();
    await tester.pump();
  });
  tearDownAll(() async {
    await GStrorage.setting.close();
    await directory.delete(recursive: true);
  });

  testWidgets('系统视频展示复用页面会话，渲染恢复事件不误关小窗', (tester) async {
    final player = _Player(withTexture: false);
    session.attach(lease(player));
    await tester.runAsync(() => session.setMode(PlaybackExitMode.video));
    final overlay = AndroidPlaybackOverlay.instance;
    await tester.pumpWidget(GetMaterialApp(
      builder: (_, child) => FloatingPlaybackHost(child: child!),
      home: const Scaffold(body: Text('原播放页面')),
    ));
    await tester.runAsync(() => overlay.setEnabled(true));
    overlay.setBackground(true);
    await tester.pump(const Duration(milliseconds: 600));
    expect((systemCalls.last.arguments as Map)['mode'], 'video');
    const codec = StandardMethodCodec();
    Future<void> presentation(bool visible) async {
      final completed = Completer<void>();
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .handlePlatformMessage(
              'pilipala/system_playback',
              codec.encodeMethodCall(MethodCall('videoPresentation',
                  {'visible': visible, 'foreground': !visible})),
              (_) => completed.complete());
      await tester.pump();
      await completed.future;
      await tester.pump();
    }

    await presentation(true);
    expect(find.text('原播放页面'), findsNothing);
    expect(find.byIcon(Icons.open_in_full), findsOneWidget);
    expect(systemCalls.any((call) => call.method == 'videoReady'), true);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump(const Duration(milliseconds: 600));
    expect(overlay.videoPresented.value, true);
    expect(
        (systemCalls.lastWhere((call) => call.method == 'update').arguments
            as Map)['visible'],
        true);
    await presentation(false);
    expect(find.text('原播放页面'), findsOneWidget);
    expect(session.active.value?.player, same(player));
    expect(player.disposals, 0);
    await tester.runAsync(() => overlay.setEnabled(false));
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
  });

  test('离页保留同一播放器，恢复不释放，关闭只释放一次', () async {
    final player = _Player();
    var releases = 0;
    var restores = 0;
    session.attach(
        lease(player, release: () => releases++, resume: () => restores++));
    session.leave('video');
    await Future<void>.delayed(Duration.zero);
    expect(session.detached.value, true);
    expect(player.disposals, 0);
    session.restore();
    expect(restores, 1);
    expect(session.active.value!.player, same(player));
    expect(session.detached.value, false);
    await session.close();
    await session.close();
    expect(releases, 1);
    expect(player.disposals, 1);
    expect(player.listeners, isEmpty);
  });

  test('旧页面迟到的退出不会影响新会话', () async {
    final old = _Player();
    final current = _Player();
    session.attach(lease(old, id: 'old'));
    session.leave('old');
    session.attach(lease(current, id: 'new'));
    await Future<void>.delayed(Duration.zero);
    expect(session.owns('new'), true);
    expect(session.detached.value, false);
    expect(current.disposals, 0);
    expect(old.pauses, 1);
    expect(old.listeners, isEmpty);
  });

  test('会话切歌复用回调且拒绝并发和不可用方向', () async {
    final gate = Completer<void>();
    final calls = <int>[];
    session.attach(lease(_Player(),
        canSkip: (offset) => offset == 1,
        skip: (offset) async {
          calls.add(offset);
          await gate.future;
        }));
    final pending = session.skip(1);
    await session.skip(1);
    await session.skip(-1);
    expect(calls, [1]);
    expect(session.skipping.value, true);
    gate.complete();
    await pending;
    expect(session.skipping.value, false);
    session.attach(lease(_Player(), id: 'live', live: true));
    await session.skip(1);
    expect(calls, [1]);
  });

  test('退出方式持久保存，停止模式退出释放播放器', () async {
    await session.setMode(PlaybackExitMode.stop);
    expect(GStrorage.setting.get(PlaybackSession.modeKey), 'stop');
    final player = _Player();
    session.attach(lease(player));
    session.leave('video');
    await Future<void>.delayed(Duration.zero);
    expect(session.active.value, isNull);
    expect(player.disposals, 1);
  });

  test('离页后完成事件继续执行队列，重复事件不会并发推进', () async {
    final player = _Player();
    final gate = Completer<void>();
    var advances = 0;
    session.attach(lease(player, completed: () {
      advances++;
      return gate.future;
    }));
    session.leave('video');
    await Future<void>.delayed(Duration.zero);
    player.emit(PlayerStatus.completed);
    player.emit(PlayerStatus.completed);
    expect(advances, 1);
    gate.complete();
    await Future<void>.delayed(Duration.zero);
  });

  testWidgets('菜单退出设置只显示图标文字，设置页保留当前值', (tester) async {
    await tester.pumpWidget(const MaterialApp(
        home: Scaffold(
            body: Column(
      children: [PlaybackExitSetting(), PlaybackExitSetting(menuStyle: false)],
    ))));
    final rows = tester
        .widgetList<ListTile>(find.byType(ListTile))
        .where(
            (row) => row.title is Text && (row.title! as Text).data == '离开播放页后')
        .toList();
    expect((rows.first.leading! as Icon).icon,
        Icons.picture_in_picture_alt_outlined);
    expect((rows.first.leading! as Icon).size, 20);
    expect(rows.first.dense, true);
    expect(rows.first.trailing, isNull);
    expect(rows.first.subtitle, isNull);
    expect(rows.last.leading, isNull);
    expect((rows.last.trailing! as Text).data, PlaybackExitMode.audio.label);
    await tester.tap(find.text('离开播放页后').first);
    await tester.pumpAndSettle();
    expect(find.byType(SimpleDialog), findsNothing);
    expect(find.byType(SwitchListTile), findsNothing);
    expect(find.text('取消'), findsOneWidget);
    expect(find.text('停止播放'), findsOneWidget);
    expect(find.text('视频小窗'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('小窗点击只显示控件，双指缩放不误触且按钮可返回', (tester) async {
    await tester.runAsync(() => session.setMode(PlaybackExitMode.video));
    final player = _Player(withTexture: false);
    var restores = 0;
    final skips = <int>[];
    session.attach(lease(player,
        resume: () => restores++,
        canSkip: (_) => true,
        skip: (offset) async {
          skips.add(offset);
        }));
    // Exercise layout/gestures without creating a native video texture.
    session.detached.value = true;
    await tester.pumpWidget(GetMaterialApp(
        home: const Scaffold(),
        builder: (_, child) => FloatingPlaybackHost(child: child!)));
    await tester.pumpAndSettle();
    final surface = find.byKey(const ValueKey('floating-playback-drag'));
    var rect = tester.getRect(surface);
    await tester.tapAt(rect.topLeft + const Offset(100, 30));
    await tester.pumpAndSettle();
    expect(restores, 0);
    expect(
        tester
            .widget<AnimatedOpacity>(
                find.byKey(const ValueKey('mini-video-controls')))
            .opacity,
        1);
    final center = rect.topLeft + Offset(rect.width / 2, 50);
    final first =
        await tester.startGesture(center - const Offset(90, 0), pointer: 1);
    final second =
        await tester.startGesture(center + const Offset(90, 0), pointer: 2);
    await first.moveTo(center - const Offset(70, 0));
    await second.moveTo(center + const Offset(70, 0));
    await tester.pump();
    await first.moveTo(center - const Offset(5, 0));
    await second.moveTo(center + const Offset(5, 0));
    await tester.pump();
    rect = tester.getRect(surface);
    expect(rect.width, closeTo(200, .1));
    expect(find.text('测试视频'), findsNothing);
    expect(find.byTooltip('关闭播放'), findsOneWidget);
    for (final tooltip in ['上一首', '继续播放', '下一首']) {
      final button = tester.getRect(find.byTooltip(tooltip));
      expect(button.left, greaterThanOrEqualTo(rect.left));
      expect(button.right, lessThanOrEqualTo(rect.right));
      expect(button.bottom, lessThanOrEqualTo(rect.top + rect.width * 9 / 16));
    }
    await first.moveTo(center - const Offset(800, 0));
    await second.moveTo(center + const Offset(800, 0));
    await tester.pump();
    rect = tester.getRect(surface);
    expect(rect.left, greaterThanOrEqualTo(0));
    expect(rect.top, greaterThanOrEqualTo(0));
    expect(rect.right, lessThanOrEqualTo(800));
    expect(rect.bottom, lessThanOrEqualTo(600));
    expect(rect.width, greaterThan(300));
    await first.up();
    await second.up();
    await tester.pumpAndSettle();
    expect(restores, 0);
    expect(
        tester
            .widget<AnimatedOpacity>(
                find.byKey(const ValueKey('mini-video-controls')))
            .opacity,
        0);
    await tester.tap(find.byKey(const ValueKey('mini-video-tap-surface')));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('下一首'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('上一首'));
    await tester.pumpAndSettle();
    expect(skips, [1, -1]);
    expect(restores, 0);
    await tester.tap(find.byTooltip('返回播放页'));
    await tester.pumpAndSettle();
    expect(restores, 1);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('返回区域完整可点，控制按钮独立，拖动优先于关闭', (tester) async {
    final player = _Player();
    var restores = 0;
    final skips = <int>[];
    session.attach(lease(player,
        resume: () => restores++,
        canSkip: (_) => true,
        skip: (offset) async {
          skips.add(offset);
        }));
    session.leave('video');
    await tester.pumpWidget(GetMaterialApp(
      home: const Scaffold(),
      builder: (_, child) => FloatingPlaybackHost(child: child!),
    ));
    await tester.pumpAndSettle();
    final open = find.byKey(const ValueKey('floating-playback-open'));
    for (final fraction in [.1, .5, .98]) {
      final rect = tester.getRect(open);
      await tester
          .tapAt(Offset(rect.left + rect.width * fraction, rect.center.dy));
      await tester.pumpAndSettle();
      session.leave('video');
      await tester.pumpAndSettle();
    }
    expect(restores, 3);
    expect(tester.getRect(open).right,
        lessThanOrEqualTo(tester.getRect(find.byTooltip('上一首')).left));
    await tester.tap(find.byTooltip('下一首'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('上一首'));
    await tester.pumpAndSettle();
    expect(skips, [1, -1]);
    expect(restores, 3);
    await tester.tap(find.byTooltip('继续播放'));
    await tester.pump();
    expect(restores, 3);
    expect(player.playerStatus.playing, true);
    await tester.drag(find.byTooltip('关闭播放'), const Offset(-80, -40));
    await tester.pumpAndSettle();
    expect(player.disposals, 0);
    expect(restores, 3);
    expect(session.detached.value, true);
    await tester.tap(find.byTooltip('关闭播放'));
    await tester.pumpAndSettle();
    expect(player.disposals, 1);
    expect(restores, 3);
    expect(session.active.value, isNull);
    expect(find.byKey(const ValueKey('floating-playback-drag')), findsNothing);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('音频条显示并控制当前播放器，直播隐藏进度条', (tester) async {
    final player = _Player();
    session.attach(lease(player));
    session.leave('video');
    await tester.pumpWidget(GetMaterialApp(
        home: const Scaffold(),
        builder: (_, child) => FloatingPlaybackHost(child: child!)));
    await tester.pumpAndSettle();
    expect(find.text('测试视频'), findsOneWidget);
    expect(find.byType(Slider), findsOneWidget);
    final dragSurface = find.byKey(const ValueKey('floating-playback-drag'));
    final gesture =
        await tester.startGesture(tester.getCenter(find.text('测试视频')));
    await gesture.moveBy(const Offset(-30, 0));
    await tester.pump();
    final beforeDrag = tester.getTopLeft(dragSurface);
    // Multiple input events in a single frame must not overwrite displacement.
    for (var i = 0; i < 10; i++) {
      await gesture.moveBy(const Offset(-5, -3));
    }
    await tester.pump();
    final afterDrag = tester.getTopLeft(dragSurface);
    expect(afterDrag.dx - beforeDrag.dx, closeTo(-50, .01));
    expect(afterDrag.dy - beforeDrag.dy, closeTo(-30, .01));
    await gesture.up();
    await tester.tap(find.byTooltip('继续播放'));
    await tester.pump();
    expect(player.playerStatus.playing, true);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await tester.pump();
    expect(player.playerStatus.paused, true);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.runAsync(
        () => GStrorage.setting.put(SettingBoxKey.enableBackgroundPlay, true));
    await player.play();
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await tester.pump();
    expect(player.playerStatus.playing, true);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.runAsync(
        () => GStrorage.setting.put(SettingBoxKey.enableBackgroundPlay, false));
    session.attach(lease(player, id: 'live', live: true));
    session.leave('live');
    await tester.pumpAndSettle();
    expect(find.byType(Slider), findsNothing);
    expect(
        tester
            .widget<IconButton>(
                find.widgetWithIcon(IconButton, Icons.skip_next))
            .onPressed,
        isNull);
    expect(
        tester
            .widget<IconButton>(
                find.widgetWithIcon(IconButton, Icons.skip_previous))
            .onPressed,
        isNull);
    expect(find.byTooltip('播放设置'), findsNothing);
    expect(find.byType(PlaybackExitSetting), findsNothing);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });
}
