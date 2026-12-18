import 'dart:developer' show log;

import 'package:audio_session/audio_session.dart';
import 'package:pilipala/plugin/pl_player/index.dart';

class AudioSessionHandler {
  late AudioSession session;
  bool _playInterrupted = false;

  Future<void>? _setup;
  int _focusRequest = 0;

  Future<void> setActive(bool active) async {
    final request = ++_focusRequest;
    await initSession();
    if (request != _focusRequest || _setup == null) return;
    try {
      await session.setActive(active);
    } catch (error) {
      log('Audio focus request failed: ${error.runtimeType}');
    }
  }

  Future<void> initSession() => _setup ??= _configureSession();

  Future<void> _configureSession() async {
    try {
      session = await AudioSession.instance;
      await session.configure(const AudioSessionConfiguration.music());
    } catch (error) {
      _setup = null;
      log('Audio session setup failed: ${error.runtimeType}');
      return;
    }

    session.interruptionEventStream.listen((event) {
      final player = PlPlayerController.activePlayer;
      if (player == null) return;
      if (event.begin) {
        if (!player.playerStatus.playing) return;
        switch (event.type) {
          case AudioInterruptionType.duck:
            player.setVolume(player.volume.value * 0.5);
            break;
          case AudioInterruptionType.pause:
            player.pause(isInterrupt: true);
            _playInterrupted = true;
            break;
          case AudioInterruptionType.unknown:
            player.pause(isInterrupt: true);
            _playInterrupted = true;
            break;
        }
      } else {
        switch (event.type) {
          case AudioInterruptionType.duck:
            player.setVolume(player.volume.value * 2);
            break;
          case AudioInterruptionType.pause:
            if (_playInterrupted) player.play();
            break;
          case AudioInterruptionType.unknown:
            break;
        }
        _playInterrupted = false;
      }
    });

    // 耳机拔出暂停
    session.becomingNoisyEventStream.listen((_) {
      final player = PlPlayerController.activePlayer;
      if (player != null && player.playerStatus.playing) {
        player.pause();
      }
    });
  }
}
