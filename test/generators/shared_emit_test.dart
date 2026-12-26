import 'package:dotdart/src/generators/shared_emit.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('SharedEmitter', () {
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
