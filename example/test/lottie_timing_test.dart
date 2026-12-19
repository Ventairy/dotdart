import 'dart:ui' as ui;

import 'package:dotdart_example/gen/lotties.g.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  for (final preference in [
    (name: 'Reduce Motion alone', reduceMotion: true, disableAnimations: false),
    (name: 'disabled animations alone', reduceMotion: false, disableAnimations: true),
    (name: 'both preferences', reduceMotion: true, disableAnimations: true),
    (name: 'neither preference', reduceMotion: false, disableAnimations: false),
  ]) {
    testWidgets('when ${preference.name} is enabled, it should choose automatic playback accordingly', (tester) async {
      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: MediaQuery(
            data: MediaQueryData(
              reduceMotion: preference.reduceMotion,
              disableAnimations: preference.disableAnimations,
            ),
            child: $Lotties.pulse(width: 96, playback: LottiePlayback.loop),
          ),
        ),
      );

      expect(tester.hasRunningAnimations, !(preference.reduceMotion || preference.disableAnimations));

      await tester.pumpWidget(const SizedBox.shrink());
    });
  }

  testWidgets('when Reduce Motion changes, it should stop and resume the existing animation', (tester) async {
    final media = ValueNotifier(const MediaQueryData());
    addTearDown(media.dispose);
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: ValueListenableBuilder(
          valueListenable: media,
          child: $Lotties.pulse(width: 96, playback: LottiePlayback.loop),
          builder: (context, data, child) => MediaQuery(data: data, child: child!),
        ),
      ),
    );
    final playback = [tester.hasRunningAnimations];
    media.value = const MediaQueryData(reduceMotion: true);
    await tester.pump();
    playback.add(tester.hasRunningAnimations);
    media.value = const MediaQueryData();
    await tester.pump();
    playback.add(tester.hasRunningAnimations);

    expect(playback, [true, false, true]);

    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('when motion preferences are explicitly ignored, it should continue automatic playback', (tester) async {
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: MediaQuery(
          data: const MediaQueryData(reduceMotion: true, disableAnimations: true),
          child: $Lotties.pulse(width: 96, playback: LottiePlayback.loop, respectDisableAnimations: false),
        ),
      ),
    );

    expect(tester.hasRunningAnimations, isTrue);

    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('when a generated Lottie has an initial delay, it should wait before autoplay starts', (tester) async {
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: $Lotties.pulse(
          width: 96,
          delay: const Duration(milliseconds: 100),
        ),
      ),
    );

    expect(tester.hasRunningAnimations, isFalse);

    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('when a generated Lottie initial delay expires, it should start autoplay', (tester) async {
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: $Lotties.pulse(
          width: 96,
          delay: const Duration(milliseconds: 100),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));

    expect(tester.hasRunningAnimations, isTrue);

    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('when a generated Lottie uses the default playback, it should stop after one play', (tester) async {
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: $Lotties.pulse(
          width: 96,
          duration: const Duration(milliseconds: 100),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 150));

    expect(tester.hasRunningAnimations, isFalse);
  });

  testWidgets('when a generated Lottie uses loop playback, it should keep playing', (tester) async {
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: $Lotties.pulse(
          width: 96,
          duration: const Duration(milliseconds: 100),
          playback: LottiePlayback.loop,
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 150));

    expect(tester.hasRunningAnimations, isTrue);

    await tester.pumpWidget(const SizedBox.shrink());
  });
  for (final playback in LottiePlayback.values) {
    testWidgets('when switching clocks during ${playback.name}, it should resume from the last painted frame', (
      tester,
    ) async {
      final external = AnimationController(vsync: tester, value: 0.8);
      addTearDown(external.dispose);
      final artwork = _TimingArtwork(tester, playback: playback);
      await artwork.show();
      await tester.pump(const Duration(milliseconds: 400));
      final automatic = await artwork.blue();
      await artwork.show(progress: external);
      final controlled = await artwork.blue();
      external.value = 0.95; // Never painted.
      await artwork.show();
      final resumed = await artwork.blue();
      await tester.pump(const Duration(milliseconds: 100));
      final advancing = await artwork.blue();
      await tester.pump(const Duration(milliseconds: 150));
      final afterEnd = await artwork.blue();
      await artwork.show(progress: kAlwaysCompleteAnimation);
      await artwork.show();
      final running = tester.hasRunningAnimations;
      await tester.pumpWidget(const SizedBox.shrink());

      // The solid fill turns from red to blue across the first 20 of 21 frames.
      expect(
        [automatic, controlled, resumed, advancing, afterEnd, running],
        [
          closeTo(107, 1),
          closeTo(214, 1),
          controlled,
          closeTo(241, 1),
          if (playback == LottiePlayback.once) 255 else closeTo(13, 1),
          playback == LottiePlayback.loop,
        ],
      );
    });
  }

  for (final initial in [true, false]) {
    testWidgets('when control starts ${initial ? "at mount" : "during a delay"}, it should skip the delay on handoff', (
      tester,
    ) async {
      final artwork = _TimingArtwork(tester, delay: const Duration(milliseconds: 500));
      if (!initial) {
        await artwork.show();
        await tester.pump(const Duration(milliseconds: 250));
      }
      await artwork.show(progress: kAlwaysDismissedAnimation);
      await artwork.show();
      await tester.pump(const Duration(milliseconds: 100));
      final first = await artwork.blue();
      await tester.pump(const Duration(milliseconds: 500));
      expect([first, await artwork.blue()], [closeTo(27, 1), closeTo(161, 1)]);
    });
  }

  for (final background in [true, false]) {
    testWidgets(
      'when handing off during ${background ? "backgrounding" : "reduced motion"}, it should wait at the visible frame',
      (tester) async {
        final artwork = _TimingArtwork(tester);
        await artwork.show(progress: const AlwaysStoppedAnimation(0.5));
        if (background) {
          tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
          addTearDown(() => tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed));
        }
        await artwork.show(reduceMotion: !background);
        await tester.pump(const Duration(milliseconds: 200));
        final held = await artwork.blue();
        if (background) tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
        await artwork.show();
        await tester.pump(const Duration(milliseconds: 200));
        expect([held, await artwork.blue()], [closeTo(134, 1), closeTo(187, 1)]);
      },
    );
  }
}

class _TimingArtwork {
  _TimingArtwork(this.tester, {this.playback = LottiePlayback.once, this.delay = Duration.zero});

  final WidgetTester tester;
  final LottiePlayback playback;
  final Duration delay;
  final key = GlobalKey();

  Future<void> show({Animation<double>? progress, bool reduceMotion = false}) => tester.pumpWidget(
    MediaQuery(
      data: MediaQueryData(reduceMotion: reduceMotion),
      child: Center(
        child: RepaintBoundary(
          key: key,
          child: $Lotties.colorFills(
            width: 60,
            progress: progress,
            playback: playback,
            duration: const Duration(seconds: 1),
            delay: delay,
          ),
        ),
      ),
    ),
  );

  Future<int> blue() async {
    final boundary = tester.renderObject<RenderRepaintBoundary>(find.byKey(key));
    final result = await tester.runAsync(() async {
      final image = await boundary.toImage();
      try {
        final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
        return data!.getUint8((10 * 60 + 10) * 4 + 2);
      } finally {
        image.dispose();
      }
    });
    return result!;
  }
}
