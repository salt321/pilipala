import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:pilipala/http/black.dart';
import 'package:pilipala/common/widgets/network_img_layer.dart';
import 'package:pilipala/models/dynamics/up.dart';
import 'package:pilipala/models/live/item.dart';
import 'package:pilipala/utils/feed_back.dart';
import 'package:pilipala/utils/utils.dart';

class UpPanel extends StatefulWidget {
  final FollowUpModel upData;
  final bool desktopSidebar;

  const UpPanel({
    super.key,
    required this.upData,
    this.desktopSidebar = false,
  });

  @override
  State<UpPanel> createState() => _UpPanelState();
}

class _UpPanelState extends State<UpPanel> {
  final ScrollController scrollController = ScrollController();
  List<UpItem> upList = [];
  List<LiveUserItem> liveList = [];
  MyInfo? userInfo;

  void listFormat() {
    BlackHttp.revision.value;
    userInfo = widget.upData.myInfo;
    upList = (widget.upData.upList ?? <UpItem>[])
        .where((item) => !BlackHttp.isBlocked(item.mid))
        .toList();
    liveList = (widget.upData.liveList ?? <LiveUserItem>[])
        .where((item) => !BlackHttp.isBlocked(item.mid))
        .toList();
  }

  @override
  void dispose() {
    scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Obx(() => _buildPanel(context));

  Widget _buildPanel(BuildContext context) {
    listFormat();
    if (widget.desktopSidebar) return _desktopPanel();
    if (liveList.isEmpty &&
        upList.isEmpty &&
        !widget.upData.frequentLoaded &&
        !widget.upData.frequentFailed) {
      return const SliverToBoxAdapter(child: SizedBox.shrink());
    }
    return SliverToBoxAdapter(
        child: Container(
      color: Theme.of(context).colorScheme.surface,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        _sectionHeader(
          icon: Icons.history_rounded,
          title: widget.upData.frequentLoaded ? '最常访问' : '关注动态',
          trailing: '更多 ›',
          onTap: userInfo?.mid == null
              ? null
              : () => Get.toNamed('/follow?mid=${userInfo!.mid}'),
        ),
        if (widget.upData.frequentFailed)
          const Padding(
            padding: EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: Text('最常访问加载失败，暂显示关注动态；下拉可重试'),
          ),
        if (widget.upData.frequentLoaded && upList.isEmpty)
          const Padding(
            padding: EdgeInsets.fromLTRB(16, 0, 16, 16),
            child: Text('暂无可显示的最常访问用户'),
          ),
        if (upList.isNotEmpty) _avatarRow(upList, controller: scrollController),
        if (liveList.isNotEmpty) ...[
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: SizedBox(
              key: const ValueKey('frequent-live-gap'),
              height: 1,
              width: double.infinity,
              child: ColoredBox(
                  color: Theme.of(context)
                      .colorScheme
                      .onSurface
                      .withValues(alpha: 0.08)),
            ),
          ),
          _sectionHeader(
            icon: Icons.live_tv_rounded,
            title: '关注直播',
            trailing: '${liveList.length}人直播中',
          ),
          _avatarRow(liveList),
        ],
        _sectionGap('header-feed-gap'),
        const Padding(
          padding: EdgeInsets.fromLTRB(16, 16, 16, 8),
          child: Text('最新动态',
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600)),
        ),
      ]),
    ));
  }

  Widget _desktopPanel() => SliverMainAxisGroup(slivers: [
        SliverToBoxAdapter(
            child: _sectionHeader(
                icon: Icons.history_rounded,
                title: widget.upData.frequentLoaded ? '最常访问' : '关注动态',
                trailing: '更多 ›',
                onTap: userInfo?.mid == null
                    ? null
                    : () => Get.toNamed('/follow?mid=${userInfo!.mid}'))),
        if (widget.upData.frequentFailed || upList.isEmpty)
          SliverToBoxAdapter(
              child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Text(widget.upData.frequentFailed
                      ? '常访加载失败，请点击顶部刷新重试'
                      : '暂无常访用户'))),
        SliverList(
            delegate: SliverChildBuilderDelegate(
                (context, index) => _desktopUserRow(upList[index], false),
                childCount: upList.length)),
        const SliverToBoxAdapter(
            child: Divider(indent: 16, endIndent: 16, height: 28)),
        SliverToBoxAdapter(
            child: _sectionHeader(
                icon: Icons.live_tv_outlined,
                title: '关注直播',
                trailing: '${liveList.length}人直播中')),
        if (liveList.isEmpty)
          const SliverToBoxAdapter(
              child: Padding(
                  padding: EdgeInsets.all(16), child: Text('暂无正在直播的关注用户'))),
        SliverList(
            delegate: SliverChildBuilderDelegate(
                (context, index) => _desktopUserRow(liveList[index], true),
                childCount: liveList.length)),
      ]);

  Widget _desktopUserRow(dynamic data, bool live) => ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
        leading: SizedBox(
            width: 36,
            height: 36,
            child: data.face?.isNotEmpty == true
                ? NetworkImgLayer(
                    src: data.face, type: 'avatar', width: 36, height: 36)
                : const CircleAvatar(child: Icon(Icons.person_outline))),
        title: Text(data.uname ?? '未知用户',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 14)),
        onTap: data.mid == null || data.mid <= 0
            ? null
            : () => Get.toNamed('/member?mid=${data.mid}', arguments: {
                  'face': data.face,
                  'heroTag': Utils.makeHeroTag(data.mid)
                }),
        trailing: live
            ? TextButton(
                onPressed: data.roomId == null
                    ? null
                    : () {
                        final item = LiveItemModel.fromJson({
                          'title': data.title,
                          'uname': data.uname ?? '',
                          'face': data.face,
                          'roomid': data.roomId
                        });
                        Get.toNamed('/liveRoom?roomid=${data.roomId}',
                            arguments: {'liveItem': item});
                      },
                child: const Text('观看'))
            : null,
      );

  Widget _sectionHeader(
      {required IconData icon,
      required String title,
      required String trailing,
      VoidCallback? onTap}) {
    final colors = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 40),
        child: Row(children: [
          Icon(icon, size: 18, color: colors.onSurfaceVariant),
          const SizedBox(width: 8),
          Expanded(
              child: Text(title,
                  style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: colors.onSurface))),
          const SizedBox(width: 8),
          InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(6),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: Text(trailing,
                  style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w400,
                      color: colors.onSurfaceVariant)),
            ),
          ),
        ]),
      ),
    );
  }

  Widget _sectionGap(String key) {
    final colors = Theme.of(context).colorScheme;
    // Paint our own contrasting band instead of relying on parent backgrounds.
    return SizedBox(
      key: ValueKey(key),
      height: 10,
      width: double.infinity,
      child: ColoredBox(
          color: Color.alphaBlend(
              colors.onSurface.withValues(alpha: 0.12), colors.surface)),
    );
  }

  Widget _avatarRow(List<dynamic> items, {ScrollController? controller}) {
    final scale = MediaQuery.textScalerOf(context).scale(12) / 12;
    return SizedBox(
        height: 70 + 32 * scale,
        child: ListView.builder(
          controller: controller,
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 10),
          itemCount: items.length,
          itemBuilder: (context, index) => SizedBox(
              width: 64 + 12 * scale, child: upItemBuild(items[index], index)),
        ));
  }

  Widget upItemBuild(data, i) {
    final validUser = data.mid != null && data.mid > 0;
    final live = data.type == 'live';
    final scale = MediaQuery.textScalerOf(context).scale(12);
    return InkWell(
      onTap: !validUser
          ? null
          : () {
              feedBack();
              Get.toNamed('/member?mid=${data.mid}', arguments: {
                'face': data.face,
                'heroTag': Utils.makeHeroTag(data.mid)
              });
            },
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 5),
        child: Column(mainAxisAlignment: MainAxisAlignment.start, children: [
          SizedBox(
              height: 64,
              child: Stack(alignment: Alignment.topCenter, children: [
                Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: SizedBox(
                      width: 48,
                      height: 48,
                      child: data.face?.isNotEmpty == true
                          ? NetworkImgLayer(
                              width: 48,
                              height: 48,
                              src: data.face,
                              type: 'avatar',
                              fadeInDuration: Duration.zero,
                              fadeOutDuration: Duration.zero)
                          : const CircleAvatar(
                              radius: 24, child: Icon(Icons.person_outline)),
                    )),
                if (!live && (data.hasUpdate ?? false))
                  Positioned(
                      top: 44,
                      right: 8,
                      child: Container(
                          width: 8,
                          height: 8,
                          decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: Theme.of(context).colorScheme.primary))),
                if (live)
                  Positioned(
                      bottom: 0,
                      child: InkWell(
                        onTap: data.roomId == null
                            ? null
                            : () {
                                final liveItem = LiveItemModel.fromJson({
                                  'title': data.title,
                                  'uname': data.uname ?? '',
                                  'face': data.face,
                                  'roomid': data.roomId,
                                });
                                Get.toNamed('/liveRoom?roomid=${data.roomId}',
                                    arguments: {'liveItem': liveItem});
                              },
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 6, vertical: 2),
                          decoration: BoxDecoration(
                              color: Theme.of(context).colorScheme.primary,
                              borderRadius: BorderRadius.circular(12)),
                          child: Text('直播中',
                              style: TextStyle(
                                  fontSize: 11,
                                  color:
                                      Theme.of(context).colorScheme.onPrimary)),
                        ),
                      )),
              ])),
          const SizedBox(height: 4),
          SizedBox(
              height: scale * 2.6,
              child: Text(data.uname ?? '未知用户',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                      fontSize: 12,
                      height: 1.3,
                      color: Theme.of(context).colorScheme.onSurfaceVariant))),
        ]),
      ),
    );
  }
}

class UpPanelSkeleton extends StatelessWidget {
  const UpPanelSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    return ListView.builder(
      scrollDirection: Axis.horizontal,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: 10,
      itemBuilder: ((context, index) {
        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 0),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                width: 50,
                height: 50,
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.onInverseSurface,
                  borderRadius: BorderRadius.circular(50),
                ),
              ),
              Container(
                margin: const EdgeInsets.only(top: 6),
                width: 45,
                height: 12,
                color: Theme.of(context).colorScheme.onInverseSurface,
              ),
            ],
          ),
        );
      }),
    );
  }
}
