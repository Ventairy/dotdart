import 'package:dotdart/src/generators/shared_emit.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('SharedEmitter', () {
    test('when emitting Lottie motion policy, it should respect either platform motion preference', () {
      final code = SharedEmitter.lottieAnimationStateMixin();

      expect(
        code,
        contains(
          'lottieRespectDisableAnimations &&\n'
          '        ((MediaQuery.maybeDisableAnimationsOf(context) ?? false) ||\n'
          '            (MediaQuery.maybeReduceMotionOf(context) ?? false))',
        ),
      );
    });

    test('when applying full opacity, it should reuse the original color', () {
      final code = SharedEmitter.applyOpacityFunction();

      expect(
        code,
        contains('if (opacity == 1) return color;'),
      );
    });

    test(
      'when emitting Lottie lifecycle code, it should delay once and apply the playback duration',
      () {
        final code = SharedEmitter.lottieAnimationStateMixin();

        expect(
          code,
          allOf([
            contains('Timer? _delayTimer;'),
            contains('bool _hasCompletedInitialDelay = false;'),
            contains("ArgumentError.value(lottieDelay, 'delay', 'must not be negative')"),
            contains("ArgumentError.value(lottieDuration, 'duration', 'must be greater than zero')"),
            contains(
              'final duration = lottieDuration ?? lottieNativeDuration;',
            ),
            contains('controller.duration = duration;'),
            contains('_delayTimer = Timer(lottieDelay, () {'),
            contains('_hasCompletedInitialDelay = true;'),
            contains('_delayTimer?.cancel();'),
          ]),
        );
      },
    );

    test(
      'when emitting Lottie playback code, it should handle once and loop modes exhaustively',
      () {
        final code = SharedEmitter.lottieAnimationStateMixin();

        expect(
          code,
          allOf(
            contains('switch (lottiePlayback) {'),
            contains('case LottiePlayback.once:'),
            contains('if (!controller.isCompleted) controller.forward();'),
            contains('case LottiePlayback.loop:'),
            contains('controller.repeat();'),
            isNot(contains('unawaited(controller.')),
          ),
        );
      },
    );

    test('when emitting thumbhash painting code, it should reuse compiled pixels and one paint', () {
      final code = SharedEmitter.thumbhashCode();

      expect(
        code,
        allOf(
          contains('final Paint _paint = Paint();'),
          contains('final List<Color> pixels;'),
          contains('_paint..color = color'),
          isNot(contains('_DotdartThumbhashDecoder')),
          isNot(contains('Paint()..color = dominantColor')),
        ),
      );
    });
  });
}
