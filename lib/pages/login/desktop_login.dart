import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:pilipala/http/index.dart';
import 'package:pilipala/http/user.dart';
import 'package:pilipala/utils/login.dart';
import 'package:pilipala/utils/storage.dart';

/// Desktop login uses the existing web QR API without a mobile WebView plugin.
class DesktopLoginPage extends StatefulWidget {
  const DesktopLoginPage({super.key});

  @override
  State<DesktopLoginPage> createState() => _DesktopLoginPageState();
}

class _DesktopLoginPageState extends State<DesktopLoginPage> {
  Timer? _timer;
  CancelToken _cancel = CancelToken();
  int _generation = 0;
  String? _url;
  String _message = '正在获取二维码…';
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _generateCode();
  }

  Future<void> _generateCode() async {
    final generation = ++_generation;
    _timer?.cancel();
    _cancel.cancel();
    _cancel = CancelToken();
    setState(() {
      _url = null;
      _loading = true;
      _message = '正在获取二维码…';
    });
    try {
      final response = await Request().get(Api.qrCodeApi, cancelToken: _cancel);
      if (!mounted || generation != _generation) return;
      final data = response.data['data'];
      if (response.data['code'] != 0 || data is! Map) {
        throw StateError('QR generation failed');
      }
      final url = Uri.tryParse(data['url']?.toString() ?? '');
      final key = data['qrcode_key']?.toString() ?? '';
      if (url == null ||
          url.scheme != 'https' ||
          !(url.host == 'bilibili.com' || url.host.endsWith('.bilibili.com')) ||
          key.isEmpty) {
        throw StateError('Invalid QR response');
      }
      setState(() {
        _url = url.toString();
        _loading = false;
        _message = '请使用哔哩哔哩手机客户端扫码并确认登录';
      });
      _poll(key, generation, DateTime.now().add(const Duration(minutes: 3)));
    } catch (_) {
      if (!mounted || generation != _generation) return;
      setState(() {
        _loading = false;
        _message = '二维码获取失败，请检查网络后重试';
      });
    }
  }

  Future<void> _poll(String key, int generation, DateTime expires) async {
    try {
      final response = await Request().get(Api.loginInByQrcode,
          data: {'qrcode_key': key}, cancelToken: _cancel);
      if (!mounted || generation != _generation) return;
      if (response.data['code'] != 0 || response.data['data'] is! Map) {
        throw StateError('QR polling failed');
      }
      final code = response.data['data']['code'];
      if (code == 0) {
        // Dio's existing CookieManager persists the response cookies. Do not
        // read mobile WebView cookies or expose the authentication URL.
        final cookies = await Request.cookieManager.cookieJar
            .loadForRequest(Uri.parse('https://api.bilibili.com'));
        if (!mounted || generation != _generation) return;
        Request.dio.options.headers['cookie'] = cookies
            .map((cookie) => '${cookie.name}=${cookie.value}')
            .join('; ');
        final result = await UserHttp.userInfo();
        if (!mounted || generation != _generation) return;
        if (result['status'] != true || result['data'].isLogin != true) {
          throw StateError('Account verification failed');
        }
        await GStrorage.userInfo.put('userInfoCache', result['data']);
        await LoginUtils.refreshLoginStatus(true);
        if (mounted && generation == _generation) Get.back();
        return;
      }
      if (code == 86038 || DateTime.now().isAfter(expires)) {
        setState(() {
          _url = null;
          _message = '二维码已过期，请刷新后重新扫码';
        });
        return;
      }
      if (code != 86090 && code != 86101) {
        throw StateError('Unexpected QR status');
      }
      setState(() =>
          _message = code == 86090 ? '扫码成功，请在手机上确认登录' : '请使用哔哩哔哩手机客户端扫码并确认登录');
      // Schedule only after completion: slow requests cannot overlap.
      _timer = Timer(
          const Duration(seconds: 2), () => _poll(key, generation, expires));
    } catch (_) {
      if (!mounted || generation != _generation) return;
      setState(() {
        _url = null;
        _message = '登录检查失败，请检查网络并刷新二维码重试';
      });
    }
  }

  @override
  void dispose() {
    _generation++;
    _timer?.cancel();
    _cancel.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('扫码登录')),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            if (_loading)
              const CircularProgressIndicator()
            else if (_url != null)
              QrImageView(
                  data: _url!, size: 240, backgroundColor: Colors.white),
            const SizedBox(height: 24),
            Text(_message, textAlign: TextAlign.center),
            const SizedBox(height: 16),
            OutlinedButton.icon(
              onPressed: _loading ? null : _generateCode,
              icon: const Icon(Icons.refresh),
              label: const Text('刷新二维码'),
            ),
          ]),
        ),
      ),
    );
  }
}
