import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pilipala/http/load_failure.dart';

void main() {
  test('业务错误分类，未知错误保留状态码而非猜测原因', () {
    expect(LoadFailure.fromApi(-101).kind, 'authentication');
    expect(LoadFailure.fromApi('-403').kind, 'permission');
    expect(LoadFailure.fromApi(-404).kind, 'unavailable');
    expect(LoadFailure.fromApi(12002, comments: true).kind, 'comments_closed');
    expect(LoadFailure.fromApi(12002).kind, 'unknown');
    expect(LoadFailure.fromApi(-352).kind, 'restricted');
    expect(LoadFailure.fromApi(98765).message, contains('98765'));
    expect(LoadFailure.fromApi(null).kind, 'unknown');
  });
  test('HTTP 404 不误报内容删除，HTTP 拒绝与网络故障分开', () {
    final request = RequestOptions(path: '/private?token=SECRET');
    for (final status in [401, 403, 404, 429, 500]) {
      final result = LoadFailure.fromDio(DioException(
          requestOptions: request,
          type: DioExceptionType.badResponse,
          response: Response(
              requestOptions: request, statusCode: status, data: 'SECRET'),
          message: 'SECRET'));
      expect(result.message, isNot(contains('SECRET')));
      if (status == 404) expect(result.kind, 'http_not_found');
    }
    expect(
        LoadFailure.fromDio(DioException(
                requestOptions: request,
                type: DioExceptionType.connectionError))
            .kind,
        'network');
    expect(
        LoadFailure.fromDio(DioException(
                requestOptions: request, type: DioExceptionType.receiveTimeout))
            .kind,
        'timeout');
    expect(
        LoadFailure.fromDio(DioException(
                requestOptions: request,
                type: DioExceptionType.unknown,
                message: 'SECRET'))
            .kind,
        'unknown');
  });
}
