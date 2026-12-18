import 'dart:developer' show log;

import 'audio_handler.dart';
import 'audio_session.dart';

// Dart initializes these on first use. Metadata may arrive before the native
// service finishes connecting, so register the same handler with AudioService.
final videoPlayerServiceHandler = VideoPlayerServiceHandler();
final audioSessionHandler = AudioSessionHandler();
Future<void>? _serviceSetup;

Future<void> setupServiceLocator() {
  // AudioService.init is process-wide and cannot safely be repeated.
  return _serviceSetup ??= _connectAudioService();
}

Future<void> _connectAudioService() async {
  try {
    await initAudioService(handler: videoPlayerServiceHandler);
  } catch (error) {
    // Notification failure must not block local playback or audio focus.
    log('Media notification setup failed: ${error.runtimeType}');
  }
  await audioSessionHandler.initSession();
}
