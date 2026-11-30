import 'package:easy_debounce/easy_throttle.dart';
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
  final Function? onClickUpCb;

  const UpPanel({
    super.key,
    required this.upData,
    this.onClickUpCb,
  });

  @override
  State<UpPanel> createState() => _UpPanelState();
}

class _UpPanelState extends State<UpPanel> {
  final ScrollController scrollController = ScrollController();
  int currentMid = -1;
  late double contentWidth = 56;
  List<UpItem> upList = [];
  List<LiveUserItem> liveList = [];
  static const itemPadding = EdgeInsets.symmetric(horizontal: 5, vertical: 0);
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

  void onClickUp(data, i) {
    currentMid = data.mid;
    widget.onClickUpCb?.call(data);
    // int liveLen = liveList.length;
    // int upLen = upList.length;
    // double itemWidth = contentWidth + itemPadding.horizontal;
    // double screenWidth = MediaQuery.sizeOf(context).width;
    // double moveDistance = 0.0;
    // if (itemWidth * (upList.length + liveList.length) <= screenWidth) {
    // } else if ((upLen - i - 0.5) * itemWidth > screenWidth / 2) {
    //   moveDistance = (i + liveLen + 0.5) * itemWidth + 46 - screenWidth / 2;
    // } else {
    //   moveDistance = (upLen + liveLen) * itemWidth + 46 - screenWidth;
    // }
    // data.hasUpdate = false;
    // scrollController.animateTo(
    //   moveDistance,
    //   duration: const Duration(milliseconds: 200),
    //   curve: Curves.linear,
    // );
    // setState(() {});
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
        Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 8, 4),
            child: Row(children: [
              Expanded(
                  child: Text(widget.upData.frequentLoaded ? '最常访问' : '关注动态',
                      style: const TextStyle(
                          fontSize: 17, fontWeight: FontWeight.w600))),
              TextButton(
                  onPressed: userInfo?.mid == null
                      ? null
                      : () => Get.toNamed('/follow?mid=${userInfo!.mid}'),
                  child: Text(liveList.isEmpty
                      ? '更多 ›'
                      : '${liveList.length}人直播中 · 更多 ›')),
            ])),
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
        if (liveList.isNotEmpty) _avatarRow(liveList),
        Container(
            height: 8,
            color: Theme.of(context).colorScheme.surfaceContainerLow),
      ]),
    ));
  }

  Widget _avatarRow(List<dynamic> items, {ScrollController? controller}) {
    final scale = MediaQuery.textScalerOf(context).scale(13) / 13;
    return SizedBox(
        height: 92 + 30 * scale,
        child: ListView.builder(
          controller: controller,
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 10),
          itemCount: items.length,
          itemBuilder: (context, index) => SizedBox(
              width: 76 + 12 * scale, child: upItemBuild(items[index], index)),
        ));
  }

  Widget upItemBuild(data, i) {
    bool isCurrent = currentMid == data.mid || currentMid == -1;
    return InkWell(
      onTap: () {
        feedBack();
        if (data.type == 'up') {
          EasyThrottle.throttle('follow', const Duration(milliseconds: 300),
              () {
            onClickUp(data, i);
          });
        } else if (data.type == 'live') {
          LiveItemModel liveItem = LiveItemModel.fromJson({
            'title': data.title,
            'uname': data.uname ?? '',
            'face': data.face,
            'roomid': data.roomId,
          });
          Get.toNamed(
            '/liveRoom?roomid=${data.roomId}',
            arguments: {'liveItem': liveItem},
          );
        }
      },
      onLongPress: () {
        feedBack();
        if (data.mid == -1) {
          return;
        }
        String heroTag = Utils.makeHeroTag(data.mid);
        Get.toNamed('/member?mid=${data.mid}',
            arguments: {'face': data.face, 'heroTag': heroTag});
      },
      child: Padding(
        padding: itemPadding,
        child: AnimatedOpacity(
          opacity: isCurrent ? 1 : 0.3,
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeInOut,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Badge(
                smallSize: 8,
                label: data.type == 'live' ? const Text('直播中') : null,
                textColor: Theme.of(context).colorScheme.onPrimary,
                alignment: data.type == 'live'
                    ? AlignmentDirectional.bottomCenter
                    : AlignmentDirectional.bottomEnd,
                padding: const EdgeInsets.only(left: 6, right: 6),
                isLabelVisible: data.type == 'live' ||
                    (data.type == 'up' && (data.hasUpdate ?? false)),
                backgroundColor: Theme.of(context).colorScheme.primary,
                child: data.face?.isNotEmpty == true
                    ? NetworkImgLayer(
                        width: 56,
                        height: 56,
                        src: data.face,
                        type: 'avatar',
                      )
                    : const CircleAvatar(
                        radius: 25,
                        backgroundImage: AssetImage(
                          'assets/images/noface.jpeg',
                        ),
                      ),
              ),
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: SizedBox(
                  width: contentWidth,
                  child: Text(
                    data.uname,
                    overflow: TextOverflow.ellipsis,
                    maxLines: 2,
                    softWrap: true,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                        color: currentMid == data.mid
                            ? Theme.of(context).colorScheme.primary
                            : Theme.of(context).colorScheme.outline,
                        fontSize:
                            Theme.of(context).textTheme.labelMedium!.fontSize),
                  ),
                ),
              ),
            ],
          ),
        ),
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
