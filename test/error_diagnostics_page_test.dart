import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pilipala/pages/setting/pages/error_diagnostics.dart';
import 'package:pilipala/utils/load_diagnostics.dart';

void main() {
  tearDown(() => LoadDiagnostics.setEnabled(false));
  testWidgets('开启后显示记录，主动复制和清空', (tester) async {
    LoadDiagnostics.setEnabled(false);
    String? copied;
    tester.binding.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') copied = call.arguments['text'];
      if (call.method == 'Clipboard.hasStrings') return {'value': false};
      return null;
    });
    addTearDown(() => tester.binding.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, null));
    await tester.pumpWidget(const MaterialApp(home: ErrorDiagnosticsPage()));
    expect(find.text('暂无错误记录'), findsOneWidget);
    expect(
        tester
            .widget<IconButton>(
                find.widgetWithIcon(IconButton, Icons.copy_outlined))
            .onPressed,
        isNull);
    await tester.tap(find.byType(Switch));
    await tester.pumpAndSettle();
    LoadDiagnostics.record(
        operation: DiagnosticOperation.comments,
        kind: 'network',
        apiCode: -101);
    await tester.pumpAndSettle();
    expect(find.text('动态评论 / 加载评论'), findsOneWidget);
    await tester.tap(find.byTooltip('复制报告'));
    await tester.pumpAndSettle();
    expect(copied, contains('API=-101'));
    await tester.tap(find.byTooltip('清空记录'));
    await tester.pumpAndSettle();
    expect(find.text('暂无错误记录'), findsOneWidget);
    expect(LoadDiagnostics.enabled, true);
  });
  testWidgets('剪贴板异常有提示', (tester) async {
    LoadDiagnostics.setEnabled(true);
    LoadDiagnostics.record(
        operation: DiagnosticOperation.liveList, kind: 'network');
    tester.binding.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') {
        throw PlatformException(code: 'unavailable');
      }
      if (call.method == 'Clipboard.hasStrings') return {'value': false};
      return null;
    });
    addTearDown(() => tester.binding.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, null));
    await tester.pumpWidget(const MaterialApp(home: ErrorDiagnosticsPage()));
    await tester.tap(find.byTooltip('复制报告'));
    await tester.pumpAndSettle();
    expect(find.text('复制失败，请重试'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
