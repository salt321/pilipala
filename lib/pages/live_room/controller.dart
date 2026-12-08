import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';
import 'package:hive/hive.dart';
import 'package:ns_danmaku/ns_danmaku.dart';
import 'package:pilipala/http/constants.dart';
import 'package:pilipala/http/init.dart';
import 'package:pilipala/http/live.dart';
import 'package:pilipala/models/live/message.dart';
import 'package:pilipala/models/live/quality.dart';
import 'package:pilipala/models/live/room_info.dart';
import 'package:pilipala/plugin/pl_player/index.dart';
import 'package:pilipala/plugin/pl_socket/index.dart';
import 'package:pilipala/utils/live.dart';
import '../../models/live/room_info_h5.dart';
import '../../utils/storage.dart';
import 'live_playback_recovery.dart';
import 'package:pilipala/services/playback_session.dart';

class LiveRoomController extends GetxController {
  bool pageAttached = true;
  StreamSubscription<bool>? _danmakuSubscription;
  final Map? routeArguments =
      Get.arguments is Map ? Map.of(Get.arguments) : null;
  String get sessionId => 'live-$roomId';

  void attachPlaybackSession() {
    pageAttached = true;
    PlaybackSession.instance.attach(PlaybackLease(
      id: sessionId,
      player: plPlayerController,
      isLive: true,
      title: () => roomInfoH5.value.roomInfo?.title ?? '直播',
      resume: () => Get.toNamed('/liveRoom',
          parameters: {'roomid': roomId.toString()}, arguments: routeArguments),
      release: releasePlaybackSession,
    ));
  }

  void releasePlaybackSession() {
    if (!pageAttached) {
      Get.delete<LiveRoomController>(tag: sessionId, force: true);
    }
  }

  String cover = '';
  late int roomId;
  dynamic liveItem;
  String heroTag = '';
  double volume = 0.0;
  // 静音状态
  RxBool volumeOff = false.obs;
  PlPlayerController plPlayerController = PlPlayerController(videoType: 'live');
  Rx<RoomInfoH5Model> roomInfoH5 = RoomInfoH5Model().obs;
  late bool enableCDN;
  late int currentQn;
  int? tempCurrentQn;
  List<Map<String, dynamic>> acceptQnList = [];
  RxString currentQnDesc = ''.obs;
  Box userInfoCache = GStrorage.userInfo;
  int userId = 0;
  PlSocket? plSocket;
  List<String> danmuHostList = [];
  String token = '';
  // 弹幕消息列表
  RxList<LiveMessageModel> messageList = <LiveMessageModel>[].obs;
  DanmakuController? danmakuController;
  // 输入控制器
  TextEditingController inputController = TextEditingController();
  // 加入直播间提示
  RxMap<String, String> joinRoomTip = {'userName': '', 'message': ''}.obs;
  // 直播间弹幕开关 默认打开
  RxBool danmakuSwitch = true.obs;
  String buvid = '';
  RxBool isPortrait = false.obs;
  final reconnectMessage = ''.obs;
  final canRetryPlayback = false.obs;
  Future? _sourceRequest;
  Timer? _playbackMonitor;
  StreamSubscription? _playbackErrors;
  bool _playbackClosed = false;
  bool _playbackFailed = false;
  Duration _lastPosition = Duration.zero;
  late final LivePlaybackRecovery _recovery = LivePlaybackRecovery(
    reconnect: () async {
      final result = await queryLiveInfo();
      if (result['ended'] == true) return LiveReconnectResult.ended;
      return result['status'] == true
          ? LiveReconnectResult.opened
          : LiveReconnectResult.failed;
    },
    onState: (message, retryable) {
      if (_playbackClosed || isClosed) return;
      reconnectMessage.value = message;
      canRetryPlayback.value = retryable;
    },
  );

  void retryPlayback() => _recovery.retry();

  void _monitorPlayback() {
    _playbackErrors?.cancel();
    _playbackFailed = false;
    _lastPosition = plPlayerController.position.value;
    _playbackErrors =
        plPlayerController.videoPlayerController?.stream.error.listen((_) {
      _playbackFailed = true;
    });
    _playbackMonitor ??= Timer.periodic(const Duration(seconds: 1), (_) {
      if (_playbackClosed ||
          isClosed ||
          _sourceRequest != null ||
          !PlaybackSession.instance.owns(sessionId)) return;
      final position = plPlayerController.position.value;
      final progressed = position > _lastPosition;
      _lastPosition = position;
      final status = plPlayerController.playerStatus.status.value;
      _recovery.observe(
        progressed: progressed,
        paused: status == PlayerStatus.paused &&
            !plPlayerController.isBuffering.value &&
            !_playbackFailed,
        failed: _playbackFailed ||
            status == PlayerStatus.completed ||
            plPlayerController.dataStatus.status.value == DataStatus.error,
      );
      if (progressed) _playbackFailed = false;
    });
  }

  void stopPlaybackRecovery() {
    _playbackClosed = true;
    _playbackMonitor?.cancel();
    _playbackMonitor = null;
    _playbackErrors?.cancel();
    _playbackErrors = null;
    _recovery.dispose();
  }

  @override
  void onInit() {
    super.onInit();
    currentQn = setting.get(SettingBoxKey.defaultLiveQa,
        defaultValue: LiveQuality.values.last.code);
    roomId = int.parse(Get.parameters['roomid']!);
    if (Get.arguments != null) {
      liveItem = Get.arguments['liveItem'];
      heroTag = Get.arguments['heroTag'] ?? '';
      if (liveItem != null) {
        cover = (liveItem.pic != null && liveItem.pic != '')
            ? liveItem.pic
            : (liveItem.cover != null && liveItem.cover != '')
                ? liveItem.cover
                : '';
      }
    }
    // CDN优化
    enableCDN = setting.get(SettingBoxKey.enableCDN, defaultValue: true);
    final userInfo = userInfoCache.get('userInfoCache');
    if (userInfo != null && userInfo.mid != null) {
      userId = userInfo.mid;
    }
    _initDanmaku();
    _danmakuSubscription = danmakuSwitch.listen((p0) {
      plPlayerController.isOpenDanmu.value = p0;
    });
  }

  Future<void> _initDanmaku() async {
    try {
      buvid = await Request.getBuvid();
      if (isClosed) return;
      final result = await liveDanmakuInfo();
      if (isClosed) return;
      if (result?['status'] == true) {
        await initSocket();
      } else {
        SmartDialog.showToast('弹幕暂不可用，不影响直播播放');
      }
    } catch (_) {
      if (!isClosed) SmartDialog.showToast('弹幕连接失败，不影响直播播放');
    }
  }

  static CodecItem? selectPlayableCodec(RoomInfoModel info) {
    CodecItem? fallback;
    for (final stream in info.playurlInfo?.playurl?.stream ?? <Streams>[]) {
      for (final format in stream.format ?? <FormatItem>[]) {
        for (final codec in format.codec ?? <CodecItem>[]) {
          if (codec.baseUrl?.isNotEmpty != true ||
              codec.urlInfo?.isNotEmpty != true) continue;
          if (codec.urlInfo!.first.host?.isNotEmpty != true) continue;
          fallback ??= codec;
          if (codec.codecName == 'avc') return codec;
        }
      }
    }
    return fallback;
  }

  static String qualityDescription(int qn) {
    for (final quality in LiveQuality.values) {
      if (quality.code == qn) return quality.description;
    }
    return '清晰度 $qn';
  }

  playerInit(source) async {
    if (isClosed || !PlaybackSession.instance.owns(sessionId)) return;
    await plPlayerController.setDataSource(
      DataSource(
        videoSource: source,
        audioSource: null,
        type: DataSourceType.network,
        httpHeaders: {
          'user-agent':
              'Mozilla/5.0 (Macintosh; Intel Mac OS X 13_3_1) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/16.4 Safari/605.1.15',
          'referer': HttpString.baseUrl
        },
      ),
      // 硬解
      enableHA: true,
      autoplay: true,
    );
    plPlayerController.isOpenDanmu.value = danmakuSwitch.value;
    if (plPlayerController.dataStatus.status.value == DataStatus.error) {
      throw StateError('live player initialization failed');
    }
    heartBeat();
  }

  Future queryLiveInfo() {
    if (_playbackClosed || isClosed)
      return Future.value({'status': false, 'msg': '直播间已关闭'});
    return _sourceRequest ??=
        _requestLiveInfo().whenComplete(() => _sourceRequest = null);
  }

  Future _requestLiveInfo() async {
    try {
      final res = await LiveHttp.liveRoomInfo(roomId: roomId, qn: currentQn);
      if (isClosed ||
          _playbackClosed ||
          !PlaybackSession.instance.owns(sessionId))
        return {'status': false, 'msg': '直播间已关闭'};
      if (res['status'] != true) return res;
      final info = res['data'] as RoomInfoModel;
      if (info.liveStatus != 1)
        return {'status': false, 'ended': true, 'msg': '主播暂未开播'};
      isPortrait.value = info.isPortrait ?? false;
      final item = selectPlayableCodec(info);
      if (item == null) return {'status': false, 'msg': '接口未提供可用直播地址，请重试'};
      currentQn = item.currentQn ?? currentQn;
      acceptQnList = (item.acceptQn ?? <int>[currentQn])
          .map((qn) =>
              <String, dynamic>{'code': qn, 'desc': qualityDescription(qn)})
          .toList();
      currentQnDesc.value = qualityDescription(currentQn);
      // 直播使用服务器签名地址，不做点播 CDN 替换。
      final address = item.urlInfo!.first;
      final url = '${address.host}${item.baseUrl}${address.extra ?? ""}';
      final uri = Uri.tryParse(url);
      if (uri == null ||
          !['http', 'https'].contains(uri.scheme) ||
          uri.host.isEmpty) {
        return {'status': false, 'msg': '直播地址格式异常，请重试'};
      }
      await playerInit(url);
      if (isClosed ||
          _playbackClosed ||
          !PlaybackSession.instance.owns(sessionId))
        return {'status': false, 'msg': '直播间已关闭'};
      _monitorPlayback();
      return res;
    } catch (_) {
      return {'status': false, 'msg': '直播地址解析或播放器初始化失败，请重试'};
    }
  }

  void setVolumn(value) {
    if (value == 0) {
      // 设置音量
      volumeOff.value = false;
    } else {
      // 取消音量
      volume = value;
      volumeOff.value = true;
    }
  }

  Future queryLiveInfoH5() async {
    var res = await LiveHttp.liveRoomInfoH5(roomId: roomId);
    if (res['status']) {
      roomInfoH5.value = res['data'];
    }
    return res;
  }

  // 修改画质
  void changeQn(int qn) async {
    if (_sourceRequest != null) return;
    tempCurrentQn = currentQn;
    if (currentQn == qn) {
      return;
    }
    currentQn = qn;
    currentQnDesc.value = qualityDescription(currentQn);
    await queryLiveInfo();
  }

  Future liveDanmakuInfo() async {
    var res = await LiveHttp.liveDanmakuInfo(roomId: roomId);
    if (res['status']) {
      danmuHostList = (res["data"]["host_list"] as List)
          .map<String>((e) => '${e["host"]}:${e['wss_port']}')
          .toList();
      token = res["data"]["token"];
      return res;
    }
  }

  // 建立socket
  Future<void> initSocket() async {
    final wsUrl = danmuHostList.isNotEmpty
        ? danmuHostList.first
        : "broadcastlv.chat.bilibili.com";
    plSocket = PlSocket(
      url: 'wss://$wsUrl/sub',
      heartTime: 30,
      onReadyCb: () {
        joinRoom();
      },
      onMessageCb: (message) {
        // Detached playback has no chat surface; do not accumulate unseen data.
        if (isClosed ||
            !pageAttached ||
            !PlaybackSession.instance.owns(sessionId)) return;
        final List<LiveMessageModel>? liveMsg =
            LiveUtils.decodeMessage(message);
        if (liveMsg != null && liveMsg.isNotEmpty) {
          if (liveMsg.first.type == LiveMessageType.online) {
            print('当前直播间人气：${liveMsg.first.data}');
          } else if (liveMsg.first.type == LiveMessageType.join ||
              liveMsg.first.type == LiveMessageType.follow) {
            // 每隔一秒依次liveMsg中的每一项赋给activeUserName

            int index = 0;
            Timer.periodic(const Duration(seconds: 2), (timer) {
              if (isClosed || !pageAttached) {
                timer.cancel();
                return;
              }
              if (index < liveMsg.length) {
                if (liveMsg[index].type == LiveMessageType.join ||
                    liveMsg[index].type == LiveMessageType.follow) {
                  joinRoomTip.value = {
                    'userName': liveMsg[index].userName,
                    'message': liveMsg[index].message!,
                  };
                }
                index++;
              } else {
                timer.cancel();
              }
            });

            return;
          }
          // 过滤出聊天消息
          var chatMessages =
              liveMsg.where((msg) => msg.type == LiveMessageType.chat).toList();

          // 添加到 messageList
          messageList.addAll(chatMessages);

          // 将 chatMessages 转换为 danmakuItems 列表
          List<DanmakuItem> danmakuItems = chatMessages.map<DanmakuItem>((e) {
            return DanmakuItem(
              e.message ?? '',
              color: Color.fromARGB(
                255,
                e.color.r,
                e.color.g,
                e.color.b,
              ),
            );
          }).toList();

          // 添加到 danmakuController
          if (danmakuSwitch.value) {
            danmakuController?.addItems(danmakuItems);
          }
        }
      },
      onErrorCb: (e) {
        print('error: $e');
      },
    );
    await plSocket?.connect();
  }

  void joinRoom() async {
    var joinData = LiveUtils.encodeData(
      json.encode({
        "uid": userId,
        "roomid": roomId,
        "protover": 3,
        "buvid": buvid,
        "platform": "web",
        "type": 2,
        "key": token,
      }),
      7,
    );
    plSocket?.sendMessage(joinData);
  }

  // 发送弹幕
  void sendMsg() async {
    final msg = inputController.text;
    if (msg.isEmpty) {
      return;
    }
    final res = await LiveHttp.sendDanmaku(
      roomId: roomId,
      msg: msg,
    );
    if (res['status']) {
      inputController.clear();
    } else {
      SmartDialog.showToast(res['msg']);
    }
  }

  // 历史记录
  Future<void> heartBeat() async {
    try {
      await LiveHttp.liveRoomEntry(roomId: roomId);
    } catch (_) {
      if (!isClosed) SmartDialog.showToast('直播历史同步失败，不影响播放');
    }
  }

  String encodeToBase64(String input) {
    List<int> bytes = utf8.encode(input);
    String base64Str = base64.encode(bytes);
    return base64Str;
  }

  @override
  void onClose() {
    _danmakuSubscription?.cancel();
    inputController.dispose();
    stopPlaybackRecovery();
    heartBeat();
    plSocket?.onClose();
    super.onClose();
  }
}
