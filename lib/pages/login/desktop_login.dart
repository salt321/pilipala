import 'dart:async';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:pilipala/http/index.dart';
import 'package:pilipala/models/user/info.dart';
import 'package:pilipala/utils/login.dart';
import 'package:pilipala/utils/storage.dart';

/// macOS hosts the same login URL as Android in a native WKWebView sheet.
class DesktopLoginPage extends StatefulWidget {
  const DesktopLoginPage({super.key});

  @override
  State<DesktopLoginPage> createState() => _DesktopLoginPageState();
}

class _DesktopLoginPageState extends State<DesktopLoginPage> {
  static const _channel = MethodChannel('pilipala/desktop_login');
  final _cancel = CancelToken();
  // No shared interceptors: verify without logging credentials or changing
  // the active account's cookies before the server accepts them.
  final _client = Dio(BaseOptions(
    connectTimeout: const Duration(seconds: 15),
    receiveTimeout: const Duration(seconds: 15),
    followRedirects: false,
  ));
  bool _busy = false;
  String _message = '使用与 Android 相同的哔哩哔哩网页登录';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _openLogin();
    });
  }

  Future<void> _openLogin() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _message = '请在网页登录，成功后会自动同步；未自动返回可点击“完成登录”';
    });
    try {
      final raw = await _channel.invokeListMethod<dynamic>('start', {
        // Keep the H5 login flow identical to Android's WebviewController.
        'userAgent': Request().headerUa(),
      });
      if (!mounted) return;
      if (raw == null) {
        setState(() => _message = '已取消登录，可以重新打开登录窗口');
        return;
      }
      setState(() => _message = '正在验证并同步此 Mac 的登录状态…');
      await _verifyAndSave(raw);
      if (mounted) Get.back();
    } on PlatformException catch (_) {
      if (mounted) setState(() => _message = '无法打开登录窗口，请重新启动应用后重试');
    } on DioException catch (_) {
      if (mounted) setState(() => _message = '登录验证请求失败，请检查网络后重试');
    } catch (_) {
      if (mounted) setState(() => _message = '登录验证或保存失败，请重新登录');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _verifyAndSave(List<dynamic> raw) async {
    final cookies = <Cookie>[];
    for (final item in raw) {
      if (item is! Map ||
          (item['domain'] != '.bilibili.com' &&
              item['domain'] != 'bilibili.com') ||
          item['path'] != '/' ||
          item['name'] is! String ||
          item['value'] is! String) {
        throw const FormatException('Invalid authentication cookie');
      }
      final cookie = Cookie(item['name'], item['value'])
        ..domain = item['domain']
        ..path = '/'
        ..secure = item['secure'] == true
        ..httpOnly = item['httpOnly'] == true;
      if (item['expires'] is int) {
        cookie.expires =
            DateTime.fromMillisecondsSinceEpoch(item['expires'], isUtc: true);
      }
      cookies.add(cookie);
    }
    if (!cookies.any(
        (cookie) => cookie.name == 'SESSDATA' && cookie.value.isNotEmpty)) {
      throw const FormatException('Missing authentication cookie');
    }
    final header =
        cookies.map((cookie) => '${cookie.name}=${cookie.value}').join('; ');
    final response =
        await _client.get('https://api.bilibili.com${Api.userInfo}',
            options: Options(headers: {
              'cookie': header,
              'user-agent': Request().headerUa(),
              'referer': 'https://www.bilibili.com/'
            }),
            cancelToken: _cancel);
    if (!mounted) return;
    if (response.data is! Map ||
        response.data['code'] != 0 ||
        response.data['data'] is! Map ||
        response.data['data']['isLogin'] != true) {
      throw StateError('Account verification rejected');
    }
    final account = UserInfoData.fromJson(response.data['data']);
    // Once verified, finish committing the session even if the route closes.
    await Request.cookieManager.cookieJar
        .saveFromResponse(Uri.parse('https://www.bilibili.com/'), cookies);
    Request.dio.options.headers['cookie'] = header;
    await GStrorage.userInfo.put('userInfoCache', account);
    await LoginUtils.refreshLoginStatus(true);
  }

  @override
  void dispose() {
    _cancel.cancel();
    _client.close(force: true);
    unawaited(_channel.invokeMethod<void>('cancel').catchError((Object _) {
      debugPrint('Desktop login window cancellation failed');
    }));
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('登录哔哩哔哩')),
        body: Center(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
          if (_busy) const CircularProgressIndicator(),
          const SizedBox(height: 24),
          Text(_message, textAlign: TextAlign.center),
          const SizedBox(height: 16),
          OutlinedButton.icon(
              onPressed: _busy ? null : _openLogin,
              icon: const Icon(Icons.login),
              label: const Text('打开登录窗口')),
        ])),
      );
}
