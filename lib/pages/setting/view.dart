import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:pilipala/pages/setting/index.dart';
import 'package:pilipala/pages/setting/pages/error_diagnostics.dart';
import 'package:pilipala/common/widgets/desktop_shell.dart';
import 'package:pilipala/pages/setting/pages/desktop_shortcut_settings.dart';

class SettingPage extends StatelessWidget {
  const SettingPage({super.key});

  @override
  Widget build(BuildContext context) {
    final SettingController settingController = Get.put(SettingController());
    return Scaffold(
      appBar: AppBar(
        centerTitle: false,
        titleSpacing: 0,
        title: Text(
          '设置',
          style: Theme.of(context).textTheme.titleMedium,
        ),
      ),
      body: ListView(
        children: [
          if (DesktopShell.supported)
            ListTile(
              onTap: () => Get.to(() => const DesktopShortcutSettingsPage()),
              title: const Text('桌面快捷键'),
              subtitle: const Text('自定义按键、冲突检查与恢复默认'),
              leading: const Icon(Icons.keyboard_outlined),
            ),
          ListTile(
            onTap: () => Get.toNamed('/privacySetting'),
            dense: false,
            title: const Text('隐私设置'),
          ),
          ListTile(
            onTap: () => Get.toNamed('/recommendSetting'),
            dense: false,
            title: const Text('推荐设置'),
          ),
          ListTile(
            onTap: () => Get.toNamed('/playSetting'),
            dense: false,
            title: const Text('播放设置'),
          ),
          ListTile(
            onTap: () => Get.toNamed('/styleSetting'),
            dense: false,
            title: const Text('外观设置'),
          ),
          ListTile(
            onTap: () => Get.toNamed('/extraSetting'),
            dense: false,
            title: const Text('其他设置'),
          ),
          Obx(
            () => Visibility(
              visible: settingController.userLogin.value,
              child: ListTile(
                onTap: () => settingController.loginOut(),
                dense: false,
                title: const Text('退出登录'),
              ),
            ),
          ),
          ListTile(
            onTap: () => Get.toNamed('/about'),
            dense: false,
            title: const Text('关于'),
          ),
          ListTile(
            onTap: () => Get.to(() => const ErrorDiagnosticsPage()),
            title: const Text('错误诊断'),
            subtitle: const Text('本机脱敏记录，不自动上传'),
          ),
        ],
      ),
    );
  }
}
