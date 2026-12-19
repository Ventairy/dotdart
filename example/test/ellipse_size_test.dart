import 'dart:ui' as ui;

import 'package:dotdart_example/gen/lotties.g.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('when ellipse sizes change, it should grow the circle and swap the oval axes', (tester) async {
    final boundaryKey = GlobalKey();

    Future<(int, int, int)> sample(double progress) async {
      await tester.pumpWidget(
        Center(
          child: RepaintBoundary(
            key: boundaryKey,
            child: $Lotties.ellipseSize(width: 100, progress: AlwaysStoppedAnimation(progress)),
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
            data.getUint8((25 * image.width + 35) * 4 + 3),
            data.getUint8((25 * image.width + 90) * 4 + 3),
            data.getUint8((40 * image.width + 75) * 4 + 3),
          );
        } finally {
          image.dispose();
        }
      });
      return pixels!;
    }

    expect((await sample(0), await sample(0.5)), ((0, 0, 255), (255, 255, 0)));
  });
}
