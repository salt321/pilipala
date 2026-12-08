import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pilipala/common/widgets/playback_bar.dart';
import 'package:pilipala/common/widgets/system_playback_view.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('pilipala/system_playback_view');
  final calls = <MethodCall>[];
  var collapsed = false;
  final theme = ThemeData(
      colorScheme: ColorScheme.fromSeed(
          seedColor: Colors.purple, brightness: Brightness.dark));
  setUp(() {
    calls.clear();
    collapsed = false;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      if (call.method == 'ready') {
        return {
          'id': 'session-1',
          'collapsed': collapsed,
          'title': '测试视频',
          'playing': true,
          'previous': false,
          'next': true,
          'duration': 120,
          'position': 30,
          'appearance': playbackBarAppearance(theme, const MediaQueryData()),
        };
      }
      return null;
    });
  });
  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  testWidgets(
      'system surface renders the shared bar and routes session-scoped actions',
      (tester) async {
    await tester.pumpWidget(const SystemPlaybackView());
    await tester.pumpAndSettle();
    expect(find.byType(PlaybackBar), findsOneWidget);
    final context = tester.element(find.byType(PlaybackBar));
    expect(Theme.of(context).colorScheme.surface, theme.colorScheme.surface);
    expect(Theme.of(context).colorScheme.primary, theme.colorScheme.primary);
    expect(tester.widget<Slider>(find.byType(Slider)).value, 30);
    await tester.tap(find.byIcon(Icons.pause));
    await tester.pump();
    expect(calls.last.method, 'toggle');
    expect(calls.last.arguments, {'id': 'session-1'});
    await tester.tap(find.byIcon(Icons.more_vert));
    await tester.pump();
    expect(calls.last.method, 'settings');
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('collapsed surface expands without restoring the video page',
      (tester) async {
    collapsed = true;
    await tester.pumpWidget(const SystemPlaybackView());
    await tester.pumpAndSettle();
    expect(find.byType(PlaybackBar), findsNothing);
    final bubble = find.byKey(const ValueKey('expand-playback-bar'));
    expect(tester.getSize(bubble), const Size(48, 48));
    await tester.tap(bubble);
    await tester.pump();
    expect(calls.last.method, 'expand');
    expect(calls.last.arguments, {'id': 'session-1'});
    expect(calls.where((call) => call.method == 'restore'), isEmpty);
    await tester.pumpWidget(const SizedBox());
  });

  test('appearance round trip preserves shared bar colors and font scale', () {
    final appearance = playbackBarAppearance(
        theme,
        const MediaQueryData(
            textScaler: TextScaler.linear(1.2), disableAnimations: true));
    final restored = playbackBarTheme(appearance);
    expect(
        restored.colorScheme.outlineVariant, theme.colorScheme.outlineVariant);
    expect(restored.textTheme.bodyMedium?.fontSize,
        theme.textTheme.bodyMedium?.fontSize);
    expect(appearance['textScale'], closeTo(1.2, .001));
    expect(appearance['reduceMotion'], true);
  });
}
