import 'package:flutter/material.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';
import 'package:pilipala/http/black.dart';
import 'package:pilipala/http/video.dart';

class BlacklistDialog extends StatefulWidget {
  const BlacklistDialog(
      {super.key,
      required this.mid,
      required this.name,
      this.removing = false,
      this.serverBlocked = false});
  final int mid;
  final String name;
  final bool removing;
  final bool serverBlocked;

  static Future<void> open(
      {required int mid,
      required String name,
      bool removing = false,
      bool serverBlocked = false}) async {
    await Get.dialog<void>(
        BlacklistDialog(
            mid: mid,
            name: name,
            removing: removing,
            serverBlocked: serverBlocked),
        barrierDismissible: false);
  }

  @override
  State<BlacklistDialog> createState() => _BlacklistDialogState();
}

class _BlacklistDialogState extends State<BlacklistDialog> {
  int _choice = 0;
  bool _busy = false;
  bool _localDone = false;
  bool _serverDone = false;
  String? _message;
  final int _account = BlackHttp.account;

  @override
  void initState() {
    super.initState();
    if (widget.removing) _choice = 2;
  }

  List<int> get _availableChoices {
    BlackHttp.revision.value;
    if (_account != BlackHttp.account) return const [];
    if (!widget.removing) return const [0, 1, 2];
    final local = BlackHttp.localIds.contains(widget.mid);
    // 主页关系查询可补足尚未同步的名单；本次解除成功后不再使用提示值。
    final server = BlackHttp.serverIds.contains(widget.mid) ||
        (widget.serverBlocked && !_serverDone);
    return [if (local) 0, if (server) 1, if (local && server) 2];
  }

  int? get _selectedChoice {
    final choices = _availableChoices;
    return choices.contains(_choice) ? _choice : choices.lastOrNull;
  }

  Future<void> _submit() async {
    if (_busy) return;
    final choice = _selectedChoice;
    if (choice == null) return;
    setState(() {
      _busy = true;
      _message = null;
    });
    final results = <String>[];
    var success = true;
    try {
      if (_account != BlackHttp.account) throw StateError('Account changed');
      if (choice != 1) {
        try {
          if (!_localDone) {
            await BlackHttp.setLocal(widget.mid, !widget.removing);
          }
          _localDone = true;
          results.add(widget.removing ? '本地屏蔽已解除' : '本地屏蔽成功');
        } catch (_) {
          success = false;
          results.add('本地保存失败，请重试');
        }
      }
      if (choice != 0) {
        if (_account <= 0 || _account != BlackHttp.account) {
          success = false;
          results.add('B站操作未执行：请确认当前登录账号');
        } else {
          final result = _serverDone
              ? {'status': true}
              : await VideoHttp.relationMod(
                  mid: widget.mid, act: widget.removing ? 6 : 5, reSrc: 11);
          final ok = result['status'] == true;
          _serverDone = ok;
          success = success && ok;
          results.add(ok
              ? (widget.removing ? 'B站拉黑已解除' : 'B站拉黑成功')
              : 'B站操作失败：${result['msg']}');
        }
      }
      if (!mounted) return;
      if (success) {
        Navigator.pop(context);
        SmartDialog.showToast(results.join('；'));
      } else {
        setState(() => _message = results.join('\n'));
      }
    } catch (_) {
      if (mounted) setState(() => _message = '账号或操作状态发生变化，请关闭后刷新检查');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Obx(() => PopScope(
        canPop: !_busy,
        child: AlertDialog(
          title: Text('${widget.removing ? '解除屏蔽' : '屏蔽'}「${widget.name}」'),
          content: SingleChildScrollView(
              child: Column(mainAxisSize: MainAxisSize.min, children: [
            if (_availableChoices.isEmpty)
              const Text('当前没有可解除的屏蔽，或账号已变化，请关闭后刷新。'),
            for (final i in _availableChoices)
              RadioListTile<int>(
                value: i,
                groupValue: _selectedChoice,
                title: Text(widget.removing
                    ? ['解除本地屏蔽', '解除 B站拉黑', '同时解除两种屏蔽'][i]
                    : ['仅本地屏蔽', '仅 B站拉黑', '本地屏蔽 + B站拉黑'][i]),
                subtitle: Text(widget.removing
                    ? '只解除所选范围，另一份名单不变'
                    : [
                        '只在本 App 隐藏，不改变 B站关系',
                        '修改 B站账号关系并同步过滤',
                        '分别执行，两项结果单独报告'
                      ][i]),
                onChanged:
                    _busy ? null : (value) => setState(() => _choice = value!),
              ),
            if (_busy) const LinearProgressIndicator(),
            if (_message != null)
              Text(_message!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error)),
            if (_message != null && (_localDone || _serverDone))
              const Text('关闭不会撤销已成功的操作；可在黑名单管理中按来源解除。'),
          ])),
          actions: [
            TextButton(
                onPressed: _busy ? null : () => Navigator.pop(context),
                child: Text(_localDone || _serverDone ? '关闭' : '取消')),
            FilledButton(
                onPressed: _busy || _selectedChoice == null ? null : _submit,
                child: Text(widget.removing ? '确认解除' : '确认屏蔽')),
          ],
        ),
      ));
}
