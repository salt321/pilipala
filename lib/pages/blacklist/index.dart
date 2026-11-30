import 'package:flutter/material.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';
import 'package:pilipala/common/widgets/blacklist_dialog.dart';
import 'package:pilipala/common/widgets/http_error.dart';
import 'package:pilipala/common/widgets/network_img_layer.dart';
import 'package:pilipala/http/black.dart';
import 'package:pilipala/models/user/black.dart';

class BlackListPage extends StatefulWidget {
  const BlackListPage({super.key});

  @override
  State<BlackListPage> createState() => _BlackListPageState();
}

class _BlackListPageState extends State<BlackListPage> {
  final BlackListController _blackListController =
      Get.put(BlackListController());
  final ScrollController scrollController = ScrollController();
  Future? _futureBuilderFuture;
  bool _isLoadingMore = false;

  Future<void> _refresh() async {
    final task = _blackListController.queryBlacklist();
    setState(() => _futureBuilderFuture = task);
    await task;
  }

  @override
  void initState() {
    super.initState();
    _futureBuilderFuture = _blackListController.queryBlacklist();
    scrollController.addListener(
      () async {
        if (scrollController.position.pixels >=
            scrollController.position.maxScrollExtent - 200) {
          if (!_isLoadingMore) {
            _isLoadingMore = true;
            await _blackListController.queryBlacklist(type: 'onLoad');
            _isLoadingMore = false;
          }
        }
      },
    );
  }

  @override
  void dispose() {
    scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        elevation: 0,
        scrolledUnderElevation: 0,
        titleSpacing: 0,
        centerTitle: false,
        title: Obx(
          () => Text(
            '黑名单管理 ${_blackListController.total.value == 0 ? '' : '- ${_blackListController.total.value}'}',
            style: Theme.of(context).textTheme.titleMedium,
          ),
        ),
      ),
      body: RefreshIndicator(
        onRefresh: _refresh,
        child: FutureBuilder(
          future: _futureBuilderFuture,
          builder: (BuildContext context, AsyncSnapshot snapshot) {
            if (snapshot.connectionState == ConnectionState.done) {
              var data =
                  snapshot.data ?? {'status': false, 'msg': '名单加载失败，请重试'};
              if (data['status']) {
                List<BlackListItem> list = _blackListController.blackList;
                return Obx(
                  () => list.isEmpty
                      ? CustomScrollView(
                          slivers: [
                            HttpError(errMsg: '你没有拉黑任何人哦～_～', fn: () => {})
                          ],
                        )
                      : ListView.builder(
                          controller: scrollController,
                          itemCount: list.length,
                          itemBuilder: (BuildContext context, int index) {
                            return ListTile(
                              onTap: () {},
                              leading: (list[index].face?.isNotEmpty ?? false)
                                  ? NetworkImgLayer(
                                      width: 45,
                                      height: 45,
                                      type: 'avatar',
                                      src: list[index].face,
                                    )
                                  : const CircleAvatar(
                                      child: Icon(Icons.person_outline)),
                              title: Text(
                                list[index].uname!,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(fontSize: 14),
                              ),
                              subtitle: Text(
                                _blackListController
                                    .sourceLabel(list[index].mid!),
                                maxLines: 1,
                                style: TextStyle(
                                    color:
                                        Theme.of(context).colorScheme.outline),
                                overflow: TextOverflow.ellipsis,
                              ),
                              dense: true,
                              trailing: TextButton(
                                onPressed: () => _blackListController
                                    .removeBlack(list[index].mid),
                                child: const Text('移除'),
                              ),
                            );
                          },
                        ),
                );
              } else {
                return CustomScrollView(
                  slivers: [
                    HttpError(
                      errMsg: data['msg'],
                      fn: _refresh,
                    )
                  ],
                );
              }
            } else {
              // 骨架屏
              return const SizedBox();
            }
          },
        ),
      ),
    );
  }
}

class BlackListController extends GetxController {
  int currentPage = 1;
  int pageSize = 50;
  RxInt total = 0.obs;
  RxList<BlackListItem> blackList = <BlackListItem>[].obs;
  final Map<int, BlackListItem> _details = {};
  bool _loading = false;
  bool _hasMore = true;
  late final Worker _revisionWorker;

  @override
  void onInit() {
    super.onInit();
    _revisionWorker = ever(BlackHttp.revision, (_) => _rebuildList());
  }

  @override
  void onClose() {
    _revisionWorker.dispose();
    super.onClose();
  }

  // 本地名单没有远端资料时使用 UID，不额外逐用户发起请求。
  void _rebuildList() {
    final ids = BlackHttp.blockedIds;
    blackList.assignAll(ids
        .map((id) => _details[id] ?? BlackListItem(mid: id, uname: 'UID $id')));
    total.value = ids.length;
  }

  String sourceLabel(int mid) {
    final local = BlackHttp.localIds.contains(mid);
    final server = BlackHttp.serverIds.contains(mid);
    return local && server ? '本地屏蔽 + B站拉黑' : (local ? '本地屏蔽' : 'B站拉黑');
  }

  Future queryBlacklist({type = 'init'}) async {
    if (_loading || (type != 'init' && !_hasMore)) return {'status': true};
    _loading = true;
    final account = BlackHttp.account;
    try {
      if (type == 'init') {
        currentPage = 1;
        _hasMore = true;
        _details.clear();
        _rebuildList();
        if (account > 0 && !await BlackHttp.ensureSynced(force: true)) {
          SmartDialog.showToast('B站同步失败，当前显示本地名单和已缓存的B站名单');
        }
      }
      if (account != BlackHttp.account || isClosed) {
        return {'status': false, 'msg': '账号已变化，请刷新'};
      }
      if (account > 0) {
        final result = await BlackHttp.blackList(pn: currentPage, ps: pageSize);
        if (account != BlackHttp.account || isClosed) {
          return {'status': false, 'msg': '账号已变化，请刷新'};
        }
        if (result['status'] == true) {
          final items =
              (result['data'] as BlackListDataModel).list ?? <BlackListItem>[];
          for (final item in items) {
            if (item.mid != null) _details[item.mid!] = item;
          }
          _hasMore = items.length == pageSize;
          currentPage++;
        } else {
          _hasMore = false;
          SmartDialog.showToast('B站用户资料加载失败，未加载资料的用户以UID显示；可下拉重试');
        }
      } else {
        _hasMore = false;
      }
      _rebuildList();
      return {'status': true};
    } catch (_) {
      _hasMore = false;
      SmartDialog.showToast('名单加载异常，已保留本地数据，请下拉重试');
      if (!isClosed) _rebuildList();
      return {'status': true};
    } finally {
      _loading = false;
    }
  }

  Future removeBlack(int? mid) async {
    if (mid == null) return;
    await BlacklistDialog.open(
        mid: mid, name: _details[mid]?.uname ?? 'UID $mid', removing: true);
    if (!isClosed) _rebuildList();
  }
}
