import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pilipala/common/widgets/desktop_refresh_button.dart';

void main() {
  testWidgets(
      'refresh remains busy until completion and prevents duplicate clicks',
      (tester) async {
    final pending = Completer<void>();
    var calls = 0;
    await tester
        .pumpWidget(MaterialApp(home: Scaffold(body: DesktopRefreshButton(
      onRefresh: () {
        calls++;
        return pending.future;
      },
    ))));
    await tester.tap(find.byType(IconButton));
    await tester.pump();
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    await tester.tap(find.byType(IconButton));
    expect(calls, 1);
    pending.complete();
    await tester.pumpAndSettle();
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(tester.widget<IconButton>(find.byType(IconButton)).onPressed,
        isNotNull);
  });
  testWidgets('completion after route disposal does not update disposed state',
      (tester) async {
    final pending = Completer<void>();
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: DesktopRefreshButton(onRefresh: () => pending.future))));
    await tester.tap(find.byType(IconButton));
    await tester.pumpWidget(const SizedBox());
    pending.complete();
    await tester.pump();
    expect(tester.takeException(), isNull);
  });
}
