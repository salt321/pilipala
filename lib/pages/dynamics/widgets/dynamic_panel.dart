import 'package:flutter/material.dart';
import 'package:pilipala/http/black.dart';
import 'package:pilipala/http/dynamics.dart';
import 'package:get/get.dart';
import 'package:pilipala/models/dynamics/result.dart';
import 'package:pilipala/pages/dynamics/index.dart';

import 'action_panel.dart';
import 'author_panel.dart';
import 'content_panel.dart';
import 'forward_panel.dart';

/// 所有动态页面共用的渲染入口。
class DynamicPanel extends StatefulWidget {
  const DynamicPanel({
    required this.item,
    this.source,
    this.openDetailOnTap = true,
    this.showActions,
    this.nested = false,
    super.key,
  });

  final DynamicItemModel item;
  final String? source;
  final bool openDetailOnTap;
  final bool? showActions;
  final bool nested;

  @override
  State<DynamicPanel> createState() => _DynamicPanelState();
}

class _DynamicPanelState extends State<DynamicPanel> {
  bool _opening = false;
  DynamicItemModel get item => widget.item;
  String? get source => widget.source;
  bool get nested => widget.nested;
  bool get openDetailOnTap => widget.openDetailOnTap;
  bool? get showActions => widget.showActions;

  bool get _showActions => showActions ?? source == null;

  @override
  Widget build(BuildContext context) {
    return Obx(() => BlackHttp.isBlocked(item.modules?.moduleAuthor?.mid) ||
            BlackHttp.isBlocked(item.orig?.modules?.moduleAuthor?.mid)
        ? const SizedBox.shrink()
        : _buildVisible(context));
  }

  Widget _buildVisible(BuildContext context) {
    final hasContent = item.modules?.moduleDynamic != null;
    final colors = Theme.of(context).colorScheme;
    final gapColor = Color.alphaBlend(
        colors.onSurface.withValues(alpha: 0.12), colors.surface);
    // A stable neutral inset, independent of dynamic theme container colors.
    final quoteColor = Color.alphaBlend(
        Colors.black.withValues(
            alpha:
                Theme.of(context).brightness == Brightness.dark ? 0.24 : 0.06),
        colors.surface);
    _ensureStats();
    return Padding(
      padding: source == 'detail'
          ? const EdgeInsets.only(bottom: 12)
          : EdgeInsets.zero,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Material(
          elevation: 0,
          key: nested ? const ValueKey('quoted-dynamic-surface') : null,
          color: nested ? quoteColor : colors.surface,
          shape: nested
              ? RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                  side: BorderSide(
                      color: colors.onSurface.withValues(alpha: 0.12)))
              : null,
          clipBehavior: Clip.hardEdge,
          child: InkWell(
            onTap: openDetailOnTap && !_opening ? _openDetail : null,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.start,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 12, 12, 8),
                  child: AuthorPanel(item: item),
                ),
                if (hasContent) Content(item: item, source: source),
                if (_opening) const LinearProgressIndicator(),
                _attachment(context),
                const SizedBox(height: 2),
                if (_showActions && _hasCompleteStats) ActionPanel(item: item),
              ],
            ),
          ),
        ),
        // 列表分隔独立于卡片主题色，避免动态取色使两者融在一起。
        if (!nested && source != 'detail')
          SizedBox(
            key: const ValueKey('dynamic-card-gap'),
            height: 10,
            child: ColoredBox(color: gapColor),
          ),
      ]),
    );
  }

  void _ensureStats() {
    final modules = item.modules;
    if (modules == null || modules.moduleStat != null) return;
    modules.moduleStat = ModuleStatModel(
      comment: Comment(count: null, forbidden: false),
      forward: ForWard(count: null, forbidden: false),
      like: Like(count: null, forbidden: false, status: false),
    );
  }

  bool get _hasCompleteStats =>
      item.idStr?.isNotEmpty == true && item.modules?.moduleStat != null;

  Future<void> _openDetail() async {
    if (_opening) return;
    if (nested) {
      final id = item.idStr;
      final route = ModalRoute.of(context);
      final account = BlackHttp.account;
      setState(() => _opening = true);
      try {
        if (id == null || id.isEmpty) throw StateError('missing dynamic id');
        final result = await DynamicsHttp.dynamicDetail(id: id);
        if (!mounted ||
            route?.isCurrent == false ||
            account != BlackHttp.account) return;
        final original = result['data'];
        if (result['status'] != true ||
            original is! DynamicItemModel ||
            original.idStr != id) {
          throw StateError('original dynamic unavailable');
        }
        // 原文详情不能复用转发卡片的简略 basic；评论使用接口返回的标识。
        Get.toNamed(
          '/dynamicDetail',
          arguments: {'item': original, 'floor': 1},
          preventDuplicates: false,
        );
      } catch (error) {
        debugPrint('Original dynamic detail failed: ${error.runtimeType}');
        if (mounted &&
            route?.isCurrent != false &&
            account == BlackHttp.account) {
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text('原动态加载失败，可能已删除、无访问权限或网络异常，请点击原文重试'),
          ));
        }
      } finally {
        if (mounted) setState(() => _opening = false);
      }
      return;
    }
    if (source == 'member') {
      Get.toNamed(
        '/dynamicDetail',
        arguments: {'item': item, 'floor': 1},
      );
      return;
    }
    Get.put(DynamicsController()).pushDetail(item, 1);
  }

  Widget _attachment(BuildContext context) {
    if (item.type == 'DYNAMIC_TYPE_FORWARD') {
      final original = item.orig;
      if (original == null) {
        return const Padding(
            padding: EdgeInsets.all(12), child: Text('原动态暂不可用或引用层级过深，请打开详情查看'));
      }
      return Padding(
        padding: const EdgeInsets.fromLTRB(12, 4, 12, 8),
        child: DynamicPanel(
          item: DynamicItemModel(
            basic: original.basic,
            idStr: original.isStr,
            modules: original.modules,
            type: original.type,
            visible: original.visible,
            orig: original.orig,
          ),
          source: source,
          openDetailOnTap: original.isStr?.isNotEmpty == true,
          showActions: false,
          nested: true,
        ),
      );
    }

    try {
      // 附件统一交给原有渲染器；模型层负责兼容新版接口字段。
      return forWard(item, context, null, source);
    } catch (error) {
      debugPrint('DynamicPanel attachment failed: ${error.runtimeType}');
      return const Padding(
          padding: EdgeInsets.all(12), child: Text('动态附件暂无法显示，请打开详情重试'));
    }
  }
}
