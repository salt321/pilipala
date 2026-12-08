import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:pilipala/services/playback_session.dart';
import 'package:pilipala/services/android_playback_overlay.dart';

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
            onTap: () => showDialog<void>(
                context: context,
                builder: (context) =>
                    SimpleDialog(title: const Text('离开播放页后'), children: [
                      for (final mode in PlaybackExitMode.values)
                        SimpleDialogOption(
                            onPressed: () {
                              Navigator.pop(context);
                              session.setMode(mode);
                            },
                            child: Row(children: [
                              Expanded(child: Text(mode.label)),
                              if (session.mode.value == mode)
                                const Icon(Icons.check, size: 20),
                            ])),
                    ])),
          )),
      if (AndroidPlaybackOverlay.supported)
        Obx(() {
          final overlay = AndroidPlaybackOverlay.instance;
          return SwitchListTile(
            dense: menuStyle,
            secondary:
                menuStyle ? const Icon(Icons.layers_outlined, size: 20) : null,
              title: Text('系统悬浮播放',
                style: menuStyle ? const TextStyle(fontSize: 14) : null),
            value: overlay.enabled.value,
            onChanged: overlay.saving.value ? null : overlay.setEnabled,
          );
        }),
    ]);
  }
}
