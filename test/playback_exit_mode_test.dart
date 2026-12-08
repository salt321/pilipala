import 'package:flutter_test/flutter_test.dart';
import 'package:pilipala/services/playback_session.dart';

void main() {
  test('missing or unknown preference preserves stop-on-exit behavior', () {
    expect(PlaybackExitMode.parse(null), PlaybackExitMode.stop);
    expect(PlaybackExitMode.parse('unknown'), PlaybackExitMode.stop);
    expect(PlaybackExitMode.parse(2), PlaybackExitMode.stop);
  });
  test('all modes round trip using stable names', () {
    for (final mode in PlaybackExitMode.values) {
      expect(PlaybackExitMode.parse(mode.name), mode);
    }
  });
}
