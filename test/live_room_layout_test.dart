import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:pilipala/models/live/message.dart';
import 'package:pilipala/pages/live_room/controller.dart';
import 'package:pilipala/pages/live_room/view.dart';

// 仅提供布局读取的状态，不创建真实播放器、弹幕连接或账号请求。
class MessageLayoutController extends Fake implements LiveRoomController {
  @override
  final messageList = <LiveMessageModel>[].obs;
  @override
  final isPortrait = false.obs;
}

void main() {
  testWidgets('直播弹幕列表可以直接放在Stack的Positioned中', (tester) async {
    final controller = MessageLayoutController();
    final scroll = ScrollController();
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: Builder(
      builder: (context) => Stack(children: [
        const Positioned.fill(child: ColoredBox(color: Colors.black)),
        Positioned(
            top: 200,
            bottom: 90,
            left: 0,
            right: 0,
            child: buildMessageListUI(context, controller, scroll)),
      ]),
    ))));
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(find.byType(ListView), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    scroll.dispose();
  });
}
