import 'package:flutter_test/flutter_test.dart';
import 'package:pilipala/utils/load_diagnostics.dart';

void main() {
  setUp(() => LoadDiagnostics.setEnabled(false));
  tearDown(() => LoadDiagnostics.setEnabled(false));
  test('默认不记录，开启后只保留100条最新记录', () {
    LoadDiagnostics.record(
        operation: DiagnosticOperation.comments, kind: 'network');
    expect(LoadDiagnostics.entries, isEmpty);
    LoadDiagnostics.setEnabled(true);
    for (var i = 0; i < 105; i++) {
      LoadDiagnostics.record(
          operation: DiagnosticOperation.comments, kind: 'network', apiCode: i);
    }
    expect(LoadDiagnostics.entries.length, 100);
    expect(LoadDiagnostics.entries.first.apiCode, 104);
    expect(LoadDiagnostics.entries.last.apiCode, 5);
  });
  test('未知类别不泄露输入，导出安全字段，关闭即清空', () {
    LoadDiagnostics.setEnabled(true);
    LoadDiagnostics.record(
        operation: DiagnosticOperation.liveRoom,
        kind: 'Cookie=SECRET https://private/?token=SECRET',
        apiCode: -101,
        httpStatus: 401);
    final report = LoadDiagnostics.exportReport();
    expect(report, contains('unknown'));
    expect(report, contains('API=-101'));
    expect(report, isNot(contains('SECRET')));
    LoadDiagnostics.clear();
    expect(LoadDiagnostics.enabled, true);
    expect(LoadDiagnostics.entries, isEmpty);
    LoadDiagnostics.record(
        operation: DiagnosticOperation.liveRoom, kind: 'network');
    LoadDiagnostics.setEnabled(false);
    expect(LoadDiagnostics.entries, isEmpty);
  });
}
