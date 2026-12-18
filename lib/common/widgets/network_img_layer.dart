import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:hive/hive.dart';
import 'package:pilipala/utils/extension.dart';
import 'package:pilipala/utils/global_data_cache.dart';
import '../../utils/storage.dart';
import '../constants.dart';

Box<dynamic> setting = GStrorage.setting;

/// Feed-only loading hint. Image's ScrollAwareImageProvider still serves
/// cached entries immediately and retries uncached ones after deceleration.
class FeedScrollPhysics extends ScrollPhysics {
  const FeedScrollPhysics({super.parent});

  @override
  FeedScrollPhysics applyTo(ScrollPhysics? ancestor) =>
      FeedScrollPhysics(parent: buildParent(ancestor));

  @override
  bool recommendDeferredLoading(
      double velocity, ScrollMetrics metrics, BuildContext context) {
    final viewport = metrics.viewportDimension;
    return (viewport > 0 && velocity.abs() > viewport * 2) ||
        super.recommendDeferredLoading(velocity, metrics, context);
  }
}

class NetworkImgLayer extends StatelessWidget {
  const NetworkImgLayer({
    super.key,
    this.src,
    required this.width,
    required this.height,
    this.type,
    this.fadeOutDuration,
    this.fadeInDuration,
    // 图片质量 默认1%
    this.quality,
    this.origAspectRatio,
  });

  final String? src;
  final double width;
  final double height;
  final String? type;
  final Duration? fadeOutDuration;
  final Duration? fadeInDuration;
  final int? quality;
  final double? origAspectRatio;

  static String _imageUrl(String src, {String? type, int? quality}) {
    final normalizedUrl = src.startsWith('//') ? 'https:$src' : src;
    // 头像不再强制转成低质量 WebP。低质量 CDN 转码与低质量缩放叠加时，
    // 部分设备会显示白块或混色；原图仍会通过 memCacheWidth/Height 降采样。
    return type == 'avatar' || normalizedUrl.contains('@')
        ? normalizedUrl
        : '$normalizedUrl@${quality ?? GlobalDataCache().imgQuality}q.webp';
  }

  // Round up so small layout changes reuse a decoded image. Only the
  // thumbnail is bounded; the gallery continues to request the original.
  static int _decodeExtent(int pixels, int limit) =>
      (((pixels + 31) ~/ 32) * 32).clamp(32, limit).toInt();

  // The grid preloader and the visible cover must resolve the same key.
  static ImageProvider coverProvider(String src, int pixelHeight) =>
      ResizeImage(
        CachedNetworkImageProvider(_imageUrl(src)),
        width: 2 * _decodeExtent(pixelHeight, 720),
        height: _decodeExtent(pixelHeight, 720),
        policy: ResizeImagePolicy.fit,
      );

  Widget _feedImage(BuildContext context) {
    final scale = MediaQuery.devicePixelRatioOf(context);
    final h = (height * scale).round();
    final isCover = type == null &&
        quality == null &&
        origAspectRatio == null &&
        (width / height - StyleString.aspectRatio).abs() < 0.001;
    final ImageProvider provider;
    if (isCover) {
      provider = coverProvider(src!, h);
    } else {
      final w = _decodeExtent((width * scale).round(), 1024);
      final targetH = _decodeExtent(h, 1280);
      final ratio = origAspectRatio;
      // Leave room for BoxFit.cover to crop, but bound extreme panoramas.
      final known = ratio != null && ratio.isFinite && ratio > 0;
      provider = ResizeImage(
        CachedNetworkImageProvider(
            _imageUrl(src!, type: type, quality: quality)),
        width: known ? (targetH * ratio).clamp(w, w * 2).ceil() : w,
        height:
            known ? (w / ratio).clamp(targetH, targetH * 2).ceil() : targetH,
        policy: ResizeImagePolicy.fit,
      );
    }
    final color = Theme.of(context).colorScheme.onInverseSurface;
    return ClipRRect(
      borderRadius: type == 'avatar'
          ? BorderRadius.circular(50)
          : const BorderRadius.all(StyleString.imgRadius),
      child: SizedBox(
        width: width,
        height: height,
        child: Image(
          image: provider,
          fit: BoxFit.cover,
          filterQuality:
              type == 'avatar' ? FilterQuality.medium : FilterQuality.low,
          frameBuilder: (_, child, frame, sync) =>
              frame == null ? ColoredBox(color: color) : child,
          errorBuilder: (context, error, stack) => placeholder(context),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (src == '' || src == null) {
      return placeholder(context);
    }
    if (type != 'emote' &&
        fadeInDuration == null &&
        fadeOutDuration == null &&
        width.isFinite &&
        height.isFinite &&
        width > 0 &&
        height > 0 &&
        Scrollable.maybeOf(context, axis: Axis.vertical)?.position.physics
            is FeedScrollPhysics) {
      return _feedImage(context);
    }
    final imageUrl = _imageUrl(src!, type: type, quality: quality);
    int? memCacheWidth, memCacheHeight;
    double aspectRatio = (width / height).toDouble();

    void setMemCacheSizes() {
      if (aspectRatio > 1) {
        memCacheHeight = height.cacheSize(context);
      } else if (aspectRatio < 1) {
        memCacheWidth = width.cacheSize(context);
      } else {
        if (origAspectRatio != null && origAspectRatio! > 1) {
          memCacheWidth = width.cacheSize(context);
        } else if (origAspectRatio != null && origAspectRatio! < 1) {
          memCacheHeight = height.cacheSize(context);
        } else {
          memCacheWidth = width.cacheSize(context);
          memCacheHeight = height.cacheSize(context);
        }
      }
    }

    setMemCacheSizes();

    if (memCacheWidth == null && memCacheHeight == null) {
      memCacheWidth = width.toInt();
    }

    return src != '' && src != null
        ? ClipRRect(
            clipBehavior: Clip.antiAlias,
            borderRadius: BorderRadius.circular(
              type == 'avatar'
                  ? 50
                  : type == 'emote'
                      ? 0
                      : StyleString.imgRadius.x,
            ),
            child: CachedNetworkImage(
              imageUrl: imageUrl,
              width: width,
              height: height,
              memCacheWidth: memCacheWidth,
              memCacheHeight: memCacheHeight,
              fit: BoxFit.cover,
              fadeOutDuration:
                  fadeOutDuration ?? const Duration(milliseconds: 120),
              fadeInDuration:
                  fadeInDuration ?? const Duration(milliseconds: 120),
              filterQuality:
                  type == 'avatar' ? FilterQuality.medium : FilterQuality.low,
              errorWidget: (BuildContext context, String url, Object error) =>
                  placeholder(context),
              placeholder: (BuildContext context, String url) =>
                  placeholder(context),
            ),
          )
        : placeholder(context);
  }

  Widget placeholder(BuildContext context) {
    return Container(
      width: width,
      height: height,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: Theme.of(context)
            .colorScheme
            .onInverseSurface
            .withValues(alpha: 0.4),
        borderRadius: BorderRadius.circular(type == 'avatar'
            ? 50
            : type == 'emote'
                ? 0
                : StyleString.imgRadius.x),
      ),
      child: type == 'bg'
          ? const SizedBox()
          : Center(
              child: Image.asset(
                type == 'avatar'
                    ? 'assets/images/noface.jpeg'
                    : 'assets/images/loading.png',
                width: width,
                height: height,
                fit: BoxFit.cover,
                cacheWidth: width.cacheSize(context),
                cacheHeight: height.cacheSize(context),
              ),
            ),
    );
  }
}
