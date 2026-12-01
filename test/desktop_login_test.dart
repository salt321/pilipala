import 'dart:io';
import 'package:flutter/material.dart';
import 'package:hive/hive.dart';
import 'package:pilipala/utils/storage.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pilipala/pages/login/desktop_login.dart';

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('pilipala/desktop_login');
  final calls = <String>[];
  late Directory directory;
  setUpAll(() async {
    directory = await Directory.systemTemp.createTemp('desktop-login-');
    Hive.init(directory.path);
    GStrorage.setting = await Hive.openBox('settings');
    GStrorage.localCache = await Hive.openBox('local');
  });
  tearDownAll(() async {
    await Hive.close();
    await directory.delete(recursive: true);
  });

  tearDown(() {
    binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, null);
    calls.clear();
  });

  testWidgets('cancelled native login remains retryable and disposes sheet',
      (tester) async {
    binding.defaultBinaryMessenger.setMockMethodCallHandler(channel,
        (call) async {
      calls.add(call.method);
      if (call.method == 'start') {
        expect(call.arguments['userAgent'], contains('Mobile'));
      }
      return null;
    });
    await tester.pumpWidget(const MaterialApp(home: DesktopLoginPage()));
    await tester.pumpAndSettle();
    expect(find.text('已取消登录，可以重新打开登录窗口'), findsOneWidget);
    await tester.tap(find.text('打开登录窗口'));
    await tester.pumpAndSettle();
    expect(calls.where((call) => call == 'start').length, 2);
    await tester.pumpWidget(const SizedBox());
    await tester.pumpAndSettle();
    expect(calls.last, 'cancel');
  });

  testWidgets('native errors show safe retry message', (tester) async {
    binding.defaultBinaryMessenger.setMockMethodCallHandler(channel,
        (call) async {
      if (call.method == 'start') {
        throw PlatformException(
            code: 'busy', message: 'private native details');
      }
      return null;
    });
    await tester.pumpWidget(const MaterialApp(home: DesktopLoginPage()));
    await tester.pumpAndSettle();
    expect(find.text('无法打开登录窗口，请重新启动应用后重试'), findsOneWidget);
    expect(find.textContaining('private native details'), findsNothing);
    await tester.pumpWidget(const SizedBox());
    await tester.pumpAndSettle();
  });

  testWidgets('untrusted cookies are rejected before network or storage access',
      (tester) async {
    binding.defaultBinaryMessenger.setMockMethodCallHandler(channel,
        (call) async {
      if (call.method == 'start') {
        return [
          {
            'name': 'SESSDATA',
            'value': 'test-secret',
            'domain': '.bilibili.com.attacker.invalid',
            'path': '/'
          }
        ];
      }
      return null;
    });
    await tester.pumpWidget(const MaterialApp(home: DesktopLoginPage()));
    await tester.pumpAndSettle();
    expect(find.text('登录验证或保存失败，请重新登录'), findsOneWidget);
    expect(find.textContaining('test-secret'), findsNothing);
    await tester.pumpWidget(const SizedBox());
    await tester.pumpAndSettle();
  });
}
