import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pilipala/common/widgets/network_img_layer.dart';

void main() {
  const src = 'https://example.invalid/cover@10q.webp';

  testWidgets('快速滑动双向延迟加载，减速和停止时恢复', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: SizedBox()));
    final context = tester.element(find.byType(SizedBox).last);
    const physics = FeedScrollPhysics();
    final metrics = FixedScrollMetrics(
      minScrollExtent: 0,
      maxScrollExtent: 2000,
      pixels: 300,
      viewportDimension: 300,
      axisDirection: AxisDirection.down,
      devicePixelRatio: 1,
    );
    for (final velocity in [-700.0, 700.0, 250.0, 0.0]) {
      expect(physics.recommendDeferredLoading(velocity, metrics, context),
          velocity.abs() > 600);
    }
  });

  testWidgets('列表封面复用预加载键，长图限制解码尺寸并保持比例', (tester) async {
    final cover = NetworkImgLayer.coverProvider(src, 100);
    const tall = ResizeImage(CachedNetworkImageProvider(src),
        width: 128, height: 256, policy: ResizeImagePolicy.fit);
    final cache = PaintingBinding.instance.imageCache;
    for (final provider in [cover, tall]) {
      final key = await provider.obtainKey(ImageConfiguration.empty);
      final image =
          await tester.runAsync(() => createTestImage(width: 4, height: 4));
      cache.putIfAbsent(
          key,
          () => OneFrameImageStreamCompleter(
              Future.value(ImageInfo(image: image!))));
      addTearDown(() => cache.evict(key));
    }
    await tester.pumpWidget(MaterialApp(
      home: MediaQuery(
        data: const MediaQueryData(devicePixelRatio: 1),
        child: ListView(
          physics:
              const FeedScrollPhysics(parent: AlwaysScrollableScrollPhysics()),
          children: const [
            NetworkImgLayer(src: src, width: 160, height: 100),
            NetworkImgLayer(
                src: src, width: 100, height: 100, origAspectRatio: .01),
          ],
        ),
      ),
    ));
    await tester.pump();
    final images = tester.widgetList<Image>(find.byType(Image)).toList();
    const config = ImageConfiguration.empty;
    final coverKey = await cover.obtainKey(config);
    expect(await images.first.image.obtainKey(config), coverKey);
    expect(await images.last.image.obtainKey(config),
        await tall.obtainKey(config));
    expect(
        tester
            .widgetList<RawImage>(find.byType(RawImage))
            .where((image) => image.image != null),
        hasLength(2));
    expect(await NetworkImgLayer.coverProvider(src, 101).obtainKey(config),
        coverKey);
    expect(await NetworkImgLayer.coverProvider(src, 129).obtainKey(config),
        isNot(coverKey));
    expect(await NetworkImgLayer.coverProvider(src, 5000).obtainKey(config),
        await NetworkImgLayer.coverProvider(src, 720).obtainKey(config));
  });
}
