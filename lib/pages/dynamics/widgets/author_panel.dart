import 'package:flutter/material.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';
import 'package:pilipala/common/widgets/network_img_layer.dart';
import 'package:pilipala/http/user.dart';
import 'package:pilipala/http/black.dart';
import 'package:pilipala/http/video.dart';
import 'package:pilipala/common/widgets/blacklist_dialog.dart';
import 'package:share_plus/share_plus.dart';
import 'package:pilipala/models/dynamics/result.dart';
import 'package:pilipala/utils/feed_back.dart';
import 'package:pilipala/utils/utils.dart';

class AuthorPanel extends StatelessWidget {
  final DynamicItemModel item;
  const AuthorPanel({super.key, required this.item});

  @override
  Widget build(BuildContext context) {
    final author = item.modules?.moduleAuthor;
    final mid = author?.mid;
    final heroTag = Utils.makeHeroTag(mid ?? item.idStr ?? 'unknown');
    final vipStatus = (author?.vip?['status'] as num?)?.toInt() ?? 0;
    return Row(
      children: [
        GestureDetector(
          onTap: () {
            // 番剧
            if (author?.type == 'AUTHOR_TYPE_PGC' || mid == null) {
              return;
            }
            feedBack();
            Get.toNamed(
              '/member?mid=$mid',
              arguments: {'face': author?.face, 'heroTag': heroTag},
            );
          },
          child: Hero(
            tag: heroTag,
            child: author?.face?.isNotEmpty == true
                ? NetworkImgLayer(
                    width: 40,
                    height: 40,
                    type: 'avatar',
                    src: author!.face,
                  )
                : const CircleAvatar(
                    radius: 20,
                    child: Icon(Icons.person_outline),
                  ),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                author?.name?.isNotEmpty == true ? author!.name! : '未知用户',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: vipStatus > 0
                      ? const Color.fromARGB(255, 251, 100, 163)
                      : Theme.of(context).colorScheme.onSurface,
                  fontSize: Theme.of(context).textTheme.titleSmall!.fontSize,
                ),
              ),
              DefaultTextStyle.merge(
                style: TextStyle(
                  color: Theme.of(context).colorScheme.outline,
                  fontSize: Theme.of(context).textTheme.labelSmall!.fontSize,
                ),
                child: Row(
                  children: [
                    Text(author?.pubTime ?? ''),
                    if (author?.pubTime?.isNotEmpty == true &&
                        author?.pubAction?.isNotEmpty == true)
                      const Text(' '),
                    Flexible(
                      child: Text(
                        author?.pubAction ?? '',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              )
            ],
          ),
        ),
        if (item.idStr?.isNotEmpty == true)
          SizedBox(
            width: 48,
            height: 48,
            child: IconButton(
              style: ButtonStyle(
                padding: WidgetStateProperty.all(EdgeInsets.zero),
              ),
              onPressed: () {
                showModalBottomSheet(
                  context: context,
                  useRootNavigator: true,
                  isScrollControlled: true,
                  builder: (context) {
                    return MorePanel(item: item);
                  },
                );
              },
              icon: const Icon(Icons.more_vert_outlined, size: 18),
              tooltip: '更多操作',
            ),
          ),
      ],
    );
  }
}

class MorePanel extends StatefulWidget {
  final DynamicItemModel item;
  const MorePanel({super.key, required this.item});

  @override
  State<MorePanel> createState() => _MorePanelState();
}

class _MorePanelState extends State<MorePanel> {
  bool _busy = false;

  Future<void> _runAction(Future<void> Function() action) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await action();
    } catch (_) {
      SmartDialog.showToast('操作未完成，请检查网络后重试');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _changeFollow() async {
    final account = BlackHttp.account;
    final author = widget.item.modules?.moduleAuthor;
    if (author?.mid == null) return;
    final following = author?.following == true;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(following ? '取消关注？' : '关注用户？'),
        content: Text(author?.name ?? '该用户'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('取消')),
          FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('确认')),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    if (account != BlackHttp.account) {
      SmartDialog.showToast('账号已变化，请关闭后重新操作');
      return;
    }
    final result = await VideoHttp.relationMod(
        mid: author!.mid!, act: following ? 2 : 1, reSrc: 11);
    if (result['status'] != true) {
      SmartDialog.showToast(result['msg'] ?? '关注操作失败，请重试');
      return;
    }
    author.following = !following;
    SmartDialog.showToast(following ? '已取消关注' : '已关注');
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final author = widget.item.modules?.moduleAuthor;
    final mid = author?.mid;
    final id = widget.item.idStr;
    final validId = id != null && RegExp(r'^\d+$').hasMatch(id);
    final bvid = widget.item.modules?.moduleDynamic?.major?.archive?.bvid;
    final canManage = mid != null &&
        mid > 0 &&
        mid != BlackHttp.account &&
        author?.type != 'AUTHOR_TYPE_PGC';
    return PopScope(
      canPop: !_busy,
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            if (_busy) const LinearProgressIndicator(),
            ListTile(
              leading: Icon(Icons.share_outlined,
                  color: Theme.of(context).colorScheme.primary),
              title: const Text('分享'),
              enabled: !_busy && validId,
              onTap: () => _runAction(() async {
                await Share.share('https://t.bilibili.com/$id');
                if (context.mounted) Navigator.pop(context);
              }),
            ),
            const Divider(height: 1, indent: 20),
            if (canManage) ...[
              ListTile(
                leading: Icon(Icons.person_remove_outlined,
                    color: Theme.of(context).colorScheme.primary),
                title: Text(author?.following == true ? '取消关注' : '关注用户'),
                enabled: !_busy,
                onTap: () => _runAction(_changeFollow),
              ),
              const Divider(height: 1, indent: 20),
              ListTile(
                leading: Icon(Icons.block_outlined,
                    color: Theme.of(context).colorScheme.primary),
                title: const Text('屏蔽用户'),
                enabled: !_busy,
                onTap: () {
                  Navigator.pop(context);
                  BlacklistDialog.open(
                      mid: mid, name: author?.name ?? 'UID $mid');
                },
              ),
              const Divider(height: 1, indent: 20),
            ],
            if (bvid?.isNotEmpty == true) ...[
              ListTile(
                leading: Icon(Icons.watch_later_outlined,
                    color: Theme.of(context).colorScheme.primary),
                title: const Text('稍后再看'),
                enabled: !_busy,
                onTap: () => _runAction(() async {
                  final result = await UserHttp.toViewLater(bvid: bvid!);
                  SmartDialog.showToast(result['msg'] ?? '操作结果未知，请重试');
                  if (result['status'] == true && context.mounted) {
                    Navigator.pop(context);
                  }
                }),
              ),
              const Divider(height: 1, indent: 20),
            ],
            ListTile(
              leading: Icon(Icons.report_gmailerrorred_outlined,
                  color: Theme.of(context).colorScheme.primary),
              title: const Text('打开动态网页举报'),
              enabled: !_busy && validId,
              onTap: () {
                Navigator.pop(context);
                Get.toNamed('/webview', parameters: {
                  'url': 'https://t.bilibili.com/$id',
                  'type': 'url',
                  'pageTitle': '动态网页（请使用网页内举报入口）',
                });
              },
            ),
            Container(
                height: 8,
                color: Theme.of(context).colorScheme.surfaceContainerLow),
            ListTile(
              enabled: !_busy,
              onTap: () => Navigator.pop(context),
              title: const Text('取消', textAlign: TextAlign.center),
            ),
          ]),
        ),
      ),
    );
  }
}
