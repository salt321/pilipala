import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'playback_bar.dart';

/// Only serializable appearance data crosses engines, never a player or store.
Map<String, Object?> playbackBarAppearance(
    ThemeData theme, MediaQueryData media) {
  int? argb(Color? color) {
    if (color == null) return null;
    int byte(double value) => (value * 255).round().clamp(0, 255);
    return (byte(color.a) << 24) |
        (byte(color.r) << 16) |
        (byte(color.g) << 8) |
        byte(color.b);
  }

  final c = theme.colorScheme;
  final text = theme.textTheme.bodyMedium;
  return {
    'dark': c.brightness == Brightness.dark,
    'material3': theme.useMaterial3,
    'primary': argb(c.primary),
    'onPrimary': argb(c.onPrimary),
    'surface': argb(c.surface),
    'onSurface': argb(c.onSurface),
    'onSurfaceVariant': argb(c.onSurfaceVariant),
    'outline': argb(c.outline),
    'outlineVariant': argb(c.outlineVariant),
    'secondaryContainer': argb(c.secondaryContainer),
    'onSecondaryContainer': argb(c.onSecondaryContainer),
    'shadow': argb(c.shadow),
    'disabled': argb(theme.disabledColor),
    'fontSize': text?.fontSize,
    'fontFamily': text?.fontFamily,
    'fontWeight': text?.fontWeight?.index,
    'letterSpacing': text?.letterSpacing,
    'textHeight': text?.height,
    'textColor': argb(text?.color),
    'iconColor': argb(theme.iconTheme.color),
    'textScale': media.textScaler.scale(14) / 14,
    'reduceMotion': media.disableAnimations,
  };
}

ThemeData playbackBarTheme(Map<Object?, Object?> data) {
  Color color(String key, Color fallback) =>
      data[key] is int ? Color(data[key] as int) : fallback;
  final base = ColorScheme.fromSeed(
      seedColor: color('primary', Colors.teal),
      brightness: data['dark'] == true ? Brightness.dark : Brightness.light);
  final scheme = base.copyWith(
    primary: color('primary', base.primary),
    onPrimary: color('onPrimary', base.onPrimary),
    surface: color('surface', base.surface),
    onSurface: color('onSurface', base.onSurface),
    onSurfaceVariant: color('onSurfaceVariant', base.onSurfaceVariant),
    outline: color('outline', base.outline),
    outlineVariant: color('outlineVariant', base.outlineVariant),
    secondaryContainer: color('secondaryContainer', base.secondaryContainer),
    onSecondaryContainer:
        color('onSecondaryContainer', base.onSecondaryContainer),
    shadow: color('shadow', base.shadow),
  );
  final theme =
      ThemeData(colorScheme: scheme, useMaterial3: data['material3'] != false);
  double? number(String key) => (data[key] as num?)?.toDouble();
  final weight = data['fontWeight'];
  return theme.copyWith(
    disabledColor: color('disabled', theme.disabledColor),
    iconTheme:
        theme.iconTheme.copyWith(color: color('iconColor', scheme.onSurface)),
    textTheme: theme.textTheme.copyWith(
        bodyMedium: theme.textTheme.bodyMedium?.copyWith(
      fontSize: number('fontSize'),
      fontFamily: data['fontFamily'] as String?,
      fontWeight:
          weight is int && weight >= 0 && weight < FontWeight.values.length
              ? FontWeight.values[weight]
              : null,
      letterSpacing: number('letterSpacing'),
      height: number('textHeight'),
      color: color('textColor', scheme.onSurface),
    )),
  );
}

/// Called by the secondary engine, without initializing application services.
void runSystemPlaybackView() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const SystemPlaybackView());
}

class SystemPlaybackView extends StatefulWidget {
  const SystemPlaybackView({super.key});
  @override
  State<SystemPlaybackView> createState() => _SystemPlaybackViewState();
}

class _SystemPlaybackViewState extends State<SystemPlaybackView> {
  static const _channel = MethodChannel('pilipala/system_playback_view');
  Map<Object?, Object?> _state = {};
  String? _error;

  @override
  void initState() {
    super.initState();
    _channel.setMethodCallHandler((call) async {
      if (call.method != 'state') throw MissingPluginException();
      _receive(call.arguments);
    });
    _load();
  }

  Future<void> _load() async {
    try {
      _receive(await _channel.invokeMethod<Object?>('ready'));
    } catch (_) {
      if (mounted) setState(() => _error = '播放状态加载失败，请返回应用');
    }
  }

  void _receive(Object? value) {
    if (!mounted) return;
    if (value is! Map || value['id'] is! String) {
      setState(() => _error = '播放状态不可用，请返回应用');
      return;
    }
    setState(() {
      _state = Map<Object?, Object?>.from(value);
      _error = null;
    });
  }

  Future<void> _send(String action, [double? value]) async {
    try {
      await _channel.invokeMethod<void>(
          action, {'id': _state['id'], if (value != null) 'value': value});
    } catch (_) {
      if (mounted) setState(() => _error = '操作失败，请返回应用重试');
    }
  }

  @override
  void dispose() {
    _channel.setMethodCallHandler(null);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final appearance = _state['appearance'] is Map
        ? _state['appearance'] as Map
        : <Object?, Object?>{};
    final theme = playbackBarTheme(appearance);
    int seconds(String key) => (_state[key] as num?)?.toInt() ?? 0;
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: theme,
      home: Builder(
          builder: (context) => MediaQuery(
                data: MediaQuery.of(context).copyWith(
                  padding: EdgeInsets.zero,
                  textScaler: TextScaler.linear(
                      (appearance['textScale'] as num?)?.toDouble() ?? 1),
                  disableAnimations: appearance['reduceMotion'] == true,
                ),
                child: Align(
                    alignment: Alignment.topCenter,
                    child: Padding(
                      padding: const EdgeInsets.all(4),
                      child: _state.isEmpty
                          ? Material(
                              child: SizedBox(
                                  height: 48,
                                  child:
                                      Center(child: Text(_error ?? '正在连接播放…'))))
                          : _state['collapsed'] == true
                              ? Material(
                                  color: theme.colorScheme.surface,
                                  elevation: 3,
                                  shape: CircleBorder(
                                    side: BorderSide(
                                      color: theme.colorScheme.outlineVariant,
                                    ),
                                  ),
                                  clipBehavior: Clip.antiAlias,
                                  child: IconButton(
                                    key: const ValueKey('expand-playback-bar'),
                                    tooltip: _error ?? '展开播放条',
                                    constraints: const BoxConstraints.tightFor(
                                        width: 48, height: 48),
                                    onPressed: () => _send('expand'),
                                    icon: Icon(
                                      _error != null
                                          ? Icons.error_outline
                                          : Icons.headphones_rounded,
                                      color: theme.colorScheme.primary,
                                    ),
                                  ),
                                )
                              : PlaybackBar(
                                  title: _error ??
                                      (_state['title'] as String? ?? ''),
                                  playing: _state['playing'] == true,
                                  isLive: _state['live'] == true,
                                  position: seconds('position'),
                                  duration: seconds('duration'),
                                  onToggle: () => _send('toggle'),
                                  onOpen: () => _send('restore'),
                                  onClose: () => _send('close'),
                                  onSettings: () => _send('settings'),
                                  onPrevious: _state['previous'] == true
                                      ? () => _send('previous')
                                      : null,
                                  onNext: _state['next'] == true
                                      ? () => _send('next')
                                      : null,
                                  onSeek: (value) => _send('seek', value),
                                ),
                    )),
              )),
    );
  }
}
