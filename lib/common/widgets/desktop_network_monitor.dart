import 'dart:async';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/material.dart';

/// Observes interface connectivity, not internet reachability or API success.
class DesktopNetworkMonitor extends StatefulWidget {
  const DesktopNetworkMonitor(
      {super.key, required this.builder, this.read, this.changes});
  final Widget Function(BuildContext, bool) builder;
  final Future<List<ConnectivityResult>> Function()? read;
  final Stream<List<ConnectivityResult>>? changes;
  @override
  State<DesktopNetworkMonitor> createState() => _DesktopNetworkMonitorState();
}

class _DesktopNetworkMonitorState extends State<DesktopNetworkMonitor>
    with WidgetsBindingObserver {
  StreamSubscription<List<ConnectivityResult>>? _subscription;
  bool _disconnected = false;
  bool _failed = false;
  int _revision = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _subscription = (widget.changes ?? Connectivity().onConnectivityChanged)
        .listen((results) {
      _revision++;
      _apply(results);
    }, onError: (Object _, StackTrace __) {
      _revision++;
      _reportFailure();
    });
    _refresh();
  }

  void _apply(List<ConnectivityResult> results) {
    if (!mounted) return;
    setState(() {
      // Empty/unknown reports are not proof of disconnection.
      _disconnected = results.isNotEmpty &&
          results.every((result) => result == ConnectivityResult.none);
      _failed = false;
    });
  }

  void _reportFailure() {
    if (!mounted) return;
    debugPrint('网络连接状态暂不可用；不显示断网标记。');
    setState(() {
      _failed = true;
      _disconnected = false;
    });
  }

  Future<void> _refresh() async {
    final revision = ++_revision;
    try {
      final results = await (widget.read ?? Connectivity().checkConnectivity)();
      if (mounted && revision == _revision) _apply(results);
    } catch (_) {
      if (mounted && revision == _revision) _reportFailure();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _refresh();
  }

  @override
  void dispose() {
    _revision++;
    WidgetsBinding.instance.removeObserver(this);
    _subscription?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Semantics(
      label: _failed ? '网络状态暂不可用' : null,
      child: widget.builder(context, _disconnected));
}
