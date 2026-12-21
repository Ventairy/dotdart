import 'dart:ui' as ui;

import 'package:dotdart_example/gen/lotties.g.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('when rectangles stretch and glide, it should keep the top edge fixed and follow the curve', (
    tester,
  ) async {
    final key = GlobalKey();
    final progress = AnimationController(vsync: tester);
    addTearDown(progress.dispose);
    await tester.pumpWidget(
      Center(
        child: RepaintBoundary(
          key: key,
          child: $Lotties.rectangleMotion(width: 64, progress: progress),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final boundary = tester.renderObject<RenderRepaintBoundary>(find.byKey(key));

    Future<List<int>> sample(int frame) async {
      progress.value = frame / 31;
      await tester.pump();
      return (await tester.runAsync(() async {
        final image = await boundary.toImage();
        try {
          final bytes = (await image.toByteData(format: ui.ImageByteFormat.rawRgba))!;
          return [
            for (final (x, y) in [(18, 10), (18, 14), (18, 34), (18, 46), (44, 44), (55, 32), (44, 20)])
              bytes.getUint8((y * 64 + x) * 4 + 3),
          ];
        } finally {
          image.dispose();
        }
      }))!;
    }

    expect(
      [await sample(0), await sample(6), await sample(15), await sample(30)],
      [
        [0, 255, 0, 0, 255, 0, 0],
        [0, 255, 255, 0, 0, 255, 0],
        [0, 255, 255, 255, 0, 0, 255],
        [0, 255, 0, 0, 255, 0, 0],
      ],
    );
  });

  testWidgets('when the rectangle keyframes hold, it should reuse both rounded rectangles', (tester) async {
    final progress = AnimationController(vsync: tester);
    addTearDown(progress.dispose);
    await tester.pumpWidget(Center(child: $Lotties.rectangleMotion(width: 64, progress: progress)));
    await tester.pumpAndSettle();
    final painter = tester.widget<CustomPaint>(find.byType(CustomPaint)).painter!;
    List<RRect> draw(int frame) {
      progress.value = frame / 31;
      final canvas = TestRecordingCanvas();
      painter.paint(canvas, const Size.square(64));
      return [
        for (final call in canvas.invocations)
          if (call.invocation.memberName == #drawRRect) call.invocation.positionalArguments.first as RRect,
      ];
    }

    final start = draw(12);
    final held = draw(16);
    final moved = draw(24);
    expect(
      [
        for (final index in [0, 1]) (identical(start[index], held[index]), identical(held[index], moved[index])),
      ],
      [(true, false), (true, false)],
    );
  });
}
