import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';
import 'package:hive/hive.dart';
import 'package:pilipala/http/user.dart';
import 'package:pilipala/http/black.dart';
import 'package:pilipala/models/common/theme_type.dart';
import 'package:pilipala/models/user/info.dart';
import 'package:pilipala/models/user/stat.dart';
import 'package:pilipala/utils/route_push.dart';
import 'package:pilipala/utils/storage.dart';

class MineController extends GetxController {
  MineController(
      {Future<dynamic> Function()? infoLoader,
      Future<dynamic> Function()? statLoader})
      : _infoLoader = infoLoader ?? UserHttp.userInfo,
        _statLoader = statLoader ?? UserHttp.userStatOwner;
  final Future<dynamic> Function() _infoLoader;
  final Future<dynamic> Function() _statLoader;
  final sessionRevision = 0.obs;
  final refreshError = ''.obs;
  StreamSubscription<BoxEvent>? _accountSubscription;
  int? _accountId;
  int _infoRequest = 0;
  int _statRequest = 0;
  // 用户信息 头像、昵称、lv
  Rx<UserInfoData> userInfo = UserInfoData().obs;
  // 用户状态 动态、关注、粉丝
  Rx<UserStat> userStat = UserStat().obs;
  RxBool userLogin = false.obs;
  Box userInfoCache = GStrorage.userInfo;
  Box setting = GStrorage.setting;
  Rx<ThemeType> themeType = ThemeType.system.obs;

  @override
  onInit() {
    super.onInit();

    syncStoredAccount();
    _accountSubscription =
        userInfoCache.watch(key: 'userInfoCache').listen((_) {
      if (syncStoredAccount()) queryUserInfo();
    });

    themeType.value = ThemeType.values[setting.get(SettingBoxKey.themeMode,
        defaultValue: ThemeType.system.code)];
  }

  /// Invalidates outstanding responses before publishing a different account.
  bool syncStoredAccount({bool force = false}) {
    final cached = userInfoCache.get('userInfoCache') as UserInfoData?;
    final id = cached?.mid;
    if (!force && id == _accountId) return false;
    _accountId = id;
    _infoRequest++;
    _statRequest++;
    userInfo.value = cached ?? UserInfoData();
    userStat.value = UserStat();
    userLogin.value = id != null && id > 0;
    refreshError.value = '';
    BlackHttp.revision.value++;
    sessionRevision.value++;
    return true;
  }

  bool _isCurrent(int session, int? account) =>
      !isClosed &&
      session == sessionRevision.value &&
      account == _accountId &&
      account == (userInfoCache.get('userInfoCache') as UserInfoData?)?.mid;

  @override
  void onClose() {
    _infoRequest++;
    _statRequest++;
    _accountSubscription?.cancel();
    super.onClose();
  }

  onLogin() async {
    if (!userLogin.value) {
      // 旧登录页会在打开时立即初始化已过时的极验原生 SDK，部分
      // Android 版本会因此直接终止进程。统一使用 Bilibili 官方 H5 登录。
      await RoutePush.loginPush();
      syncStoredAccount();
      await queryUserInfo();
    } else {
      int mid = userInfo.value.mid!;
      String face = userInfo.value.face ?? '';
      await Get.toNamed(
        '/member?mid=$mid',
        arguments: {'face': face},
      );
      await queryUserInfo();
    }
  }

  Future queryUserInfo() async {
    syncStoredAccount();
    if (!userLogin.value) {
      return {'status': false};
    }
    final session = sessionRevision.value;
    final account = _accountId;
    final request = ++_infoRequest;
    // A new refresh also supersedes any pending statistics from the last one.
    _statRequest++;
    try {
      final res = await _infoLoader();
      if (!_isCurrent(session, account) || request != _infoRequest) {
        return {'status': false, 'stale': true};
      }
      final data = res['data'];
      if (res['status'] != true || data is! UserInfoData) {
        refreshError.value = '账号资料刷新失败，下拉可重试';
        return {'status': false};
      }
      if (data.isLogin != true) {
        refreshError.value = '登录状态已失效，请重新登录';
        return {'status': false};
      }
      if (data.mid != account) {
        refreshError.value = '账号信息不一致，请重新登录';
        return {'status': false};
      }
      // Hive updates its in-memory value synchronously before this Future ends.
      await userInfoCache.put('userInfoCache', data);
      if (!_isCurrent(session, account) || request != _infoRequest) {
        return {'status': false, 'stale': true};
      }
      userInfo.value = data;
      refreshError.value = '';
      return await queryUserStatOwner();
    } catch (_) {
      if (!_isCurrent(session, account) || request != _infoRequest) {
        return {'status': false, 'stale': true};
      }
      refreshError.value = '账号资料刷新失败，下拉可重试';
      return {'status': false};
    }
  }

  Future queryUserStatOwner() async {
    if (!userLogin.value) return {'status': false};
    final session = sessionRevision.value;
    final account = _accountId;
    final request = ++_statRequest;
    try {
      final res = await _statLoader();
      if (!_isCurrent(session, account) || request != _statRequest) {
        return {'status': false, 'stale': true};
      }
      if (res['status'] == true && res['data'] is UserStat) {
        userStat.value = res['data'];
        refreshError.value = '';
      } else {
        refreshError.value = '账号统计刷新失败，下拉可重试';
      }
      return res;
    } catch (_) {
      if (!_isCurrent(session, account) || request != _statRequest) {
        return {'status': false, 'stale': true};
      }
      refreshError.value = '账号统计刷新失败，下拉可重试';
      return {'status': false};
    }
  }

  Future resetUserInfo() async {
    _accountId = null;
    _infoRequest++;
    _statRequest++;
    userInfo.value = UserInfoData();
    userStat.value = UserStat();
    userLogin.value = false;
    refreshError.value = '';
    sessionRevision.value++;
    await userInfoCache.delete('userInfoCache');
    BlackHttp.revision.value++;
  }

  onChangeTheme() {
    Brightness currentBrightness =
        MediaQuery.of(Get.context!).platformBrightness;
    ThemeType currentTheme = themeType.value;
    switch (currentTheme) {
      case ThemeType.dark:
        setting.put(SettingBoxKey.themeMode, ThemeType.light.code);
        themeType.value = ThemeType.light;
        break;
      case ThemeType.light:
        setting.put(SettingBoxKey.themeMode, ThemeType.dark.code);
        themeType.value = ThemeType.dark;
        break;
      case ThemeType.system:
        // 判断当前的颜色模式
        if (currentBrightness == Brightness.light) {
          setting.put(SettingBoxKey.themeMode, ThemeType.dark.code);
          themeType.value = ThemeType.dark;
        } else {
          setting.put(SettingBoxKey.themeMode, ThemeType.light.code);
          themeType.value = ThemeType.light;
        }
        break;
    }
    Get.forceAppUpdate();
  }

  pushFollow() async {
    if (!userLogin.value) {
      SmartDialog.showToast('账号未登录');
      return;
    }
    await Get.toNamed('/follow?mid=${userInfo.value.mid}',
        preventDuplicates: false);
    await queryUserInfo();
  }

  pushFans() async {
    if (!userLogin.value) {
      SmartDialog.showToast('账号未登录');
      return;
    }
    await Get.toNamed('/fan?mid=${userInfo.value.mid}',
        preventDuplicates: false);
    await queryUserInfo();
  }

  pushDynamic() async {
    if (!userLogin.value) {
      SmartDialog.showToast('账号未登录');
      return;
    }
    await Get.toNamed('/memberDynamics?mid=${userInfo.value.mid}',
        preventDuplicates: false);
    await queryUserInfo();
  }
}
