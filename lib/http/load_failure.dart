import 'package:dio/dio.dart';

/// 安全文案只由已知类别生成，绝不插入服务端正文或请求地址。
class LoadFailure {
  const LoadFailure(this.kind, this.message);
  final String kind;
  final String message;

  factory LoadFailure.fromApi(dynamic code, {bool comments = false}) {
    final value = code is int ? code : int.tryParse(code?.toString() ?? '');
    switch (value) {
      case -101:
        return const LoadFailure('authentication', '登录已失效或尚未登录，请登录后重试');
      case -403:
        return const LoadFailure('permission', '访问被拒绝，请确认账号权限或稍后重试');
      case -404:
        return const LoadFailure('unavailable', '内容不存在或已不可用');
      case 12002:
        return comments
            ? const LoadFailure('comments_closed', '评论区已关闭')
            : const LoadFailure('unknown', '请求失败（接口状态码 12002），请稍后重试');
      case -352:
      case -412:
        return const LoadFailure('restricted', '请求受到访问限制，请稍后重试');
      default:
        return LoadFailure('unknown',
            value == null ? '接口响应异常，无法确认原因，请重试' : '请求失败（接口状态码 $value），请稍后重试');
    }
  }

  factory LoadFailure.fromDio(DioException error) {
    switch (error.type) {
      case DioExceptionType.connectionTimeout:
      case DioExceptionType.sendTimeout:
      case DioExceptionType.receiveTimeout:
        return const LoadFailure('timeout', '网络请求超时，请检查连接后重试');
      case DioExceptionType.connectionError:
        return const LoadFailure('network', '无法连接服务器，请检查网络后重试');
      case DioExceptionType.badCertificate:
        return const LoadFailure('certificate', '安全连接验证失败，请检查系统时间或网络');
      case DioExceptionType.cancel:
        return const LoadFailure('cancelled', '请求已取消，可重新加载');
      case DioExceptionType.badResponse:
        final status = error.response?.statusCode;
        if (status == 401) {
          return const LoadFailure('authentication', '服务器要求身份验证，请重新登录');
        }
        if (status == 403) {
          return const LoadFailure('permission', '服务器拒绝访问，请确认权限或稍后重试');
        }
        if (status == 404) {
          return const LoadFailure('http_not_found', '请求的接口地址不存在，不代表内容已删除');
        }
        if (status == 429) {
          return const LoadFailure('restricted', '请求过于频繁，请稍后重试');
        }
        return LoadFailure('server', '服务器响应异常（HTTP ${status ?? '未知'}），请稍后重试');
      case DioExceptionType.unknown:
        return const LoadFailure('unknown', '请求发生异常，暂时无法确认原因，请重试');
    }
  }
}
