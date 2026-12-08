import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:pilipala/services/video_nicknames.dart';
import 'package:pilipala/common/widgets/video_nickname.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory directory;
  setUpAll(() async {
    directory = await Directory.systemTemp.createTemp('video-nickname-');
    Hive.init(directory.path);
    await Hive.openBox<dynamic>('localCache');
  });
  tearDownAll(() async {
    await Hive.close();
    await directory.delete(recursive: true);
  });
  test('nicknames persist per part and clearing restores original metadata',
      () async {
    await VideoNicknames.save('BV123', 1, ' 自定义名称 ');
    expect(VideoNicknames.read('BV123', 1), '自定义名称');
    expect(VideoNicknames.read('BV123', 2), isNull);
    await Hive.box('localCache').close();
    await Hive.openBox<dynamic>('localCache');
    expect(VideoNicknames.read('BV123', 1), '自定义名称');
    await VideoNicknames.save('BV123', 1, '');
    expect(VideoNicknames.read('BV123', 1), isNull);
  });
  test('invalid inputs do not get persisted', () async {
    await expectLater(
        VideoNicknames.save('', 1, 'name'), throwsFormatException);
    await expectLater(
        VideoNicknames.save('BV123', 0, 'name'), throwsFormatException);
    await expectLater(
        VideoNicknames.save('BV123', 1, 'x' * 101), throwsFormatException);
    await expectLater(
        VideoNicknames.save('BV123', 1, 'a\nb'), throwsFormatException);
  });
  testWidgets(
      'nickname title reacts and keeps original title visible; cancel keeps alias',
      (tester) async {
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: Builder(
                builder: (context) => Column(children: [
                      const VideoNicknameTitle(
                          bvid: 'BV456', cid: 3, originalTitle: '原始标题'),
                      TextButton(
                          onPressed: () => editVideoNickname(context,
                              bvid: 'BV456', cid: 3, originalTitle: '原始标题'),
                          child: const Text('编辑')),
                    ])))));
    await tester.runAsync(() => VideoNicknames.save('BV456', 3, '我的昵称'));
    await tester.pump();
    expect(find.text('我的昵称'), findsOneWidget);
    expect(find.text('昵称 · 原标题：原始标题'), findsOneWidget);
    await tester.tap(find.text('编辑'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '不保存');
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
    expect(VideoNicknames.read('BV456', 3), '我的昵称');
    await tester.runAsync(() => VideoNicknames.save('BV456', 3, ''));
    await tester.pump();
    expect(find.text('原始标题'), findsOneWidget);
    expect(find.textContaining('昵称 ·'), findsNothing);
    await tester.pumpWidget(const SizedBox());
    expect(tester.takeException(), isNull);
  });
}
