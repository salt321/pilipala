import 'package:flutter_test/flutter_test.dart';
import 'package:pilipala/models/live/room_info.dart';
import 'package:pilipala/pages/live_room/controller.dart';

void main() {
  test('未开播没有播放地址时可安全解析', () {
    final room = RoomInfoModel.fromJson(
        {'room_id': 1, 'live_status': 0, 'playurl_info': null});
    expect(room.liveStatus, 0);
    expect(LiveRoomController.selectPlayableCodec(room), isNull);
  });
  test('跳过空流并优先可用AVC', () {
    final hevc = CodecItem(
        codecName: 'hevc',
        baseUrl: '/hevc',
        urlInfo: [UrlInfoItem(host: 'https://example.com')]);
    final avc = CodecItem(
        codecName: 'avc',
        baseUrl: '/avc',
        urlInfo: [UrlInfoItem(host: 'https://example.com')]);
    final room = RoomInfoModel(
        playurlInfo: PlayurlInfo(
            playurl: Playurl(stream: [
      Streams(format: []),
      Streams(format: [
        FormatItem(codec: [CodecItem(), hevc, avc])
      ]),
    ])));
    expect(LiveRoomController.selectPlayableCodec(room), same(avc));
  });
  test('未知画质可展示而不抛出异常', () {
    expect(LiveRoomController.qualityDescription(123456), '清晰度 123456');
  });
}
