import 'dart:collection';
import 'package:get/get.dart';

enum DiagnosticOperation {
  comments('动态评论 / 加载评论'),
  liveList('直播 / 加载推荐'),
  liveRoom('直播间 / 加载房间与播放地址'),
  followedLive('直播 / 加载关注直播'),
  favoriteFolders('我的收藏 / 加载收藏夹'),
  favoriteVideos('收藏夹 / 加载视频');

  const DiagnosticOperation(this.label);
  final String label;
}

class DiagnosticEntry {
  const DiagnosticEntry(
      {required this.time,
      required this.operation,
      required this.kind,
      this.apiCode,
      this.httpStatus});
  final DateTime time;
  final DiagnosticOperation operation;
  final String kind;
  final int? apiCode;
  final int? httpStatus;

  String format() => '${time.toIso8601String()} | ${operation.label} | '
      '$kind | API=${apiCode ?? "未知"} | HTTP=${httpStatus ?? "未知"}';
}

/// 仅在内存中保存白名单字段，禁止接收 URL、响应正文或异常对象。
class LoadDiagnostics {
  static const capacity = 100;
  static const _allowedKinds = {
    'authentication',
    'permission',
    'unavailable',
    'comments_closed',
    'restricted',
    'unknown',
    'timeout',
    'network',
    'certificate',
    'cancelled',
    'http_not_found',
    'server',
    'invalid',
    'processing',
  };
  static final _enabled = false.obs;
  static final _revision = 0.obs;
  static final _entries = ListQueue<DiagnosticEntry>();

  static bool get enabled => _enabled.value;
  static List<DiagnosticEntry> get entries {
    _revision.value;
    return List.unmodifiable(_entries.toList().reversed);
  }

  static void setEnabled(bool value) {
    _enabled.value = value;
    if (!value) clear();
  }

  static void record(
      {required DiagnosticOperation operation,
      required String kind,
      int? apiCode,
      int? httpStatus}) {
    if (!enabled) return;
    if (_entries.length == capacity) _entries.removeFirst();
    _entries.add(DiagnosticEntry(
        time: DateTime.now().toUtc(),
        operation: operation,
        kind: _allowedKinds.contains(kind) ? kind : 'unknown',
        apiCode: apiCode,
        httpStatus: httpStatus));
    _revision.value++;
  }

  static void clear() {
    _entries.clear();
    _revision.value++;
  }

  static String exportReport() => [
        'PiliPala 本机错误诊断（时间为 UTC）',
        '仅含功能名称、错误类别和状态码；不含账号、URL、请求或响应正文。',
        ...entries.map((entry) => entry.format()),
      ].join('\n');
}
