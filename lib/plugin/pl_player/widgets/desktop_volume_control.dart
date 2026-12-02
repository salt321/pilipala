import 'dart:async';
import 'package:flutter/material.dart';

/// Player-local volume in media_kit's 0–100 range; never system volume.
class DesktopVolumeControl extends StatefulWidget {
  const DesktopVolumeControl(
      {super.key,
      required this.initialVolume,
      required this.volumeChanges,
      required this.setVolume});
  final double initialVolume;
  final Stream<double> volumeChanges;
  final Future<void> Function(double) setVolume;
  @override
  State<DesktopVolumeControl> createState() => _DesktopVolumeControlState();
}

class _DesktopVolumeControlState extends State<DesktopVolumeControl> {
  late double _volume;
  late double _confirmed;
  double _restore = 100;
  double? _pending;
  bool _writing = false;
  String? _error;
  late final StreamSubscription<double> _subscription;

  @override
  void initState() {
    super.initState();
    _volume = widget.initialVolume.isFinite
        ? widget.initialVolume.clamp(0, 100).toDouble()
        : 100;
    _confirmed = _volume;
    if (_volume > 0) _restore = _volume;
    _subscription = widget.volumeChanges.listen((value) {
      if (!mounted || !value.isFinite) return;
      _confirmed = value.clamp(0, 100).toDouble();
      if (_writing) return;
      setState(() {
        _volume = value.clamp(0, 100).toDouble();
        if (_volume > 0) _restore = _volume;
      });
    }, onError: (Object _) {
      if (mounted) setState(() => _error = '无法读取播放器音量，请重新打开面板');
    });
  }

  /// Keep only the latest queued slider value; native writes never overlap.
  Future<void> _changeVolume(double value) async {
    if (!value.isFinite) return;
    setState(() {
      _volume = value.clamp(0, 100).toDouble();
      if (_volume > 0) _restore = _volume;
      _pending = _volume;
      _error = null;
    });
    if (_writing) return;
    _writing = true;
    try {
      while (mounted && _pending != null) {
        final next = _pending!;
        _pending = null;
        await widget.setVolume(next);
        _confirmed = next;
      }
    } catch (_) {
      _pending = null;
      if (mounted) {
        setState(() {
          _volume = _confirmed;
          _error = '音量调整失败，请重试';
        });
      }
    } finally {
      _writing = false;
    }
  }

  @override
  void dispose() {
    _pending = null;
    _subscription.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: const Text('音量'),
        content: SizedBox(
            width: 280,
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Row(children: [
                IconButton(
                    tooltip: _volume == 0 ? '恢复音量' : '静音',
                    onPressed: () => _changeVolume(_volume == 0 ? _restore : 0),
                    icon: Icon(
                        _volume == 0 ? Icons.volume_off : Icons.volume_up)),
                Expanded(
                    child: Slider(
                        value: _volume,
                        max: 100,
                        label: '${_volume.round()}%',
                        onChanged: _changeVolume)),
                SizedBox(width: 44, child: Text('${_volume.round()}%')),
              ]),
              if (_error != null)
                Text(_error!,
                    style:
                        TextStyle(color: Theme.of(context).colorScheme.error)),
            ])),
        actions: [
          TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('完成'))
        ],
      );
}
