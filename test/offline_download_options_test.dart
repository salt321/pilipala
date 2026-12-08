import 'package:flutter_test/flutter_test.dart';
import 'package:pilipala/common/widgets/offline_download_options.dart';
import 'package:pilipala/models/video/play/url.dart';

void main() {
  test('仅列实际返回画质，同画质优先AVC，音轨单独可选', () {
    final data = PlayUrlModel(
        dash: Dash(video: [
      VideoItem(
          id: 80,
          height: 1080,
          codecs: 'hev1',
          baseUrl: 'https://cdn.test/hevc'),
      VideoItem(
          id: 64, height: 720, codecs: 'avc1', baseUrl: 'https://cdn.test/720'),
      VideoItem(
          id: 80,
          height: 1080,
          codecs: 'avc1',
          baseUrl: 'https://cdn.test/avc'),
    ], audio: [
      AudioItem(baseUrl: 'https://cdn.test/audio')
    ]));
    final options = offlineDownloadOptions(data);
    expect(options.map((e) => e.quality), [80, 64, null]);
    expect(options.first.video, 'https://cdn.test/avc');
    expect(options.last.audioOnly, true);
    expect(options.last.video, isEmpty);
    expect(options.last.audio, 'https://cdn.test/audio');
  });
  test('没有独立音轨不提供仅音频，拒绝非法协议和试看', () {
    final data = PlayUrlModel(
        dash: Dash(video: [
      VideoItem(id: 80, height: 1080, baseUrl: 'https://cdn.test/video'),
      VideoItem(id: 120, baseUrl: 'file:///secret'),
    ]));
    expect(offlineDownloadOptions(data).length, 1);
    data.acceptDesc = ['试看'];
    expect(() => offlineDownloadOptions(data), throwsStateError);
    expect(() => offlineDownloadOptions(PlayUrlModel()), throwsStateError);
  });
}
