import 'dart:ui' as ui;

import 'package:dotdart_example/gen/lotties.g.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  for (final (progress, expected) in [
    (0.0, [255, 0, 0, 0, 0]),
    (0.25, [0, 0, 0, 0, 255]),
    (0.5, [0, 255, 0, 0, 0]),
    (1.0, [0, 0, 255, 0, 0]),
  ]) {
    testWidgets('when a dot follows a curved path at $progress, it should paint at its authored position', (
      tester,
    ) async {
      final key = GlobalKey();
      await tester.pumpWidget(
        Center(
          child: RepaintBoundary(
            key: key,
            child: $Lotties.curvedMotion(width: 64, progress: AlwaysStoppedAnimation(progress)),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final boundary = key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final samples = await tester.runAsync(() async {
        final image = await boundary.toImage();
        final bytes = (await image.toByteData(format: ui.ImageByteFormat.rawRgba))!;
        image.dispose();
        return [
          for (final (x, y) in [(8, 8), (32, 44), (56, 8), (32, 8), (13, 31)]) bytes.getUint8((y * 64 + x) * 4 + 3),
        ];
      });
      expect(samples, expected);
    });
  }
}
