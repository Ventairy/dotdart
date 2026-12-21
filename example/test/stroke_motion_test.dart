import 'dart:ui' as ui;

import 'package:dotdart_example/gen/lotties.g.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const blue = [0, 0, 255];
  const red = [255, 0, 0];
  for (final (progress, center, edge) in [
    (0.0, blue, blue),
    (15 / 31, [128, 0, 128], blue),
    (1.0, red, red),
  ]) {
    testWidgets('when stacked strokes render at $progress, it should blend the growing top stroke over blue', (
      tester,
    ) async {
      final key = GlobalKey();
      await tester.pumpWidget(
        Center(
          child: RepaintBoundary(
            key: key,
            child: $Lotties.strokeMotion(width: 60, progress: AlwaysStoppedAnimation(progress)),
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
      List<int> pixel(int y) => [for (var i = 0; i < 4; i++) bytes.getUint8((y * 60 + 12) * 4 + i)];
      expect(
        [...pixel(10), ...pixel(13)],
        [
          for (final channel in [...center, 255, ...edge, 255]) closeTo(channel, 1),
        ],
      );
    });
  }
}
