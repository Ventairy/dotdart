import 'dart:ui' as ui;

import 'package:dotdart_example/gen/lotties.g.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('when dash offset advances, it should move the gaps along the generated stroke', (tester) async {
    final boundaryKey = GlobalKey();

    Future<(int, int)> sample(double progress) async {
      await tester.pumpWidget(
        Center(
          child: RepaintBoundary(
            key: boundaryKey,
            child: $Lotties.dashedLine(width: 80, progress: AlwaysStoppedAnimation(progress)),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final boundary = tester.renderObject<RenderRepaintBoundary>(find.byKey(boundaryKey));
      final pixels = await tester.runAsync(() async {
        final image = await boundary.toImage();
        try {
          final data = (await image.toByteData(format: ui.ImageByteFormat.rawRgba))!;
          return (
            data.getUint8((12 * image.width + 8) * 4 + 3),
            data.getUint8((12 * image.width + 18) * 4 + 3),
          );
        } finally {
          image.dispose();
        }
      });
      return pixels!;
    }

    expect((await sample(0), await sample(1)), ((255, 0), (0, 255)));
  });
}
