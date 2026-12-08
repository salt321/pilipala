import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:pilipala/services/playback_session.dart';
import 'package:pilipala/services/android_playback_overlay.dart';
import 'playback_options_sheet.dart';

/// The same persisted preference in application and player settings.
class PlaybackExitSetting extends StatelessWidget {
  const PlaybackExitSetting({super.key, this.menuStyle = true});

  /// Player menus use icon/text rows; the settings page retains its value label.
  final bool menuStyle;

  @override
  Widget build(BuildContext context) {
    final session = PlaybackSession.instance;
    return Column(mainAxisSize: MainAxisSize.min, children: [
      Obx(() => ListTile(
            dense: menuStyle,
            leading: menuStyle
                ? const Icon(Icons.picture_in_picture_alt_outlined, size: 20)
                : null,
            title: Text('离开播放页后',
                style: menuStyle ? const TextStyle(fontSize: 14) : null),
            trailing: menuStyle ? null : Text(session.mode.value.label),
            enabled: !session.saving.value,
            onTap: () => showPlaybackOptionsSheet<void>(
                context: context,
                builder: (context) =>
                    Column(mainAxisSize: MainAxisSize.min, children: [
                      const ListTile(title: Text('离开播放页后')),
                      for (final mode in PlaybackExitMode.values)
                        ListTile(
                            onTap: () {
                              Navigator.pop(context);
                              session.setMode(mode);
                            },
                            title: Row(children: [
                              Expanded(child: Text(mode.label)),
                              if (session.mode.value == mode)
                                const Icon(Icons.check, size: 20),
                            ])),
                    ])),
          )),
      if (AndroidPlaybackOverlay.supported)
        Obx(() {
          final overlay = AndroidPlaybackOverlay.instance;
          return ListTile(
            dense: menuStyle,
            leading:
                menuStyle ? const Icon(Icons.layers_outlined, size: 20) : null,
            title: Text('系统悬浮播放',
                style: menuStyle ? const TextStyle(fontSize: 14) : null),
            enabled: !overlay.saving.value,
            trailing:
                menuStyle ? null : Text(overlay.enabled.value ? '开启' : '关闭'),
            onTap: () async {
              final enabled = await showPlaybackOptionsSheet<bool>(
                context: context,
                builder: (context) =>
                    Column(mainAxisSize: MainAxisSize.min, children: [
                  const ListTile(title: Text('系统悬浮播放')),
                  for (final value in [true, false])
                    ListTile(
                      title: Text(value ? '开启' : '关闭'),
                      trailing: overlay.enabled.value == value
                          ? const Icon(Icons.check)
                          : null,
                      onTap: () => Navigator.pop(context, value),
                    ),
                ]),
              );
              if (context.mounted && enabled != null) {
                await overlay.setEnabled(enabled);
              }
            },
          );
        }),
    ]);
  }
}
