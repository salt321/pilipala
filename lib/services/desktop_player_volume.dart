/// Device-local player volume; callbacks keep storage and native ownership
/// with the existing controller. All changes share one serial queue.
class DesktopPlayerVolume {
  DesktopPlayerVolume({required this.read, required this.save});
  static const storageKey = 'desktopPlayerVolumeV1';
  final Object? Function() read;
  final Future<void> Function(Map<String, double>) save;
  double volume = 100;
  double audible = 100;
  Future<void> _tail = Future<void>.value();

  void load() {
    final data = read();
    if (data == null) return;
    if (data is! Map ||
        !_valid(data['volume']) ||
        !_valid(data['audible']) ||
        (data['audible'] as num) <= 0) {
      throw const FormatException('Invalid saved player volume');
    }
    volume = (data['volume'] as num).toDouble();
    audible = (data['audible'] as num).toDouble();
  }

  static bool _valid(Object? value) =>
      value is num && value.isFinite && value >= 0 && value <= 100;

  Future<void> change(Future<void> Function(double) apply,
      {double? value, double? delta, bool toggle = false}) {
    if ((value != null && !value.isFinite) || (delta != null && !delta.isFinite)) {
      return Future.error(ArgumentError('Volume must be finite'));
    }
    final operation = _tail.then((_) async {
      final next = toggle
          ? (volume == 0 ? audible : 0.0)
          : (value ?? volume + (delta ?? 0)).clamp(0, 100).toDouble();
      if (!next.isFinite) throw ArgumentError('Volume must be finite');
      await apply(next);
      volume = next;
      if (next > 0) audible = next;
      await save({'volume': volume, 'audible': audible});
    });
    // The caller receives the failure; recover only the queue so retry works.
    _tail = operation.then<void>((_) {}, onError: (Object _, StackTrace __) {});
    return operation;
  }
}
