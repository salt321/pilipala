class BlacklistFilter {
  static int? uid(Object? value) => int.tryParse(value?.toString() ?? '');

  static bool blocks(Map item, Set<int> blocked, [int depth = 0]) {
    if (depth > 32) return true;
    final owner = item['owner'];
    final upper = item['upper'];
    final args = item['args'];
    final modules = item['modules'];
    final author = modules is Map ? modules['module_author'] : null;
    final ids = [
      item['mid'],
      if (owner is Map) owner['mid'],
      if (upper is Map) upper['mid'],
      if (args is Map) args['up_mid'],
      if (args is Map) args['up_id'],
      if (author is Map) author['mid']
    ];
    if (ids.any((id) => blocked.contains(uid(id)))) return true;
    final original = item['orig'];
    return original is Map && blocks(original, blocked, depth + 1);
  }

  /// Preserve server cursors and counts, including for fully filtered pages.
  static dynamic filter(dynamic value, Set<int> blocked, [int depth = 0]) {
    if (depth > 64) return value;
    if (value is List) {
      return value
          .where((item) => item is! Map || !blocks(item, blocked))
          .map((item) => filter(item, blocked, depth + 1))
          .toList();
    }
    if (value is Map) {
      return <String, dynamic>{
        for (final key in value.keys)
          key.toString(): filter(value[key], blocked, depth + 1)
      };
    }
    return value;
  }
}
