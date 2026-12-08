import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:pilipala/services/playback_session.dart';

/// The same persisted preference in application and player settings.
class PlaybackExitSetting extends StatelessWidget {
  const PlaybackExitSetting({super.key});

  @override
  Widget build(BuildContext context) {
    final session = PlaybackSession.instance;
    return Obx(() => ListTile(
          title: const Text('离开播放页后'),
          trailing: Text(session.mode.value.label),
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
        ));
  }
}
