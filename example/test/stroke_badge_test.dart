import 'dart:ui' as ui;

import 'package:dotdart_example/gen/lotties.g.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('when badges share artwork, it should keep one image until the last owner unmounts', (tester) async {
    final images = _BackdropImages();
    final progress = AnimationController(vsync: tester);
    addTearDown(progress.dispose);
    Widget badges(int count) => MediaQuery(
      data: const MediaQueryData(devicePixelRatio: 2),
      child: Row(
        textDirection: TextDirection.ltr,
        children: [for (var i = 0; i < count; i++) $Lotties.strokeBadge(width: 64, progress: progress)],
      ),
    );
    await tester.pumpWidget(badges(3));
    await tester.pumpAndSettle();
    for (final frame in [0.2, 0.5, 0.9, 0.1]) {
      progress.value = frame;
      await tester.pump();
    }
    await tester.pumpWidget(badges(1));
    await tester.pumpAndSettle();
    final retained = images.live.length;
    await tester.pumpWidget(badges(0));
    await tester.pumpAndSettle();

    expect((images.created, retained, images.live.length), (1, 1, 0));
  });

  testWidgets('when size changes every frame, it should wait until the size stabilizes to record again', (
    tester,
  ) async {
    final images = _BackdropImages();
    final progress = AnimationController(vsync: tester);
    addTearDown(progress.dispose);
    for (final width in [48.0, 56.0, 64.0]) {
      await tester.pumpWidget(
        MediaQuery(
          data: const MediaQueryData(devicePixelRatio: 2),
          child: Center(
            child: $Lotties.strokeBadge(width: width, progress: progress),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }
    final duringResize = images.created;
    progress.value = 0.5;
    await tester.pump();
    expect((duringResize, images.created, images.live.single.width), (1, 2, 128));
  });

  testWidgets('when a badge changes colors, it should render the new background before and after caching', (
    tester,
  ) async {
    final progress = AnimationController(vsync: tester);
    addTearDown(progress.dispose);
    final key = GlobalKey();
    Widget badge(Color color) => Center(
      child: RepaintBoundary(
        key: key,
        child: $Lotties.strokeBadge(
          width: 64,
          progress: progress,
          overrides: StrokeBadgeOverrides(badgeColor2: color),
        ),
      ),
    );
    Future<int> background() async {
      final boundary = tester.renderObject<RenderRepaintBoundary>(find.byKey(key));
      return (await tester.runAsync(() async {
        final image = await boundary.toImage();
        try {
          final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
          return data!.getUint32((16 * 64 + 32) * 4);
        } finally {
          image.dispose();
        }
      }))!;
    }

    await tester.pumpWidget(badge(const Color(0xffff0000)));
    await tester.pumpAndSettle();
    final red = await background();
    await tester.pumpWidget(badge(const Color(0xff00ff00)));
    await tester.pumpAndSettle();
    final changed = await background();
    progress.value = 0.7;
    await tester.pump();
    expect([red, changed, await background()], [0xff0000ff, 0x00ff00ff, 0x00ff00ff]);
  });

  testWidgets('when several colors fill the backdrop budget, it should draw the remaining badges as vectors', (
    tester,
  ) async {
    final images = _BackdropImages();
    final progress = AnimationController(vsync: tester);
    addTearDown(progress.dispose);
    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(devicePixelRatio: 4),
        child: Row(
          textDirection: TextDirection.ltr,
          children: [
            for (var i = 0; i < 5; i++)
              $Lotties.strokeBadge(
                width: 128,
                progress: progress,
                overrides: StrokeBadgeOverrides(badgeColor2: Color(0xff000000 + i)),
              ),
          ],
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(images.live.map((image) => image.width), [512, 512, 512, 512]);
  });

  for (final (scenario, size, clip, stopped) in [
    ('unclipped', 64.0, false, false),
    ('oversized', 300.0, true, false),
    ('fixed progress', 64.0, true, true),
  ]) {
    testWidgets('when a badge is $scenario, it should keep direct vector drawing', (tester) async {
      final images = _BackdropImages();
      final controller = AnimationController(vsync: tester);
      addTearDown(controller.dispose);
      await tester.pumpWidget(
        MediaQuery(
          data: const MediaQueryData(devicePixelRatio: 2),
          child: Center(
            child: $Lotties.strokeBadge(
              width: size,
              clip: clip,
              progress: stopped ? const AlwaysStoppedAnimation(0.5) : controller,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(images.created, 0);
    });
  }
}

class _BackdropImages {
  _BackdropImages() {
    final create = ui.Image.onCreate;
    final dispose = ui.Image.onDispose;
    ui.Image.onCreate = (image) {
      create?.call(image);
      live.add(image);
      created++;
    };
    ui.Image.onDispose = (image) {
      dispose?.call(image);
      live.remove(image);
    };
    addTearDown(() {
      ui.Image.onCreate = create;
      ui.Image.onDispose = dispose;
    });
  }

  final live = <ui.Image>{};
  int created = 0;
}
