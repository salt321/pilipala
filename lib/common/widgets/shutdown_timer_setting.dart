import 'package:flutter/material.dart';
import 'package:pilipala/services/shutdown_timer_service.dart';
import 'playback_options_sheet.dart';

Future<T?> _chooseTimerOption<T>(BuildContext context, String title,
        Map<T, String> options, T current) =>
    showPlaybackOptionsSheet<T>(
      context: context,
      builder: (context) => Column(mainAxisSize: MainAxisSize.min, children: [
        ListTile(title: Text(title)),
        for (final option in options.entries)
          ListTile(
            title: Text(option.value),
            trailing: option.key == current ? const Icon(Icons.check) : null,
            onTap: () => Navigator.pop(context, option.key),
          ),
      ]),
    );

/// Presentation only: the existing service owns and cancels the actual timer.
Future<void> showShutdownTimerSettings(BuildContext context) async {
  final timer = shutdownTimerService;
  await showPlaybackOptionsSheet<void>(
    context: context,
    builder: (context) => StatefulBuilder(builder: (context, update) {
      return Column(mainAxisSize: MainAxisSize.min, children: [
        const ListTile(title: Text('定时关闭')),
        ListTile(
          leading: const Icon(Icons.timer_outlined),
          title: const Text('关闭时间'),
          trailing: Text(timer.scheduledExitInMinutes < 0
              ? '禁用'
              : '${timer.scheduledExitInMinutes} 分钟后'),
          onTap: () async {
            final minutes = await _chooseTimerOption(
                context,
                '关闭时间',
                {-1: '禁用', 15: '15 分钟后', 30: '30 分钟后', 60: '60 分钟后'},
                timer.scheduledExitInMinutes);
            if (!context.mounted || minutes == null) return;
            timer.scheduledExitInMinutes = minutes;
            timer.startShutdownTimer();
            update(() {});
          },
        ),
        ListTile(
          leading: const Icon(Icons.hourglass_bottom),
          title: const Text('等待当前视频结束'),
          trailing: Text(timer.waitForPlayingCompleted ? '开启' : '关闭'),
          onTap: () async {
            final enabled = await _chooseTimerOption(context, '等待当前视频结束',
                {true: '开启', false: '关闭'}, timer.waitForPlayingCompleted);
            if (!context.mounted || enabled == null) return;
            update(() => timer.waitForPlayingCompleted = enabled);
          },
        ),
        ListTile(
          leading: const Icon(Icons.stop_circle_outlined),
          title: const Text('到时执行'),
          trailing: Text(timer.exitApp ? '退出 App' : '暂停播放'),
          onTap: () async {
            final exitApp = await _chooseTimerOption(context, '到时执行',
                {false: '暂停播放', true: '退出 App'}, timer.exitApp);
            if (!context.mounted || exitApp == null) return;
            update(() => timer.exitApp = exitApp);
          },
        ),
      ]);
    }),
  );
}
