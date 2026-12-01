import 'dart:async';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pilipala/http/video_preview.dart';
import 'package:pilipala/plugin/pl_player/widgets/progress_hover_preview.dart';

Map<String, dynamic> metadata() => {
      'img_x_len': 2,
      'img_y_len': 2,
      'img_x_size': 160,
      'img_y_size': 90,
      'image': [
        '//i0.hdslb.com/bfs/videoshot/example.jpg',
        '//i0.hdslb.com/bfs/videoshot/example-1.jpg'
      ],
      'index': [0, 0, 8, 16, 24, 32],
    };

void main() {
  test('snapshot lookup skips sentinel and crosses sheet boundaries', () {
    final data = VideoPreview.fromJson(metadata());
    expect(data.frameAt(0), 0);
    expect(data.frameAt(7), 0);
    expect(data.frameAt(8), 1);
    expect(data.frameAt(31), 3);
    expect(data.frameAt(32), 4);
    expect(data.frameAt(100), 4);
    expect(data.images.first, startsWith('https://'));
  });
  test('untrusted or inconsistent metadata is rejected', () {
    for (final patch in [
      {
        'index': [0, 5, 2]
      },
      {
        'image': ['https://example.com/image.jpg']
      },
      {'img_x_len': 0},
      {'img_x_size': 16384},
      {'index': <int>[]},
    ]) {
      expect(() => VideoPreview.fromJson({...metadata(), ...patch}),
          throwsFormatException);
    }
  });
  testWidgets(
      'hover loads once, shows target time, hides and cancels on disposal',
      (tester) async {
    final pending = Completer<VideoPreview>();
    var calls = 0;
    dynamic token;
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: Center(
      child: SizedBox(
          width: 300,
          height: 20,
          child: ProgressHoverPreview(
            bvid: 'BV1os411H7wm',
            cid: 49075258,
            duration: const Duration(seconds: 100),
            enabled: true,
            loadPreview: (_, __, value) {
              calls++;
              token = value;
              return pending.future;
            },
            child: const ColoredBox(color: Colors.blue),
          )),
    ))));
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    await mouse.moveTo(tester.getCenter(find.byType(ProgressHoverPreview)));
    await tester.pump();
    expect(calls, 1);
    expect(find.text('0:50'), findsOneWidget);
    expect(find.text('正在加载预览…'), findsOneWidget);
    await mouse.moveTo(tester.getCenter(find.byType(ProgressHoverPreview)) +
        const Offset(10, 0));
    await tester.pump();
    expect(calls, 1);
    await mouse.moveTo(Offset.zero);
    await tester.pump();
    expect(find.text('正在加载预览…'), findsNothing);
    await tester.pumpWidget(const SizedBox());
    expect(token.isCancelled, isTrue);
    pending.completeError(const FormatException('unavailable'));
    await tester.pump();
    expect(tester.takeException(), isNull);
    await mouse.removePointer();
  });
}
