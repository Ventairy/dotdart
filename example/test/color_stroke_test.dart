import 'dart:ui' as ui;

import 'package:dotdart_example/gen/lotties.g.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  for (final (progress, color, tail) in [
    (0.0, [255, 0, 0], [255, 0, 0]),
    (15 / 31, [128, 0, 128], [255, 255, 255]),
    (1.0, [0, 0, 255], [255, 255, 255]),
  ]) {
    testWidgets('when a stroke renders at $progress, it should animate its color and trim its end', (tester) async {
      final key = GlobalKey();
      await tester.pumpWidget(
        Center(
          child: RepaintBoundary(
            key: key,
            child: $Lotties.colorStroke(width: 60, progress: AlwaysStoppedAnimation(progress)),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final boundary = tester.renderObject<RenderRepaintBoundary>(find.byKey(key));
      final bytes = (await tester.runAsync(() async {
        final image = await boundary.toImage();
        try {
          return await image.toByteData(format: ui.ImageByteFormat.rawRgba);
        } finally {
          image.dispose();
        }
      }))!;
      List<int> pixel(int x) => [for (var i = 0; i < 4; i++) bytes.getUint8((10 * 60 + x) * 4 + i)];
      expect(
        [...pixel(12), ...pixel(52)],
        [
          for (final channel in [...color, 255, ...tail, 255]) closeTo(channel, 1),
        ],
      );
    });
  }
}
