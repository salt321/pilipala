import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pilipala/common/widgets/pilist_transfer.dart';
import 'package:pilipala/models/pilist.dart';
import 'package:pilipala/models/offline_playlist.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  Object? response;
  setUp(() {
    response = null;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(const MethodChannel('pilipala/playlist'),
            (call) async {
      expect(call.method, 'pickPilist');
      return response;
    });
  });
  tearDown(() => TestDefaultBinaryMessengerBinding
      .instance.defaultBinaryMessenger
      .setMockMethodCallHandler(
          const MethodChannel('pilipala/playlist'), null));
  Future<void> openImport(WidgetTester tester) async {
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: Builder(
      builder: (context) => TextButton(
          onPressed: () => importPilist(context), child: const Text('导入文件')),
    ))));
    await tester.tap(find.text('导入文件'));
    await tester.pumpAndSettle();
  }

  testWidgets('系统选择取消不弹错误或创建列表', (tester) async {
    await openImport(tester);
    expect(find.byType(AlertDialog), findsNothing);
    expect(find.byType(SnackBar), findsNothing);
  });
  testWidgets('无效文件明确提示，不进入确认', (tester) async {
    response = Uint8List.fromList([1, 2, 3]);
    await openImport(tester);
    expect(find.text('不是有效的 .pilist 文件'), findsOneWidget);
    expect(find.byType(AlertDialog), findsNothing);
  });
  testWidgets('导入预览显示名称数量模式，取消不保存', (tester) async {
    response = Uint8List.fromList(
        const Pilist('分享列表', OfflinePlayMode.shuffle, []).encode());
    await openImport(tester);
    expect(find.text('分享列表'), findsOneWidget);
    expect(find.textContaining('0 个视频 · 随机播放'), findsOneWidget);
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
    expect(find.text('已导入为新播放列表'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
