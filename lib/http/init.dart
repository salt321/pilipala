// ignore_for_file: avoid_print
import 'dart:async';
import 'dart:convert';
import 'dart:developer';
import 'dart:io';
import 'dart:math' show Random;
import 'package:cookie_jar/cookie_jar.dart';
import 'package:dio/dio.dart';
import 'package:dio/io.dart';
import 'package:dio_cookie_manager/dio_cookie_manager.dart';
// import 'package:dio_http2_adapter/dio_http2_adapter.dart';
import 'package:hive/hive.dart';
import 'package:pilipala/utils/id_utils.dart';
import '../utils/storage.dart';
import '../utils/utils.dart';
import 'api.dart';
import 'constants.dart';
import 'interceptor.dart';
import 'black.dart';
import 'load_failure.dart';
import '../utils/load_diagnostics.dart';
import '../utils/blacklist_filter.dart';

class Request {
  static final Request _instance = Request._internal();
  static late CookieManager cookieManager;
  static late final Dio dio;
  factory Request() => _instance;
  Box setting = GStrorage.setting;
  static Box localCache = GStrorage.localCache;
  late bool enableSystemProxy;
  late String systemProxyHost;
  late String systemProxyPort;
  static final RegExp spmPrefixExp =
      RegExp(r'<meta name="spm_prefix" content="([^"]+?)">');
  static String? buvid;

  /// 设置cookie
  static Future<void> setCookie({bool warmUp = true}) async {
    Box userInfoCache = GStrorage.userInfo;
    Box setting = GStrorage.setting;
    final String cookiePath = await Utils.getCookiePath();
    final PersistCookieJar cookieJar = PersistCookieJar(
      ignoreExpires: true,
      storage: FileStorage(cookiePath),
    );
    cookieManager = CookieManager(cookieJar);
    dio.interceptors.add(cookieManager);
    final List<Cookie> cookie = await cookieManager.cookieJar
        .loadForRequest(Uri.parse(HttpString.baseUrl));
    final userInfo = userInfoCache.get('userInfoCache');
    setOptionsHeaders(userInfo, userInfo != null && userInfo.mid != null);
    String baseUrlType = 'default';
    if (setting.get(SettingBoxKey.enableGATMode, defaultValue: false)) {
      baseUrlType = 'bangumi';
    }
    setBaseUrl(type: baseUrlType);

    final String cookieString = cookie
        .map((Cookie cookie) => '${cookie.name}=${cookie.value}')
        .join('; ');

    dio.options.headers['cookie'] = cookieString;
    if (warmUp) await warmUpSession();
  }

  /// Optional network work must not gate the first frame or restore stale headers.
  static Future<void> warmUpSession() async {
    final users = GStrorage.userInfo;
    final mid = users.get('userInfoCache')?.mid;
    if (mid != null) {
      try {
        final cookies = await cookieManager.cookieJar
            .loadForRequest(Uri.parse(HttpString.tUrl));
        if (cookies.isEmpty && users.get('userInfoCache')?.mid == mid) {
          await Request().get(HttpString.tUrl);
        }
      } catch (error) {
        log('Session cookie warm-up failed: ${error.runtimeType}');
      }
    }
    try {
      if (users.isOpen && users.get('userInfoCache')?.mid == mid) {
        await buvidActivate();
      }
    } catch (error) {
      log('Device warm-up failed: ${error.runtimeType}');
    }
  }

  // 从cookie中获取 csrf token
  static Future<String> getCsrf() async {
    List<Cookie> cookies = await cookieManager.cookieJar
        .loadForRequest(Uri.parse(HttpString.apiBaseUrl));
    String token = '';
    if (cookies.where((e) => e.name == 'bili_jct').isNotEmpty) {
      token = cookies.firstWhere((e) => e.name == 'bili_jct').value;
    }
    return token;
  }

  static Future<String> getBuvid() async {
    if (buvid != null) {
      return buvid!;
    }

    final List<Cookie> cookies = await cookieManager.cookieJar
        .loadForRequest(Uri.parse(HttpString.baseUrl));
    buvid = cookies.firstWhere((cookie) => cookie.name == 'buvid3').value;
    if (buvid == null) {
      try {
        var result = await Request().get(
          "${HttpString.apiBaseUrl}/x/frontend/finger/spi",
        );
        buvid = result["data"]["b_3"].toString();
      } catch (e) {
        // 处理请求错误
        buvid = '';
        print("Error fetching buvid: $e");
      }
    }

    return buvid!;
  }

  static setOptionsHeaders(userInfo, bool status) {
    if (status) {
      dio.options.headers['x-bili-mid'] = userInfo.mid.toString();
      dio.options.headers['x-bili-aurora-eid'] =
          IdUtils.genAuroraEid(userInfo.mid);
    }
    dio.options.headers['env'] = 'prod';
    dio.options.headers['app-key'] = 'android64';
    dio.options.headers['x-bili-aurora-zone'] = 'sh001';
    dio.options.headers['referer'] = 'https://www.bilibili.com/';
  }

  static Future buvidActivate() async {
    var html = await Request().get(Api.dynamicSpmPrefix);
    String spmPrefix = spmPrefixExp.firstMatch(html.data)!.group(1)!;
    Random rand = Random();
    String randPngEnd = base64.encode(
        List<int>.generate(32, (_) => rand.nextInt(256)) +
            List<int>.filled(4, 0) +
            [73, 69, 78, 68] +
            List<int>.generate(4, (_) => rand.nextInt(256)));

    String jsonData = json.encode({
      '3064': 1,
      '39c8': '$spmPrefix.fp.risk',
      '3c43': {
        'adca': 'Linux',
        'bfe9': randPngEnd.substring(randPngEnd.length - 50),
      },
    });

    await Request().post(Api.activateBuvidApi,
        data: {'payload': jsonData},
        options: Options(contentType: 'application/json'));
  }

  /*
   * config it and create
   */
  Request._internal() {
    //BaseOptions、Options、RequestOptions 都可以配置参数，优先级别依次递增，且可以根据优先级别覆盖参数
    BaseOptions options = BaseOptions(
      //请求基地址,可以包含子路径
      baseUrl: HttpString.apiBaseUrl,
      //连接服务器超时时间，单位是毫秒.
      connectTimeout: const Duration(milliseconds: 12000),
      //响应流上前后两次接受到数据的间隔，单位为毫秒。
      receiveTimeout: const Duration(milliseconds: 12000),
      //Http请求头.
      headers: {},
    );

    enableSystemProxy = setting.get(SettingBoxKey.enableSystemProxy,
        defaultValue: false) as bool;
    systemProxyHost =
        localCache.get(LocalCacheKey.systemProxyHost, defaultValue: '');
    systemProxyPort =
        localCache.get(LocalCacheKey.systemProxyPort, defaultValue: '');

    dio = Dio(options);

    /// fix 第三方登录 302重定向 跟iOS代理问题冲突
    // ..httpClientAdapter = Http2Adapter(
    //   ConnectionManager(
    //     idleTimeout: const Duration(milliseconds: 10000),
    //     onClientCreate: (_, ClientSetting config) =>
    //         config.onBadCertificate = (_) => true,
    //   ),
    // );

    /// 设置代理
    if (enableSystemProxy) {
      dio.httpClientAdapter = IOHttpClientAdapter(
        createHttpClient: () {
          final HttpClient client = HttpClient();
          // Config the client.
          client.findProxy = (Uri uri) {
            // return 'PROXY host:port';
            return 'PROXY $systemProxyHost:$systemProxyPort';
          };
          client.badCertificateCallback =
              (X509Certificate cert, String host, int port) => true;
          return client;
        },
      );
    }

    //添加拦截器
    dio.interceptors.add(ApiInterceptor(dio: dio));

    // 日志拦截器 输出请求、响应内容
    dio.interceptors.add(LogInterceptor(
      request: false,
      requestHeader: false,
      responseHeader: false,
    ));

    dio.transformer = BackgroundTransformer();
    dio.options.validateStatus = (int? status) {
      return status! >= 200 && status < 300 ||
          HttpString.validateStatusCodes.contains(status);
    };
  }

  /*
   * get请求
   */
  get(url, {data, options, cancelToken, extra}) async {
    final path = Uri.parse(url.toString()).path;
    final operation = <String, DiagnosticOperation>{
      Api.replyList: DiagnosticOperation.comments,
      Api.userFavFolder: DiagnosticOperation.favoriteFolders,
      Api.userFavFolderDetail: DiagnosticOperation.favoriteVideos,
      Uri.parse(Api.liveList).path: DiagnosticOperation.liveList,
      Uri.parse(Api.liveRoomInfo).path: DiagnosticOperation.liveRoom,
      Uri.parse(Api.liveRoomInfoH5).path: DiagnosticOperation.liveRoom,
      Uri.parse(Api.getFollowingLive).path: DiagnosticOperation.followedLive,
      '/room/v3/area/getRoomList': DiagnosticOperation.liveList,
    }[path];
    final classifyFailure = operation != null;
    final filterContent = {
      Api.recommendListWeb,
      Uri.parse(Api.recommendListApp).path,
      Api.hotList,
      Api.relatedList,
      Api.getRankApi,
      Api.searchByType,
      Api.followDynamic,
      Api.memberDynamic,
      Api.memberDynamicSearch,
      Api.memberArchive,
      Api.userFavFolderDetail,
      Api.seeYouLater,
    }.contains(path);
    final accountId = filterContent ? BlackHttp.account : 0;
    if (filterContent && !await BlackHttp.prepareContentFilter()) {
      return Response(
          requestOptions: RequestOptions(path: url.toString()),
          data: {'code': -1, 'message': '黑名单同步失败，请检查登录或网络后刷新'});
    }
    if (filterContent && BlackHttp.account != accountId) {
      return Response(
          requestOptions: RequestOptions(path: url.toString()),
          data: {'code': -1, 'message': '账号已切换，请刷新内容'});
    }
    Response response;
    final Options options = Options();
    ResponseType resType = ResponseType.json;
    if (extra != null) {
      resType = extra!['resType'] ?? ResponseType.json;
      if (extra['ua'] != null) {
        options.headers = {'user-agent': headerUa(type: extra['ua'])};
      }
    }
    options.responseType = resType;

    try {
      response = await dio.get(
        url,
        queryParameters: data,
        options: options,
        cancelToken: cancelToken,
      );
      if (filterContent) {
        if (BlackHttp.account != accountId) {
          return Response(
              requestOptions: response.requestOptions,
              data: {'code': -1, 'message': '账号已切换，请刷新内容'});
        }
        response.data =
            BlacklistFilter.filter(response.data, BlackHttp.blockedIds);
      }
      if (classifyFailure &&
          response.data is Map &&
          response.data['code'] != 0) {
        final failure = LoadFailure.fromApi(response.data['code'],
            comments: path == Api.replyList);
        LoadDiagnostics.record(
            operation: operation,
            kind: failure.kind,
            apiCode: int.tryParse(response.data['code']?.toString() ?? ''),
            httpStatus: response.statusCode);
        response.data = {
          ...response.data as Map,
          'message': failure.message,
          'failure_kind': failure.kind
        };
      }
      return response;
    } on DioException catch (e) {
      if (classifyFailure) {
        final failure = LoadFailure.fromDio(e);
        LoadDiagnostics.record(
            operation: operation,
            kind: failure.kind,
            httpStatus: e.response?.statusCode);
        return Response(
            requestOptions: RequestOptions(),
            statusCode: e.response?.statusCode,
            data: {
              'message': failure.message,
              'failure_kind': failure.kind,
              'http_status': e.response?.statusCode
            });
      }
      Response errResponse = Response(
        data: {
          'message': await ApiInterceptor.dioError(e)
        }, // 将自定义 Map 数据赋值给 Response 的 data 属性
        statusCode: 200,
        requestOptions: RequestOptions(),
      );
      return errResponse;
    }
  }

  /*
   * post请求
   */
  post(url, {data, queryParameters, options, cancelToken, extra}) async {
    // print('post-data: $data');
    Response response;
    try {
      response = await dio.post(
        url,
        data: data,
        queryParameters: queryParameters,
        options:
            options ?? Options(contentType: Headers.formUrlEncodedContentType),
        cancelToken: cancelToken,
      );
      // print('post success: ${response.data}');
      return response;
    } on DioException catch (e) {
      Response errResponse = Response(
        data: {
          'message': await ApiInterceptor.dioError(e)
        }, // 将自定义 Map 数据赋值给 Response 的 data 属性
        statusCode: 200,
        requestOptions: RequestOptions(),
      );
      return errResponse;
    }
  }

  /*
   * 下载文件
   */
  downloadFile(urlPath, savePath) async {
    Response response;
    try {
      response = await dio.download(urlPath, savePath,
          onReceiveProgress: (int count, int total) {
        //进度
        // print("$count $total");
      });
      print('downloadFile success: ${response.data}');

      return response.data;
    } on DioException catch (e) {
      print('downloadFile error: $e');
      return Future.error(ApiInterceptor.dioError(e));
    }
  }

  /*
   * 取消请求
   *
   * 同一个cancel token 可以用于多个请求，当一个cancel token取消时，所有使用该cancel token的请求都会被取消。
   * 所以参数可选
   */
  void cancelRequests(CancelToken token) {
    token.cancel("cancelled");
  }

  String headerUa({type = 'mob'}) {
    String headerUa = '';
    if (type == 'mob') {
      if (Platform.isIOS) {
        headerUa =
            'Mozilla/5.0 (iPhone; CPU iPhone OS 14_5 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/14.1 Mobile/15E148 Safari/604.1';
      } else {
        headerUa =
            'Mozilla/5.0 (Linux; Android 14; Pixel 8) AppleWebKit/537.36 '
            '(KHTML, like Gecko) Chrome/138.0.0.0 Mobile Safari/537.36';
      }
    } else {
      headerUa = 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 '
          '(KHTML, like Gecko) Chrome/138.0.0.0 Safari/537.36';
    }
    return headerUa;
  }

  static setBaseUrl({String type = 'default'}) {
    switch (type) {
      case 'default':
        dio.options.baseUrl = HttpString.apiBaseUrl;
        break;
      case 'bangumi':
        dio.options.baseUrl = HttpString.bangumiBaseUrl;
        break;
      default:
        dio.options.baseUrl = HttpString.apiBaseUrl;
    }
  }
}
