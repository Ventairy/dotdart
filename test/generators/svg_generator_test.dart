import 'dart:convert';
import 'dart:io';

import 'package:dotdart/src/generators/svg_generator.dart';
import 'package:dotdart/src/models/svg_document.dart';
import 'package:dotdart/src/models/svg_element.dart';
import 'package:dotdart/src/models/svg_image_pattern.dart';
import 'package:dotdart/src/models/svg_style.dart';
import 'package:dotdart/src/parsers/dotdart_unsupported_feature_exception.dart';
import 'package:dotdart/src/parsers/svg/svg_parser.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('SvgGenerator', () {
    test('when an SVG embeds a megabyte image, it should preserve its bytes without a large integer expression', () {
      final bytes = List<int>.generate(1024 * 1024, (index) => index % 256);
      final document = SvgDocument(
        viewBox: const SvgViewBox(minX: 0, minY: 0, width: 100, height: 100),
        children: const [SvgRect(x: 0, y: 0, width: 100, height: 100, style: SvgStyle(fillServerId: 'map'))],
        patterns: {
          'map': SvgImagePattern(
            bytes: bytes,
            pixelWidth: 100,
            pixelHeight: 100,
            x: 0,
            y: 0,
            width: 1,
            height: 1,
            imageX: 0,
            imageY: 0,
            imageWidth: 1,
            imageHeight: 1,
            objectBoundingBox: true,
          ),
        },
      );
      final code = SvgGenerator(document, 'assets/icons/map.svg').generateWidgetClass();
      final encoded = RegExp(r"MemoryImage\(base64Decode\('([^']+)'\)\)").firstMatch(code)?.group(1);
      expect(
        {
          'bytes': encoded == null ? null : base64Decode(encoded),
          'compact': code.length < 2 * bytes.length,
          'integerExpression': code.contains('Uint8List.fromList('),
        },
        {'bytes': bytes, 'compact': true, 'integerExpression': false},
      );
    });

    test('when a radial fill ends in transparency, it should bound rectangular draws to the transformed circle', () {
      final code = SvgGenerator(
        SvgParser.parse(
          File('test/fixtures/generated_consumer/assets/icons/radial_paints.svg').readAsStringSync(),
        ).document,
        'assets/icons/radial.svg',
      ).generateWidgetClass();
      expect(code, contains('Rect.fromLTRB(0, 0, 24, 16)'));
    });

    test('when a radial fill remains visible outside its radius, it should preserve the entire rectangle', () {
      final source = File('test/fixtures/generated_consumer/assets/icons/radial_paints.svg')
          .readAsStringSync()
          .replaceAll('stop-opacity="0"', 'stop-opacity="0.25"');
      final code = SvgGenerator(SvgParser.parse(source).document, 'assets/icons/radial.svg').generateWidgetClass();
      expect(code, contains('Rect.fromLTRB(0, 0, 32, 24)'));
    });

    test('when radial fills are invisible, it should omit shaders, paints and their imports', () {
      final source = File('test/fixtures/generated_consumer/assets/icons/radial_paints.svg')
          .readAsStringSync()
          .replaceAll('<path ', '<path fill-opacity="0" ');
      final generator = SvgGenerator(SvgParser.parse(source).document, 'assets/icons/radial.svg');
      expect(
        [generator.requiresTypedData, generator.requiresRadialGradient, generator.generateWidgetClass()],
        [false, false, isNot(contains('_radialGradient'))],
      );
    });
    test('when generating transformed radial fills, it should cache native shaders, paints and shared rectangles', () {
      final generator = SvgGenerator(
        SvgParser.parse(
          File('test/fixtures/generated_consumer/assets/icons/radial_paints.svg').readAsStringSync(),
        ).document,
        'assets/icons/radial_paints.svg',
      );
      final code = generator.generateWidgetClass();
      expect(
        [generator.requiresTypedData, generator.requiresRadialGradient, code],
        [
          true,
          true,
          allOf([
            contains('static final _radialShader0 = ui.Gradient.radial'),
            contains('Offset.zero, 1, const ['),
            contains('Float64List.fromList([16.0, 0.0, 0.0, 0.0, 0.0, 8.0'),
            contains('static final Paint _radialGradient0Paint0 = Paint()'),
            contains('canvas.drawRect(_radialRect0, _radialGradient0Paint0);'),
            contains('canvas.drawRect(_radialRect1, _radialGradient1Paint0);'),
            isNot(contains('_radialRect2')),
            isNot(
              matches(r'void paint[\s\S]*(?:Gradient\.radial|Float64List|Paint\(|saveLayer|_radialGradient\w*\.\.)'),
            ),
          ]),
        ],
      );
    });

    test('when radial opacity varies, it should share the shader and cache paints per opacity', () {
      final source = File('test/fixtures/generated_consumer/assets/icons/radial_paints.svg')
          .readAsStringSync()
          .replaceFirst('fill="url(#warm)"', 'fill="url(#glow)" fill-opacity="0.3123456789"');
      final code = SvgGenerator(SvgParser.parse(source).document, 'assets/icons/radial.svg').generateWidgetClass();
      expect(
        code,
        allOf(
          contains('alpha: 0.3123456789'),
          contains('canvas.drawRect(_radialRect0, _radialGradient0Paint1);'),
          isNot(contains('_radialShader1')),
        ),
      );
    });

    for (final path in ['M0 0H32V24H0Z', 'M0 0V24H32V0Z', 'M32 24H0V0H32V24Z']) {
      test('when a radial rectangle uses $path, it should emit a native rectangle', () {
        final source = File('test/fixtures/generated_consumer/assets/icons/radial_paints.svg')
            .readAsStringSync()
            .replaceAll('M0 0H32V24H0V0Z', path);
        final code = SvgGenerator(SvgParser.parse(source).document, 'assets/icons/radial.svg').generateWidgetClass();
        expect(code, contains('canvas.drawRect(_radialRect0, _radialGradient0Paint0);'));
      });
    }

    for (final path in ['M0 0L32 24L32 0L0 24Z', 'M0 0H32V24H0V1Z', 'M0 0H32V24H0V0', 'M0 0H32V24H0Z M0 0H32V24H0Z']) {
      test('when a radial path uses $path, it should preserve its path geometry', () {
        final source = File('test/fixtures/generated_consumer/assets/icons/radial_paints.svg')
            .readAsStringSync()
            .replaceAll('M0 0H32V24H0V0Z', path);
        final code = SvgGenerator(SvgParser.parse(source).document, 'assets/icons/radial.svg').generateWidgetClass();
        expect(code, contains('canvas.drawPath(__path1, _radialGradient0Paint0);'));
      });
    }

    test('when a radial path also has a stroke, it should retain its path for both operations', () {
      final source = File('test/fixtures/generated_consumer/assets/icons/radial_paints.svg')
          .readAsStringSync()
          .replaceFirst('fill="url(#glow)"', 'fill="url(#glow)" stroke="black"');
      final code = SvgGenerator(SvgParser.parse(source).document, 'assets/icons/radial.svg').generateWidgetClass();
      expect(
        code,
        allOf(
          contains('canvas.drawPath(__path1, _radialGradient0Paint0);'),
          contains('canvas.drawPath(__path1, _strokePaint'),
        ),
      );
    });

    test('when radial radii are zero, it should emit only constant solid paints without shader imports', () {
      final source = File('test/fixtures/generated_consumer/assets/icons/radial_paints.svg')
          .readAsStringSync()
          .replaceAll('r="1"', 'r="0"');
      final generator = SvgGenerator(SvgParser.parse(source).document, 'assets/icons/radial.svg');
      expect(
        [generator.requiresTypedData, generator.requiresRadialGradient, generator.generateWidgetClass()],
        [false, false, allOf(contains('Paint()..color = const Color.from(alpha: 0,'), isNot(contains('ui.Gradient')))],
      );
    });

    test('when arc geometry uses bounding-box image coordinates, it should explain supported alternatives', () {
      final source = File(
        'test/fixtures/generated_consumer/assets/icons/curved_pattern.svg',
      ).readAsStringSync().replaceFirst('M0 0C100 100 100 100 0 100Z', 'M0 0A5 5 0 0 1 10 0Z');
      expect(
        () => SvgGenerator(SvgParser.parse(source).document, 'assets/icons/arc_pattern.svg').generateWidgetClass(),
        throwsA(
          isA<DotdartUnsupportedFeatureException>().having(
            (error) => error.message,
            'message',
            contains('userSpaceOnUse'),
          ),
        ),
      );
    });

    test('when a curved path uses bounding-box image coordinates, it should emit exact build-time bounds', () {
      final source = File('test/fixtures/generated_consumer/assets/icons/image_patterns.svg')
          .readAsStringSync()
          .replaceFirst(
            'patternUnits="userSpaceOnUse"',
            'patternUnits="objectBoundingBox" patternContentUnits="objectBoundingBox"',
          )
          .replaceFirst('x="-25" y="-25" width="100" height="100"', 'width="1" height="1"')
          .replaceFirst('width="100" height="100" preserveAspectRatio', 'width="1" height="1" preserveAspectRatio')
          .replaceFirst('M0 0H100V100H0Z', 'M0 0C100 100 100 100 0 100Z');
      final code = SvgGenerator(SvgParser.parse(source).document, 'assets/icons/curve.svg').generateWidgetClass();
      expect(code, contains('bounds: const Rect.fromLTWH(0, 0, 75, 100)'));
    });

    test(
      'when a single patterned path has a mask, it should cache intersections and keep original shader coordinates',
      () {
        final source = File(
          'test/fixtures/generated_consumer/assets/icons/masked_pattern_intersection.svg',
        ).readAsStringSync();
        final code = SvgGenerator(SvgParser.parse(source).document, 'assets/icons/masked.svg').generateWidgetClass();
        expect(
          code,
          allOf(
            contains(
              'static final Path _maskedPattern0 = Path.combine(PathOperation.intersect, Path.combine(PathOperation.intersect,',
            ),
            contains('canvas.drawPath(_maskedPattern0, maskedPaint'),
            contains('shaderPaint(_pattern0Geometry1)'),
            contains('canvas.clipPath(__clip0)'),
            isNot(matches(r'void paint[\s\S]*Path.combine')),
          ),
        );
      },
    );

    test('when a masked pattern has a transformed child, it should retain the scoped drawing pipeline', () {
      final source = File('test/fixtures/generated_consumer/assets/icons/masked_pattern_intersection.svg')
          .readAsStringSync()
          .replaceFirst('<path fill="url(#tile)"', '<path transform="translate(1 0)" fill="url(#tile)"');
      final code = SvgGenerator(SvgParser.parse(source).document, 'assets/icons/masked.svg').generateWidgetClass();
      expect(code, isNot(contains('static final Path _maskedPattern')));
    });

    test(
      'when a single patterned rectangle has a mask, it should include the rectangle geometry in its cached intersection',
      () {
        final source = File('test/fixtures/generated_consumer/assets/icons/masked_pattern_intersection.svg')
            .readAsStringSync()
            .replaceFirst(
              '<path fill="url(#tile)" d="M20 0H80V100H20Z"/>',
              '<rect x="20" width="60" height="100" fill="url(#tile)"/>',
            );
        final code = SvgGenerator(SvgParser.parse(source).document, 'assets/icons/masked.svg').generateWidgetClass();
        expect(code, allOf(contains('static final Path _maskedPattern0'), contains('(Path()..addRect(_rect1))')));
      },
    );

    test('when rebuilding SVG painters, it should reuse scratch paints across widget instances', () {
      final document = SvgParser.parse(
        '<svg viewBox="0 0 20 20"><rect width="20" height="20" fill="red" stroke="blue"/></svg>',
      ).document;
      expect(
        SvgGenerator(document, 'assets/icons/shared.svg').generateWidgetClass(),
        allOf(contains('static final Paint _fillPaint'), contains('static final Paint _strokePaint')),
      );
    });

    test('when rebuilding embedded PNG painters, it should reuse the sampling paint', () {
      final document = SvgParser.parse(
        File('test/fixtures/generated_consumer/assets/icons/masked_arc.svg').readAsStringSync(),
      ).document;
      expect(
        SvgGenerator(document, 'assets/icons/shared.svg').generateWidgetClass(),
        contains('static final Paint _patternPaint'),
      );
    });

    test(
      'when image patterns have identity transforms, it should retain static decode factors without square roots',
      () {
        final source = File('test/fixtures/generated_consumer/assets/icons/image_patterns.svg').readAsStringSync();
        final code = SvgGenerator(SvgParser.parse(source).document, 'assets/icons/pattern.svg').generateWidgetClass();
        expect(
          code,
          allOf(
            contains('static final double _decodeWidth0'),
            contains('static final double _decodeHeight0'),
            isNot(contains('static double _decodeWidth0(')),
            isNot(contains('math.sqrt(')),
          ),
        );
      },
    );

    test('when an image pattern rotates, it should size decoding along the transformed source axes', () {
      final source = File('test/fixtures/generated_consumer/assets/icons/rotated_pattern.svg').readAsStringSync();
      final code = SvgGenerator(SvgParser.parse(source).document, 'assets/icons/rotated.svg').generateWidgetClass();
      expect(
        code,
        allOf(
          contains(
            'static double _decodeWidth0({required double scaleX, required double scaleY}) => _pattern0Geometry0.imageWidth * 1 * scaleY;',
          ),
          contains(
            'static double _decodeHeight0({required double scaleX, required double scaleY}) => _pattern0Geometry0.imageHeight * 1 * scaleX;',
          ),
          isNot(contains('math.sqrt(')),
        ),
      );
    });

    test('when an image pattern shears, it should combine both physical scale components for the source axis', () {
      final source = File('test/fixtures/generated_consumer/assets/icons/sheared_pattern.svg').readAsStringSync();
      final code = SvgGenerator(SvgParser.parse(source).document, 'assets/icons/sheared.svg').generateWidgetClass();
      expect(
        code,
        allOf(
          contains('_pattern0Geometry0.imageWidth * math.sqrt((scaleX) * (scaleX) + (scaleY) * (scaleY))'),
          contains('_decodeWidth0(scaleX: width / _viewBoxWidth, scaleY: height / _viewBoxHeight)'),
        ),
      );
    });

    test('when generating linear fills, it should cache shaders outside paint and avoid layers', () {
      final source = File('test/fixtures/generated_consumer/assets/icons/gradient_paints.svg').readAsStringSync();
      final generator = SvgGenerator(SvgParser.parse(source).document, 'assets/icons/gradient.svg');
      expect(
        generator.generateWidgetClass(),
        allOf(
          contains('static final Paint _gradient0'),
          contains('canvas.drawRect(_rect0, (_gradient0'),
          isNot(matches(r'void paint[\s\S]*createShader')),
          isNot(contains('saveLayer(')),
        ),
      );
    });

    test('when generating a masked image, it should cache bytes and tiles and clip without layers', () {
      final source = File('test/fixtures/generated_consumer/assets/icons/masked_arc.svg').readAsStringSync();
      final generator = SvgGenerator(SvgParser.parse(source).document, 'assets/icons/masked.svg');
      expect(
        [generator.requiresEmbeddedImages, generator.requiresTypedData, generator.generateWidgetClass()],
        [
          true,
          true,
          allOf(
            contains('static final MemoryImage _image0'),
            contains('static final _pattern0Geometry'),
            contains('canvas.clipPath(__clip0)'),
            contains('arcToPoint('),
            contains('ResizeImage('),
            isNot(contains('saveLayer(')),
            isNot(matches(r'void paint[\s\S]*(?:Uint8List|MemoryImage)\(')),
          ),
        ],
      );
    });

    for (final name in ['gradient_paints', 'image_patterns', 'masked_arc']) {
      test('when generating $name, it should keep constructor and accessor parameters in parity', () {
        final source = File('test/fixtures/generated_consumer/assets/icons/$name.svg').readAsStringSync();
        final generator = SvgGenerator(SvgParser.parse(source).document, 'assets/icons/$name.svg');
        final code = generator.generateWidgetClass();
        expect(
          generator.params.map((param) => code.contains(param.constructorInitializer)).every((present) => present),
          isTrue,
        );
      });
    }

    test('when generating a drop shadow, it should cache paints and isolate bounded compositing', () {
      final source = File('test/fixtures/generated_consumer/assets/icons/drop_shadow.svg').readAsStringSync();
      final generator = SvgGenerator(SvgParser.parse(source).document, 'assets/icons/drop_shadow.svg');
      final code = generator.generateWidgetClass();
      expect(
        [generator.requiresImageFilter, code],
        [
          true,
          allOf(
            contains('BlendMode.dstOut'),
            contains('tileMode: TileMode.decal'),
            contains('canvas.clipRect(_shadowBounds0)'),
            contains('canvas.saveLayer(_shadowBounds0, _shadowAlpha0)'),
            isNot(matches(r'void paint[\s\S]*Paint\(\)')),
            isNot(contains('saveLayer(null')),
          ),
        ],
      );
    });

    test('when generating a matrix group, it should cache precise column-major values outside paint', () {
      final document = SvgParser.parse('''
<svg viewBox="0 0 20 20">
        <g transform="matrix(0.765256464 0 0 0.765256464 2.730063589 2.347435357)">
          <rect width="10" height="10"/>
        </g></svg>''').document;
      final code = SvgGenerator(document, 'assets/icons/matrix.svg').generateWidgetClass();
      expect(
        code,
        allOf(
          contains(
            'static final Float64List _transform0 = Float64List.fromList([0.765256464, 0.0, 0.0, 0.0, 0.0, 0.765256464, 0.0, 0.0, 0.0, 0.0, 1.0, 0.0, 2.730063589, 2.347435357, 0.0, 1.0])',
          ),
          contains('canvas.transform(_transform0);'),
          isNot(matches(r'void paint[\s\S]*Float64List.fromList')),
        ),
      );
    });

    test('when generating nested matrix scopes, it should restore before drawing a sibling', () {
      final document = SvgParser.parse('''
<svg viewBox="0 0 20 20">
        <g transform="skewX(45)"><rect width="2" height="2" transform="skewY(45)"/></g>
        <rect width="1" height="1"/></svg>''').document;
      final code = SvgGenerator(document, 'assets/icons/nested.svg').generateWidgetClass();
      expect(
        code,
        matches(
          r'canvas.transform\(_transform0\);[\s\S]*canvas.transform\(_transform1\);[\s\S]*canvas.restore\(\);\s*canvas.restore\(\);\s*canvas.drawRect\(_rect1',
        ),
      );
    });

    test('when generating a matrix clip, it should compose inherited transforms before clipping', () {
      final document = SvgParser.parse('''
<svg viewBox="0 0 20 20"><defs>
        <clipPath id="clip"><g transform="translate(10 20)">
          <rect width="2" height="2" transform="matrix(2 0 0 3 4 5)"/>
        </g></clipPath></defs><rect width="20" height="20" clip-path="url(#clip)"/></svg>''').document;
      final generator = SvgGenerator(document, 'assets/icons/clip.svg');
      expect(
        [generator.requiresTypedData, generator.generateWidgetClass()],
        [
          true,
          contains(
            'matrix4: Float64List.fromList([2.0, 0.0, 0.0, 0.0, 0.0, 3.0, 0.0, 0.0, 0.0, 0.0, 1.0, 0.0, 14.0, 25.0, 0.0, 1.0])',
          ),
        ],
      );
    });

    test('when generating code from a path SVG, it should produce valid Dart', () {
      const doc = SvgDocument(
        viewBox: SvgViewBox(minX: 0, minY: 0, width: 24, height: 24),
        children: [
          SvgPath(
            style: SvgStyle(fillColor: (0, 0, 0, 1)),
            commands: [SvgMoveTo(x: 0, y: 0), SvgLineTo(x: 24, y: 24), SvgClosePath()],
          ),
        ],
      );
      final generator = SvgGenerator(doc, 'assets/icons/arrow.svg');
      final code = generator.generateWidgetClass();

      expect(
        code,
        allOf(
          isNotEmpty,
          contains('class _Arrow extends StatelessWidget with _DotdartSvgSizing'),
          contains('class _ArrowPainter extends CustomPainter'),
          isNot(contains('class Arrow extends')),
        ),
      );
    });

    test('when generating code, it should include the correct widget class name', () {
      const doc = SvgDocument(viewBox: SvgViewBox(minX: 0, minY: 0, width: 24, height: 24), children: []);
      final generator = SvgGenerator(doc, 'assets/icons/my_test_icon.svg');

      expect(generator.widgetClassName, '_MyTestIcon');
    });

    test('when generating code, it should include color properties for each unique color', () {
      const doc = SvgDocument(
        viewBox: SvgViewBox(minX: 0, minY: 0, width: 24, height: 24),
        children: [
          SvgPath(
            style: SvgStyle(fillColor: (0, 0, 0, 1)),
            commands: [SvgMoveTo(x: 0, y: 0), SvgLineTo(x: 24, y: 24)],
          ),
        ],
      );
      final generator = SvgGenerator(doc, 'assets/icons/icon.svg');
      final code = generator.generateWidgetClass();

      expect(code, contains('color1'));
    });

    test('when distinct colors are present, it should emit one color prop per unique color', () {
      const doc = SvgDocument(
        viewBox: SvgViewBox(minX: 0, minY: 0, width: 24, height: 24),
        children: [
          SvgPath(
            style: SvgStyle(fillColor: (0, 0, 0, 1)),
            commands: [SvgMoveTo(x: 0, y: 0), SvgLineTo(x: 24, y: 24)],
          ),
        ],
      );
      final generator = SvgGenerator(doc, 'assets/icons/icon.svg');
      final code = generator.generateWidgetClass();

      expect(code, isNot(contains('color2')));
    });

    test('when generating code, it should not include Flutter animation-related code', () {
      const doc = SvgDocument(viewBox: SvgViewBox(minX: 0, minY: 0, width: 24, height: 24), children: []);
      final generator = SvgGenerator(doc, 'assets/icons/icon.svg');
      final code = generator.generateWidgetClass();

      expect(
        code,
        allOf(
          isNot(contains('AnimationController')),
          isNot(contains('SingleTickerProviderStateMixin')),
          isNot(contains('WidgetsBindingObserver')),
          isNot(contains('progress')),
          isNot(contains('respectDisableAnimations')),
          isNot(contains('AnimatedWidget')),
          isNot(contains('_loopDuration')),
        ),
      );
    });

    test('when generating code, it should include the viewBox constants', () {
      const doc = SvgDocument(viewBox: SvgViewBox(minX: 3, minY: 5, width: 18, height: 14), children: []);
      final generator = SvgGenerator(doc, 'assets/icons/arrow.svg');
      final code = generator.generateWidgetClass();

      expect(
        code,
        allOf(
          contains('_svgWidth = 18'),
          contains('_svgHeight = 14'),
          contains('_viewBoxMinX = 3'),
          contains('_viewBoxMinY = 5'),
          contains('_viewBoxWidth = 18'),
          contains('_viewBoxHeight = 14'),
        ),
      );
    });

    test('when generating code with a path, it should include a static final Path field', () {
      const doc = SvgDocument(
        viewBox: SvgViewBox(minX: 0, minY: 0, width: 24, height: 24),
        children: [
          SvgPath(
            style: SvgStyle(fillColor: (0, 0, 0, 1)),
            commands: [SvgMoveTo(x: 0, y: 0), SvgCubicTo(x1: 10, y1: 0, x2: 20, y2: 10, x: 24, y: 24)],
          ),
        ],
      );
      final generator = SvgGenerator(doc, 'assets/icons/arrow.svg');
      final code = generator.generateWidgetClass();

      expect(code, contains('static final Path __path0 = Path()'));
      expect(code, contains('..moveTo(0, 0)'));
      expect(code, contains('..cubicTo(10, 0, 20, 10, 24, 24)'));
    });

    test('when generating code with an even-odd fill path, it should preserve the fill rule', () {
      const doc = SvgDocument(
        viewBox: SvgViewBox(minX: 0, minY: 0, width: 24, height: 24),
        children: [
          SvgPath(
            style: SvgStyle(fillColor: (0, 0, 0, 1), fillRule: SvgFillRule.evenodd),
            commands: [
              SvgMoveTo(x: 0, y: 0),
              SvgLineTo(x: 24, y: 0),
              SvgLineTo(x: 24, y: 24),
              SvgLineTo(x: 0, y: 24),
              SvgClosePath(),
              SvgMoveTo(x: 8, y: 8),
              SvgLineTo(x: 16, y: 8),
              SvgLineTo(x: 16, y: 16),
              SvgLineTo(x: 8, y: 16),
              SvgClosePath(),
            ],
          ),
        ],
      );
      final generator = SvgGenerator(doc, 'assets/icons/even_odd.svg');
      final code = generator.generateWidgetClass();

      expect(code, contains('..fillType = PathFillType.evenOdd'));
    });

    test('when generating a fill-only asset, it should emit only the reusable fill paint', () {
      const doc = SvgDocument(
        viewBox: SvgViewBox(minX: 0, minY: 0, width: 24, height: 24),
        children: [
          SvgPath(
            style: SvgStyle(fillColor: (0, 0, 0, 1)),
            commands: [SvgMoveTo(x: 0, y: 0), SvgLineTo(x: 24, y: 24)],
          ),
        ],
      );
      final generator = SvgGenerator(doc, 'assets/icons/icon.svg');
      final code = generator.generateWidgetClass();

      expect(RegExp(r'Paint\(\)').allMatches(code).length, 1);
    });

    test('when generating code, it should include the painter with shouldRepaint comparing colors', () {
      const doc = SvgDocument(
        viewBox: SvgViewBox(minX: 0, minY: 0, width: 24, height: 24),
        children: [
          SvgPath(
            style: SvgStyle(fillColor: (0, 0, 0, 1)),
            commands: [SvgMoveTo(x: 0, y: 0), SvgLineTo(x: 24, y: 24)],
          ),
        ],
      );
      final generator = SvgGenerator(doc, 'assets/icons/icon.svg');
      final code = generator.generateWidgetClass();

      expect(
        code,
        allOf(
          contains('bool shouldRepaint'),
          contains('oldDelegate.color1 != color1'),
          isNot(contains('_fixedProgress')),
        ),
      );
    });

    test('when generating code with a viewBox offset, it should translate the canvas', () {
      const doc = SvgDocument(viewBox: SvgViewBox(minX: 3, minY: 5, width: 18, height: 14), children: []);
      final generator = SvgGenerator(doc, 'assets/icons/arrow.svg');
      final code = generator.generateWidgetClass();

      expect(code, allOf(contains('..translate(-_Arrow._viewBoxMinX, -_Arrow._viewBoxMinY)')));
    });

    test('when generating code with no fill or stroke, it should produce no canvas draw calls', () {
      const doc = SvgDocument(
        viewBox: SvgViewBox(minX: 0, minY: 0, width: 24, height: 24),
        children: [
          SvgPath(style: SvgStyle(fillColor: null), commands: [SvgMoveTo(x: 0, y: 0)]),
        ],
      );
      final generator = SvgGenerator(doc, 'assets/icons/empty.svg');
      final code = generator.generateWidgetClass();

      expect(code, isNot(contains('canvas.drawPath')));
    });

    test('when generating code with a stroke on a path, it should include stroke parameters', () {
      const doc = SvgDocument(
        viewBox: SvgViewBox(minX: 0, minY: 0, width: 24, height: 24),
        children: [
          SvgPath(
            style: SvgStyle(
              strokeColor: (0, 0, 0, 1),
              strokeWidth: 1.5,
              strokeLineCap: SvgStrokeLineCap.round,
              strokeLineJoin: SvgStrokeLineJoin.round,
            ),
            commands: [SvgMoveTo(x: 0, y: 0), SvgLineTo(x: 24, y: 24)],
          ),
        ],
      );
      final generator = SvgGenerator(doc, 'assets/icons/cross.svg');
      final code = generator.generateWidgetClass();

      expect(code, allOf(contains('strokeWidth = 1.5'), contains('StrokeCap.round'), contains('StrokeJoin.round')));
    });

    test('when generating a rounded rect, it should emit a non-constant RRect', () {
      const doc = SvgDocument(
        viewBox: SvgViewBox(minX: 0, minY: 0, width: 100, height: 50),
        children: [
          SvgRect(style: SvgStyle(fillColor: (1, 0, 0, 1)), x: 10, y: 10, width: 80, height: 30, rx: 5, ry: 5),
        ],
      );
      final generator = SvgGenerator(doc, 'assets/icons/rect.svg');
      final code = generator.generateWidgetClass();

      expect(
        code,
        allOf(
          contains('static final RRect _rrect0 = RRect.fromRectAndRadius('),
          contains('const Rect.fromLTWH(10, 10, 80, 30),'),
          isNot(contains('const RRect.fromRectAndRadius(')),
        ),
      );
    });

    test('when generating code with a circle element, it should emit a non-constant Rect factory', () {
      const doc = SvgDocument(
        viewBox: SvgViewBox(minX: 0, minY: 0, width: 24, height: 24),
        children: [SvgCircle(style: SvgStyle(fillColor: (0, 0, 0, 1)), cx: 12, cy: 12, r: 10)],
      );
      final generator = SvgGenerator(doc, 'assets/icons/circle.svg');
      final code = generator.generateWidgetClass();

      expect(
        code,
        allOf(
          contains('static final Rect _ellipseRect0 = Rect.fromCircle(center: const Offset(12, 12), radius: 10);'),
          isNot(contains('static const Rect _ellipseRect0 = Rect.fromCircle(')),
        ),
      );
    });

    test('when generating code with an ellipse element, it should emit a non-constant Rect factory', () {
      const doc = SvgDocument(
        viewBox: SvgViewBox(minX: 0, minY: 0, width: 24, height: 24),
        children: [SvgEllipse(style: SvgStyle(fillColor: (0, 0, 0, 1)), cx: 12, cy: 12, rx: 10, ry: 6)],
      );
      final generator = SvgGenerator(doc, 'assets/icons/ellipse.svg');
      final code = generator.generateWidgetClass();

      expect(
        code,
        allOf(
          contains(
            'static final Rect _ellipseRect0 = Rect.fromCenter(center: const Offset(12, 12), width: 20, height: 12);',
          ),
          isNot(contains('static const Rect _ellipseRect0 = Rect.fromCenter(')),
        ),
      );
    });

    test('when generating code with a group containing transform, it should include canvas save/restore', () {
      const doc = SvgDocument(
        viewBox: SvgViewBox(minX: 0, minY: 0, width: 100, height: 100),
        children: [
          SvgGroup(
            style: SvgStyle(),
            transform: [SvgTranslate(tx: 10, ty: 20)],
            children: [
              SvgPath(
                style: SvgStyle(fillColor: (0, 0, 0, 1)),
                commands: [SvgMoveTo(x: 0, y: 0), SvgLineTo(x: 10, y: 10)],
              ),
            ],
          ),
        ],
      );
      final generator = SvgGenerator(doc, 'assets/icons/group.svg');
      final code = generator.generateWidgetClass();

      expect(
        code,
        allOf(contains('canvas.save()'), contains('canvas.translate(10, 20)'), contains('canvas.restore()')),
      );
    });

    test('when generating a pivoted drawable rotation, it should transform only that draw call', () {
      const doc = SvgDocument(
        viewBox: SvgViewBox(minX: 0, minY: 0, width: 20, height: 20),
        children: [
          SvgRect(
            style: SvgStyle(fillColor: (0, 0, 0, 1)),
            transform: [SvgRotate(angle: -90, cx: 7.55, cy: 11.5776)],
            x: 7.55,
            y: 11.5776,
            width: 3.4783,
            height: 5.0932,
            rx: 1.7391,
            ry: 1.7391,
          ),
        ],
      );
      final code = SvgGenerator(doc, 'assets/icons/dumbbell.svg').generateWidgetClass();
      final save = code.indexOf('canvas.save();');
      final transform = code.indexOf(
        'canvas..translate(7.55, 11.5776)..rotate(-90 * math.pi / 180)..translate(-7.55, -11.5776);',
      );
      final draw = code.indexOf('canvas.drawRRect(_rrect0, _fillPaint..color = color1);');
      final restore = code.indexOf('canvas.restore();', draw);

      expect(
        (save >= 0, save < transform, transform < draw, draw < restore),
        equals((true, true, true, true)),
      );
    });

    test('when generating nested group and drawable transforms, it should preserve their source order', () {
      const doc = SvgDocument(
        viewBox: SvgViewBox(minX: 0, minY: 0, width: 20, height: 20),
        children: [
          SvgGroup(
            style: SvgStyle(),
            transform: [SvgTranslate(tx: 2, ty: 3)],
            children: [
              SvgCircle(
                style: SvgStyle(fillColor: (0, 0, 0, 1)),
                transform: [SvgScale(sx: 2, sy: 4)],
                cx: 5,
                cy: 5,
                r: 2,
              ),
            ],
          ),
        ],
      );
      final code = SvgGenerator(doc, 'assets/icons/nested-transform.svg').generateWidgetClass();
      final groupTransform = code.indexOf('canvas.translate(2, 3);');
      final shapeTransform = code.indexOf('canvas.scale(2, 4);');
      final draw = code.indexOf('canvas.drawOval(_ellipseRect0, _fillPaint..color = color1);');

      expect(
        (groupTransform >= 0, groupTransform < shapeTransform, shapeTransform < draw),
        equals((true, true, true)),
      );
    });

    test('when generating a transformed clipped drawable, it should transform before clipping and drawing', () {
      const doc = SvgDocument(
        viewBox: SvgViewBox(minX: 0, minY: 0, width: 20, height: 20),
        children: [
          SvgRect(
            style: SvgStyle(fillColor: (0, 0, 0, 1), clipPathId: 'clip'),
            transform: [SvgTranslate(tx: 4, ty: 5)],
            width: 10,
            height: 10,
          ),
        ],
        clipPaths: {
          'clip': SvgClipPath(
            id: 'clip',
            children: [SvgRect(style: SvgStyle(), width: 8, height: 8)],
          ),
        },
      );
      final code = SvgGenerator(doc, 'assets/icons/transformed-clip.svg').generateWidgetClass();
      final save = code.indexOf('canvas.save();');
      final transform = code.indexOf('canvas.translate(4, 5);');
      final clip = code.indexOf('canvas.clipPath(__clip0);');
      final draw = code.indexOf('canvas.drawRect(_rect0, _fillPaint..color = color1);');
      final restore = code.indexOf('canvas.restore();', draw);

      expect(
        (save >= 0, save < transform, transform < clip, clip < draw, draw < restore),
        equals((true, true, true, true, true)),
      );
    });

    test('when generating code with deduplicated colors, it should emit a single color prop', () {
      const doc = SvgDocument(
        viewBox: SvgViewBox(minX: 0, minY: 0, width: 100, height: 100),
        children: [
          SvgPath(
            style: SvgStyle(fillColor: (0, 0, 0, 1)),
            commands: [SvgMoveTo(x: 0, y: 0), SvgLineTo(x: 10, y: 10)],
          ),
          SvgPath(
            style: SvgStyle(strokeColor: (0, 0, 0, 1)),
            commands: [SvgMoveTo(x: 10, y: 10), SvgLineTo(x: 20, y: 20)],
          ),
        ],
      );
      final generator = SvgGenerator(doc, 'assets/icons/dedup.svg');
      final code = generator.generateWidgetClass();

      expect(code, isNot(contains('color2')));
    });

    test('when a drawable has an id, it should use the drawable id for its color name', () {
      const doc = SvgDocument(
        viewBox: SvgViewBox(minX: 0, minY: 0, width: 24, height: 24),
        children: [
          SvgGroup(
            id: 'outline',
            style: SvgStyle(),
            children: [
              SvgPath(
                id: 'detail',
                style: SvgStyle(fillColor: (0, 0, 0, 1)),
                commands: [SvgMoveTo(x: 0, y: 0), SvgLineTo(x: 24, y: 24)],
              ),
            ],
          ),
        ],
      );
      final code = SvgGenerator(doc, 'assets/icons/semantic.svg').generateWidgetClass();

      expect(code, allOf(contains('final Color? detailColor;'), isNot(contains('outlineColor'))));
    });

    test('when only the SVG root has an id, it should keep an anonymous color name', () {
      final parsed = SvgParser.parse(
        '<svg id="semantic" viewBox="0 0 24 24"><path d="M0 0L24 24" fill="black"/></svg>',
      );
      final code = SvgGenerator(parsed.document, 'assets/icons/semantic.svg').generateWidgetClass();

      expect(code, allOf(contains('final Color? color1;'), isNot(contains('semanticColor'))));
    });

    test('when valid non-ASCII ids have no Dart words, it should suffix their fallback names', () {
      const doc = SvgDocument(
        viewBox: SvgViewBox(minX: 0, minY: 0, width: 24, height: 24),
        children: [
          SvgPath(
            id: '画面',
            style: SvgStyle(fillColor: (0, 0, 0, 1)),
            commands: [SvgMoveTo(x: 0, y: 0), SvgLineTo(x: 12, y: 12)],
          ),
          SvgPath(
            id: '背景',
            style: SvgStyle(fillColor: (1, 1, 1, 1)),
            commands: [SvgMoveTo(x: 12, y: 12), SvgLineTo(x: 24, y: 24)],
          ),
        ],
      );
      final code = SvgGenerator(doc, 'assets/icons/semantic.svg').generateWidgetClass();

      expect(
        code,
        allOf(
          contains('final Color? svgIdColor;'),
          contains('final Color? svgIdColor2;'),
          contains('SVG id `画面`'),
          contains('SVG id `背景`'),
        ),
      );
    });

    test('when a drawable is unnamed, it should use the nearest group id for its color name', () {
      const doc = SvgDocument(
        viewBox: SvgViewBox(minX: 0, minY: 0, width: 24, height: 24),
        children: [
          SvgGroup(
            id: 'inner_text',
            style: SvgStyle(fillColor: (0, 0, 0, 1)),
            children: [
              SvgGroup(
                style: SvgStyle(fillColor: (0, 0, 0, 1)),
                children: [
                  SvgPath(
                    style: SvgStyle(fillColor: (1, 1, 1, 1)),
                    commands: [SvgMoveTo(x: 0, y: 0), SvgLineTo(x: 24, y: 24)],
                  ),
                ],
              ),
            ],
          ),
        ],
      );
      final code = SvgGenerator(doc, 'assets/icons/semantic.svg').generateWidgetClass();

      expect(
        code,
        allOf(
          contains('final Color? innerTextColor;'),
          contains('SVG id `inner_text`'),
          isNot(contains('final Color? color1;')),
        ),
      );
    });

    test('when a logo has outline and inner text groups, it should emit only their semantic colors', () {
      final parsed = SvgParser.parse('''
<svg id="Layer_1" viewBox="0 0 40 20">
  <g id="Logo">
    <g id="Outline" opacity="0.8">
      <path fill="#1E1E1E" d="M0 0L20 0L20 20L0 20Z"/>
      <path fill="#1E1E1E" d="M20 0L40 0L40 20L20 20Z"/>
    </g>
    <g id="Inner_text">
      <g><path fill="#FFFFFF" d="M4 4L36 4L36 16L4 16Z"/></g>
    </g>
  </g>
</svg>
''');
      final code = SvgGenerator(parsed.document, 'assets/logos/google_maps.svg').generateWidgetClass();

      expect(
        code,
        allOf(
          contains('final Color? outlineColor;'),
          contains('outlineColor ?? const Color(0xff1e1e1e)'),
          contains('_dotdartApplyOpacity(outlineColor, 0.8)'),
          contains('final Color? innerTextColor;'),
          contains('innerTextColor ?? const Color(0xffffffff)'),
          isNot(contains('final Color? color1;')),
        ),
      );
    });

    test('when named scopes share a color, it should keep their colors independently customizable', () {
      const doc = SvgDocument(
        viewBox: SvgViewBox(minX: 0, minY: 0, width: 24, height: 24),
        children: [
          SvgPath(
            id: 'outline',
            style: SvgStyle(fillColor: (0, 0, 0, 1)),
            commands: [SvgMoveTo(x: 0, y: 0), SvgLineTo(x: 12, y: 12)],
          ),
          SvgPath(
            id: 'background',
            style: SvgStyle(fillColor: (0, 0, 0, 1)),
            commands: [SvgMoveTo(x: 12, y: 12), SvgLineTo(x: 24, y: 24)],
          ),
        ],
      );
      final code = SvgGenerator(doc, 'assets/icons/semantic.svg').generateWidgetClass();

      expect(code, allOf(contains('outlineColor'), contains('backgroundColor')));
    });

    test('when a named scope has multiple colors, it should number colors within that scope', () {
      const doc = SvgDocument(
        viewBox: SvgViewBox(minX: 0, minY: 0, width: 24, height: 24),
        children: [
          SvgGroup(
            id: 'artwork',
            style: SvgStyle(),
            children: [
              SvgPath(
                style: SvgStyle(fillColor: (1, 0, 0, 1)),
                commands: [SvgMoveTo(x: 0, y: 0), SvgLineTo(x: 12, y: 12)],
              ),
              SvgPath(
                style: SvgStyle(fillColor: (0, 0, 1, 1)),
                commands: [SvgMoveTo(x: 12, y: 12), SvgLineTo(x: 24, y: 24)],
              ),
            ],
          ),
        ],
      );
      final code = SvgGenerator(doc, 'assets/icons/semantic.svg').generateWidgetClass();

      expect(code, allOf(contains('artworkColor1'), contains('artworkColor2')));
    });

    test('when an id already ends in color, it should append the color suffix only once', () {
      const doc = SvgDocument(
        viewBox: SvgViewBox(minX: 0, minY: 0, width: 24, height: 24),
        children: [
          SvgPath(
            id: 'outline-color',
            style: SvgStyle(fillColor: (0, 0, 0, 1)),
            commands: [SvgMoveTo(x: 0, y: 0), SvgLineTo(x: 24, y: 24)],
          ),
        ],
      );
      final code = SvgGenerator(doc, 'assets/icons/semantic.svg').generateWidgetClass();

      expect(code, allOf(contains('outlineColor'), isNot(contains('outlineColorColor'))));
    });

    test('when a camel-case id already ends in Color, it should preserve camel case and append nothing', () {
      const doc = SvgDocument(
        viewBox: SvgViewBox(minX: 0, minY: 0, width: 24, height: 24),
        children: [
          SvgPath(
            id: 'outlineColor',
            style: SvgStyle(fillColor: (0, 0, 0, 1)),
            commands: [SvgMoveTo(x: 0, y: 0), SvgLineTo(x: 24, y: 24)],
          ),
        ],
      );
      final code = SvgGenerator(doc, 'assets/icons/semantic.svg').generateWidgetClass();

      expect(code, allOf(contains('final Color? outlineColor;'), isNot(contains('outlineColorColor'))));
    });

    test('when distinct ids normalize to one Dart name, it should suffix the later color name', () {
      const doc = SvgDocument(
        viewBox: SvgViewBox(minX: 0, minY: 0, width: 24, height: 24),
        children: [
          SvgPath(
            id: 'inner-text',
            style: SvgStyle(fillColor: (0, 0, 0, 1)),
            commands: [SvgMoveTo(x: 0, y: 0), SvgLineTo(x: 12, y: 12)],
          ),
          SvgPath(
            id: 'inner_text',
            style: SvgStyle(fillColor: (1, 1, 1, 1)),
            commands: [SvgMoveTo(x: 12, y: 12), SvgLineTo(x: 24, y: 24)],
          ),
        ],
      );
      final code = SvgGenerator(doc, 'assets/icons/semantic.svg').generateWidgetClass();

      expect(code, allOf(contains('innerTextColor;'), contains('innerTextColor2;')));
    });

    test('when unnamed drawables repeat a color, it should retain one numeric fallback color', () {
      const doc = SvgDocument(
        viewBox: SvgViewBox(minX: 0, minY: 0, width: 24, height: 24),
        children: [
          SvgGroup(
            id: 'group-only',
            style: SvgStyle(fillColor: (1, 0, 0, 1)),
            children: [],
          ),
          SvgPath(
            style: SvgStyle(fillColor: (0, 0, 0, 1)),
            commands: [SvgMoveTo(x: 0, y: 0), SvgLineTo(x: 12, y: 12)],
          ),
          SvgPath(
            style: SvgStyle(fillColor: (0, 0, 0, 1)),
            commands: [SvgMoveTo(x: 12, y: 12), SvgLineTo(x: 24, y: 24)],
          ),
        ],
      );
      final code = SvgGenerator(doc, 'assets/icons/semantic.svg').generateWidgetClass();

      expect(
        code,
        allOf(contains('final Color? color1;'), isNot(contains('color2')), isNot(contains('groupOnlyColor'))),
      );
    });

    test('when sibling groups contain paths, it should draw every emitted path field once', () {
      const doc = SvgDocument(
        viewBox: SvgViewBox(minX: 0, minY: 0, width: 24, height: 24),
        children: [
          SvgGroup(
            style: SvgStyle(),
            children: [
              SvgPath(
                style: SvgStyle(fillColor: (0, 0, 0, 1)),
                commands: [SvgMoveTo(x: 0, y: 0), SvgLineTo(x: 12, y: 12)],
              ),
            ],
          ),
          SvgGroup(
            style: SvgStyle(),
            children: [
              SvgPath(
                style: SvgStyle(fillColor: (1, 1, 1, 1)),
                commands: [SvgMoveTo(x: 12, y: 12), SvgLineTo(x: 24, y: 24)],
              ),
            ],
          ),
        ],
      );
      final code = SvgGenerator(doc, 'assets/icons/groups.svg').generateWidgetClass();

      expect(
        (
          RegExp(r'canvas\.drawPath\(__path0,').allMatches(code).length,
          RegExp(r'canvas\.drawPath\(__path1,').allMatches(code).length,
        ),
        (1, 1),
      );
    });

    test('when sibling groups contain every geometry type, it should draw each matching field', () {
      const black = SvgStyle(fillColor: (0, 0, 0, 1), strokeColor: (0, 0, 0, 1));
      const doc = SvgDocument(
        viewBox: SvgViewBox(minX: 0, minY: 0, width: 24, height: 24),
        children: [
          SvgGroup(
            style: SvgStyle(),
            children: [
              SvgRect(style: black, width: 2, height: 2),
              SvgCircle(style: black, r: 1),
              SvgLine(style: black, x2: 2, y2: 2),
              SvgPolygon(style: black, points: [(0, 0), (2, 0), (1, 2)]),
            ],
          ),
          SvgGroup(
            style: SvgStyle(),
            children: [
              SvgRect(style: black, x: 3, width: 2, height: 2),
              SvgEllipse(style: black, cx: 4, cy: 4, rx: 2, ry: 1),
              SvgLine(style: black, x1: 3, y1: 3, x2: 5, y2: 5),
              SvgPolyline(style: black, points: [(3, 3), (5, 3), (4, 5)]),
            ],
          ),
        ],
      );
      final code = SvgGenerator(doc, 'assets/icons/groups.svg').generateWidgetClass();

      expect(
        (
          code.contains('canvas.drawRect(_rect0'),
          code.contains('canvas.drawRect(_rect1'),
          code.contains('canvas.drawOval(_ellipseRect0'),
          code.contains('canvas.drawOval(_ellipseRect1'),
          code.contains('canvas.drawPath(__linePath0'),
          code.contains('canvas.drawPath(__linePath1'),
          code.contains('canvas.drawPath(__polyPath0'),
          code.contains('canvas.drawPath(__polyPath1'),
        ),
        (true, true, true, true, true, true, true, true),
      );
    });

    test('when generating code with the sizing logic, it should use the shared SVG sizing mixin', () {
      const doc = SvgDocument(viewBox: SvgViewBox(minX: 0, minY: 0, width: 24, height: 24), children: []);
      final generator = SvgGenerator(doc, 'assets/icons/icon.svg');
      final code = generator.generateWidgetClass();

      expect(
        code,
        allOf(
          contains('with _DotdartSvgSizing'),
          contains('double? get svgWidgetWidth => width;'),
          contains('double get svgNativeWidth => _Icon._svgWidth;'),
          contains('Widget buildPainter({required double width, required double height})'),
          isNot(contains('Size _defaultSizeFor')),
          isNot(contains('Widget build(BuildContext context)')),
        ),
      );
    });

    test('when generating code, it should be valid Dart', () {
      const doc = SvgDocument(
        viewBox: SvgViewBox(minX: 0, minY: 0, width: 24, height: 24),
        children: [
          SvgPath(
            style: SvgStyle(fillColor: (0, 0, 0, 1)),
            commands: [SvgMoveTo(x: 0, y: 0), SvgLineTo(x: 24, y: 24), SvgClosePath()],
          ),
        ],
      );
      final generator = SvgGenerator(doc, 'assets/icons/arrow.svg');
      final code = generator.generateWidgetClass();

      expect((code.isNotEmpty, code.runes.length > 1000), (true, true));
    });

    test('when getting params, it should include standard constructor parameters', () {
      const doc = SvgDocument(viewBox: SvgViewBox(minX: 0, minY: 0, width: 24, height: 24), children: []);
      final generator = SvgGenerator(doc, 'assets/icons/icon.svg');
      final params = generator.params;

      expect(params.any((p) => p.name == 'key' && p.type == 'Key?'), isTrue);
    });

    test('when getting params, it should include width and height', () {
      const doc = SvgDocument(viewBox: SvgViewBox(minX: 0, minY: 0, width: 24, height: 24), children: []);
      final generator = SvgGenerator(doc, 'assets/icons/icon.svg');
      final params = generator.params;

      expect(params.any((p) => p.name == 'width' && p.type == 'double?'), isTrue);
      expect(params.any((p) => p.name == 'height' && p.type == 'double?'), isTrue);
    });

    test('when getting params, it should include color props for each unique color', () {
      const doc = SvgDocument(
        viewBox: SvgViewBox(minX: 0, minY: 0, width: 24, height: 24),
        children: [
          SvgPath(
            style: SvgStyle(fillColor: (0, 0, 0, 1)),
            commands: [SvgMoveTo(x: 0, y: 0), SvgLineTo(x: 24, y: 24)],
          ),
        ],
      );
      final generator = SvgGenerator(doc, 'assets/icons/icon.svg');
      final params = generator.params;

      expect(params.any((p) => p.name == 'color1' && p.type == 'Color?'), isTrue);
    });

    test('when getting semantic color params, it should keep accessor and widget constructor names in parity', () {
      const doc = SvgDocument(
        viewBox: SvgViewBox(minX: 0, minY: 0, width: 24, height: 24),
        children: [
          SvgPath(
            id: 'outline',
            style: SvgStyle(fillColor: (0, 0, 0, 1)),
            commands: [SvgMoveTo(x: 0, y: 0), SvgLineTo(x: 24, y: 24)],
          ),
        ],
      );
      final generator = SvgGenerator(doc, 'assets/icons/icon.svg');
      final semanticParams = generator.params
          .where((param) => param.type == 'Color?')
          .map((param) => param.name)
          .toList();
      final code = generator.generateWidgetClass();

      expect(
        semanticParams.length == 1 && semanticParams.single == 'outlineColor' && code.contains('this.outlineColor,'),
        isTrue,
      );
    });

    test('when getting params, it should not include color2 when colors are deduplicated', () {
      const doc = SvgDocument(
        viewBox: SvgViewBox(minX: 0, minY: 0, width: 24, height: 24),
        children: [
          SvgPath(
            style: SvgStyle(fillColor: (0, 0, 0, 1)),
            commands: [SvgMoveTo(x: 0, y: 0), SvgLineTo(x: 24, y: 24)],
          ),
        ],
      );
      final generator = SvgGenerator(doc, 'assets/icons/icon.svg');
      final params = generator.params;

      expect(params.any((p) => p.name == 'color2'), isFalse);
    });

    test('when getting params, it should include maintainAspectRatio as a bool defaulting to true', () {
      const doc = SvgDocument(viewBox: SvgViewBox(minX: 0, minY: 0, width: 24, height: 24), children: []);
      final generator = SvgGenerator(doc, 'assets/icons/icon.svg');
      final params = generator.params;

      expect(
        params.any((p) => p.name == 'maintainAspectRatio' && p.type == 'bool' && p.defaultValue == 'true'),
        isTrue,
      );
    });

    test('when generating source, it should emit the maintainAspectRatio field declaration in SVG widgets', () {
      const doc = SvgDocument(viewBox: SvgViewBox(minX: 0, minY: 0, width: 24, height: 24), children: []);
      final generator = SvgGenerator(doc, 'assets/icons/icon.svg');
      final code = generator.generateWidgetClass();

      expect(code, contains('final bool maintainAspectRatio;'));
    });

    test('when generating source, it should emit the svgMaintainAspectRatio getter override in SVG widgets', () {
      const doc = SvgDocument(viewBox: SvgViewBox(minX: 0, minY: 0, width: 24, height: 24), children: []);
      final generator = SvgGenerator(doc, 'assets/icons/icon.svg');
      final code = generator.generateWidgetClass();

      expect(code, contains('bool get svgMaintainAspectRatio => maintainAspectRatio;'));
    });

    test('when generating source, it should include maintainAspectRatio = true in the widget constructor', () {
      const doc = SvgDocument(viewBox: SvgViewBox(minX: 0, minY: 0, width: 24, height: 24), children: []);
      final generator = SvgGenerator(doc, 'assets/icons/icon.svg');
      final code = generator.generateWidgetClass();

      expect(code, contains('this.maintainAspectRatio = true'));
    });

    test(
      'when generating code with a clip path containing a rect, it should emit a static final Path __clip field',
      () {
        const doc = SvgDocument(
          viewBox: SvgViewBox(minX: 0, minY: 0, width: 28, height: 20),
          children: [
            SvgGroup(
              style: SvgStyle(clipPathId: 'c'),
              children: [
                SvgPath(
                  style: SvgStyle(fillColor: (0, 0, 0, 1)),
                  commands: [SvgMoveTo(x: 0, y: 0), SvgLineTo(x: 28, y: 20)],
                ),
              ],
            ),
          ],
          clipPaths: {
            'c': SvgClipPath(
              id: 'c',
              children: [SvgRect(style: SvgStyle(), x: 0, y: 0, width: 28, height: 20)],
            ),
          },
        );
        final generator = SvgGenerator(doc, 'assets/icons/clip.svg');
        final code = generator.generateWidgetClass();

        expect(code, contains('static final Path __clip0 = Path()'));
      },
    );

    test(
      'when generating code with a clip path containing a rect, it should emit addRect with the rect dimensions',
      () {
        const doc = SvgDocument(
          viewBox: SvgViewBox(minX: 0, minY: 0, width: 28, height: 20),
          children: [
            SvgGroup(
              style: SvgStyle(clipPathId: 'c'),
              children: [
                SvgPath(
                  style: SvgStyle(fillColor: (0, 0, 0, 1)),
                  commands: [SvgMoveTo(x: 0, y: 0), SvgLineTo(x: 28, y: 20)],
                ),
              ],
            ),
          ],
          clipPaths: {
            'c': SvgClipPath(
              id: 'c',
              children: [SvgRect(style: SvgStyle(), x: 0, y: 0, width: 28, height: 20)],
            ),
          },
        );
        final generator = SvgGenerator(doc, 'assets/icons/clip.svg');
        final code = generator.generateWidgetClass();

        expect(code, contains('..addRect(const Rect.fromLTWH(0, 0, 28, 20))'));
      },
    );

    test('when generating a rounded rect clip path, it should emit a non-constant RRect', () {
      const doc = SvgDocument(
        viewBox: SvgViewBox(minX: 0, minY: 0, width: 28, height: 20),
        children: [
          SvgGroup(
            style: SvgStyle(clipPathId: 'c'),
            children: [
              SvgPath(
                style: SvgStyle(fillColor: (0, 0, 0, 1)),
                commands: [SvgMoveTo(x: 0, y: 0), SvgLineTo(x: 28, y: 20)],
              ),
            ],
          ),
        ],
        clipPaths: {
          'c': SvgClipPath(
            id: 'c',
            children: [SvgRect(style: SvgStyle(), x: 0, y: 0, width: 28, height: 20, rx: 4, ry: 4)],
          ),
        },
      );
      final generator = SvgGenerator(doc, 'assets/icons/clip.svg');
      final code = generator.generateWidgetClass();

      expect(
        code,
        allOf(
          contains('..addRRect(RRect.fromRectAndRadius('),
          contains('const Rect.fromLTWH(0, 0, 28, 20),'),
        ),
      );
    });

    test('when generating transformed nested clip shapes, it should compose their transforms in source order', () {
      const doc = SvgDocument(
        viewBox: SvgViewBox(minX: 0, minY: 0, width: 20, height: 20),
        children: [],
        clipPaths: {
          'clip': SvgClipPath(
            id: 'clip',
            children: [
              SvgGroup(
                style: SvgStyle(),
                transform: [SvgTranslate(tx: 2, ty: 3)],
                children: [
                  SvgRect(
                    style: SvgStyle(),
                    transform: [SvgRotate(angle: -90, cx: 7.5, cy: 11.5)],
                    width: 4,
                    height: 6,
                  ),
                ],
              ),
            ],
          ),
        },
      );
      final code = SvgGenerator(doc, 'assets/icons/transformed-clip.svg').generateWidgetClass();

      expect(
        code,
        allOf(
          contains('path.addPath('),
          contains('Matrix4.identity()'),
          contains('..translateByDouble(2, 3, 0, 1)'),
          contains('..translateByDouble(7.5, 11.5, 0, 1)'),
          contains('..rotateZ(-90 * math.pi / 180)'),
          contains('..translateByDouble(-7.5, -11.5, 0, 1)'),
        ),
      );
    });

    test(
      'when generating circle and ellipse clip paths, it should emit non-constant Rect factories with constant centers',
      () {
        const doc = SvgDocument(
          viewBox: SvgViewBox(minX: 0, minY: 0, width: 40, height: 20),
          children: [
            SvgGroup(
              style: SvgStyle(clipPathId: 'circle-clip'),
              children: [
                SvgRect(style: SvgStyle(fillColor: (0, 0, 0, 1)), width: 20, height: 20),
              ],
            ),
            SvgGroup(
              style: SvgStyle(clipPathId: 'ellipse-clip'),
              children: [
                SvgRect(style: SvgStyle(fillColor: (0, 0, 0, 1)), x: 20, width: 20, height: 20),
              ],
            ),
          ],
          clipPaths: {
            'circle-clip': SvgClipPath(
              id: 'circle-clip',
              children: [SvgCircle(style: SvgStyle(), cx: 10, cy: 10, r: 8)],
            ),
            'ellipse-clip': SvgClipPath(
              id: 'ellipse-clip',
              children: [SvgEllipse(style: SvgStyle(), cx: 30, cy: 10, rx: 8, ry: 5)],
            ),
          },
        );
        final generator = SvgGenerator(doc, 'assets/icons/oval-clip.svg');
        final code = generator.generateWidgetClass();

        expect(
          code,
          allOf(
            contains('..addOval(Rect.fromCircle(center: const Offset(10, 10), radius: 8))'),
            contains('..addOval(Rect.fromCenter(center: const Offset(30, 10), width: 16, height: 10))'),
            isNot(contains('..addOval(const Rect.fromCircle(')),
            isNot(contains('..addOval(const Rect.fromCenter(')),
          ),
        );
      },
    );

    test('when generating code with a clipped group, it should emit canvas.clipPath in paint()', () {
      const doc = SvgDocument(
        viewBox: SvgViewBox(minX: 0, minY: 0, width: 28, height: 20),
        children: [
          SvgGroup(
            style: SvgStyle(clipPathId: 'c'),
            children: [
              SvgPath(
                style: SvgStyle(fillColor: (0, 0, 0, 1)),
                commands: [SvgMoveTo(x: 0, y: 0), SvgLineTo(x: 28, y: 20)],
              ),
            ],
          ),
        ],
        clipPaths: {
          'c': SvgClipPath(
            id: 'c',
            children: [SvgRect(style: SvgStyle(), x: 0, y: 0, width: 28, height: 20)],
          ),
        },
      );
      final generator = SvgGenerator(doc, 'assets/icons/clip.svg');
      final code = generator.generateWidgetClass();

      expect(code, contains('canvas.clipPath(__clip0)'));
    });

    test('when generating code with a clipped group, it should emit canvas.save before the clip', () {
      const doc = SvgDocument(
        viewBox: SvgViewBox(minX: 0, minY: 0, width: 28, height: 20),
        children: [
          SvgGroup(
            style: SvgStyle(clipPathId: 'c'),
            children: [
              SvgPath(
                style: SvgStyle(fillColor: (0, 0, 0, 1)),
                commands: [SvgMoveTo(x: 0, y: 0), SvgLineTo(x: 28, y: 20)],
              ),
            ],
          ),
        ],
        clipPaths: {
          'c': SvgClipPath(
            id: 'c',
            children: [SvgRect(style: SvgStyle(), x: 0, y: 0, width: 28, height: 20)],
          ),
        },
      );
      final generator = SvgGenerator(doc, 'assets/icons/clip.svg');
      final code = generator.generateWidgetClass();

      expect(code, contains('canvas.save()'));
    });

    test('when generating code with a clipped group, it should emit canvas.restore after the clipped content', () {
      const doc = SvgDocument(
        viewBox: SvgViewBox(minX: 0, minY: 0, width: 28, height: 20),
        children: [
          SvgGroup(
            style: SvgStyle(clipPathId: 'c'),
            children: [
              SvgPath(
                style: SvgStyle(fillColor: (0, 0, 0, 1)),
                commands: [SvgMoveTo(x: 0, y: 0), SvgLineTo(x: 28, y: 20)],
              ),
            ],
          ),
        ],
        clipPaths: {
          'c': SvgClipPath(
            id: 'c',
            children: [SvgRect(style: SvgStyle(), x: 0, y: 0, width: 28, height: 20)],
          ),
        },
      );
      final generator = SvgGenerator(doc, 'assets/icons/clip.svg');
      final code = generator.generateWidgetClass();

      expect(code, contains('canvas.restore()'));
    });

    test('when generating code with a clipped group and a transform, it should emit canvas.save', () {
      const doc = SvgDocument(
        viewBox: SvgViewBox(minX: 0, minY: 0, width: 100, height: 100),
        children: [
          SvgGroup(
            style: SvgStyle(clipPathId: 'c'),
            transform: [SvgTranslate(tx: 10, ty: 20)],
            children: [
              SvgPath(
                style: SvgStyle(fillColor: (0, 0, 0, 1)),
                commands: [SvgMoveTo(x: 0, y: 0), SvgLineTo(x: 10, y: 10)],
              ),
            ],
          ),
        ],
        clipPaths: {
          'c': SvgClipPath(
            id: 'c',
            children: [SvgRect(style: SvgStyle(), x: 0, y: 0, width: 100, height: 100)],
          ),
        },
      );
      final generator = SvgGenerator(doc, 'assets/icons/clip.svg');
      final code = generator.generateWidgetClass();

      expect(code, contains('canvas.save()'));
    });

    test('when generating code with a clipped group and a transform, it should emit the transform before the clip', () {
      const doc = SvgDocument(
        viewBox: SvgViewBox(minX: 0, minY: 0, width: 100, height: 100),
        children: [
          SvgGroup(
            style: SvgStyle(clipPathId: 'c'),
            transform: [SvgTranslate(tx: 10, ty: 20)],
            children: [
              SvgPath(
                style: SvgStyle(fillColor: (0, 0, 0, 1)),
                commands: [SvgMoveTo(x: 0, y: 0), SvgLineTo(x: 10, y: 10)],
              ),
            ],
          ),
        ],
        clipPaths: {
          'c': SvgClipPath(
            id: 'c',
            children: [SvgRect(style: SvgStyle(), x: 0, y: 0, width: 100, height: 100)],
          ),
        },
      );
      final generator = SvgGenerator(doc, 'assets/icons/clip.svg');
      final code = generator.generateWidgetClass();

      expect(code, contains('canvas.translate(10, 20)'));
    });

    test(
      'when generating code with a clipped group and a transform, it should emit canvas.clipPath after the transform',
      () {
        const doc = SvgDocument(
          viewBox: SvgViewBox(minX: 0, minY: 0, width: 100, height: 100),
          children: [
            SvgGroup(
              style: SvgStyle(clipPathId: 'c'),
              transform: [SvgTranslate(tx: 10, ty: 20)],
              children: [
                SvgPath(
                  style: SvgStyle(fillColor: (0, 0, 0, 1)),
                  commands: [SvgMoveTo(x: 0, y: 0), SvgLineTo(x: 10, y: 10)],
                ),
              ],
            ),
          ],
          clipPaths: {
            'c': SvgClipPath(
              id: 'c',
              children: [SvgRect(style: SvgStyle(), x: 0, y: 0, width: 100, height: 100)],
            ),
          },
        );
        final generator = SvgGenerator(doc, 'assets/icons/clip.svg');
        final code = generator.generateWidgetClass();

        expect(code, contains('canvas.clipPath(__clip0)'));
      },
    );

    test('when generating code with a clipped group and a transform, it should emit canvas.restore', () {
      const doc = SvgDocument(
        viewBox: SvgViewBox(minX: 0, minY: 0, width: 100, height: 100),
        children: [
          SvgGroup(
            style: SvgStyle(clipPathId: 'c'),
            transform: [SvgTranslate(tx: 10, ty: 20)],
            children: [
              SvgPath(
                style: SvgStyle(fillColor: (0, 0, 0, 1)),
                commands: [SvgMoveTo(x: 0, y: 0), SvgLineTo(x: 10, y: 10)],
              ),
            ],
          ),
        ],
        clipPaths: {
          'c': SvgClipPath(
            id: 'c',
            children: [SvgRect(style: SvgStyle(), x: 0, y: 0, width: 100, height: 100)],
          ),
        },
      );
      final generator = SvgGenerator(doc, 'assets/icons/clip.svg');
      final code = generator.generateWidgetClass();

      expect(code, contains('canvas.restore()'));
    });

    test('when generating code with an evenodd clip-rule, it should emit PathFillType.evenOdd on the clip path', () {
      const doc = SvgDocument(
        viewBox: SvgViewBox(minX: 0, minY: 0, width: 28, height: 20),
        children: [],
        clipPaths: {
          'c': SvgClipPath(
            id: 'c',
            clipRule: SvgFillRule.evenodd,
            children: [SvgRect(style: SvgStyle(), x: 0, y: 0, width: 28, height: 20)],
          ),
        },
      );
      final generator = SvgGenerator(doc, 'assets/icons/clip_evenodd.svg');
      final code = generator.generateWidgetClass();

      expect(code, contains('..fillType = PathFillType.evenOdd'));
    });

    test('when generating code with a clip-path on an individual path, it should emit canvas.save before the draw', () {
      const doc = SvgDocument(
        viewBox: SvgViewBox(minX: 0, minY: 0, width: 28, height: 20),
        children: [
          SvgPath(
            style: SvgStyle(fillColor: (0, 0, 0, 1), clipPathId: 'c'),
            commands: [SvgMoveTo(x: 0, y: 0), SvgLineTo(x: 28, y: 20)],
          ),
        ],
        clipPaths: {
          'c': SvgClipPath(
            id: 'c',
            children: [SvgRect(style: SvgStyle(), x: 0, y: 0, width: 28, height: 20)],
          ),
        },
      );
      final generator = SvgGenerator(doc, 'assets/icons/clip_path.svg');
      final code = generator.generateWidgetClass();

      expect(code, contains('canvas.save()'));
    });

    test(
      'when generating code with a clip-path on an individual path, it should emit canvas.clipPath before the draw',
      () {
        const doc = SvgDocument(
          viewBox: SvgViewBox(minX: 0, minY: 0, width: 28, height: 20),
          children: [
            SvgPath(
              style: SvgStyle(fillColor: (0, 0, 0, 1), clipPathId: 'c'),
              commands: [SvgMoveTo(x: 0, y: 0), SvgLineTo(x: 28, y: 20)],
            ),
          ],
          clipPaths: {
            'c': SvgClipPath(
              id: 'c',
              children: [SvgRect(style: SvgStyle(), x: 0, y: 0, width: 28, height: 20)],
            ),
          },
        );
        final generator = SvgGenerator(doc, 'assets/icons/clip_path.svg');
        final code = generator.generateWidgetClass();

        expect(code, contains('canvas.clipPath(__clip0)'));
      },
    );

    test(
      'when generating code with a clip-path on an individual path, it should emit canvas.drawPath for the content',
      () {
        const doc = SvgDocument(
          viewBox: SvgViewBox(minX: 0, minY: 0, width: 28, height: 20),
          children: [
            SvgPath(
              style: SvgStyle(fillColor: (0, 0, 0, 1), clipPathId: 'c'),
              commands: [SvgMoveTo(x: 0, y: 0), SvgLineTo(x: 28, y: 20)],
            ),
          ],
          clipPaths: {
            'c': SvgClipPath(
              id: 'c',
              children: [SvgRect(style: SvgStyle(), x: 0, y: 0, width: 28, height: 20)],
            ),
          },
        );
        final generator = SvgGenerator(doc, 'assets/icons/clip_path.svg');
        final code = generator.generateWidgetClass();

        expect(code, contains('canvas.drawPath'));
      },
    );

    test(
      'when generating code with a clip-path on an individual path, it should emit canvas.restore after the draw',
      () {
        const doc = SvgDocument(
          viewBox: SvgViewBox(minX: 0, minY: 0, width: 28, height: 20),
          children: [
            SvgPath(
              style: SvgStyle(fillColor: (0, 0, 0, 1), clipPathId: 'c'),
              commands: [SvgMoveTo(x: 0, y: 0), SvgLineTo(x: 28, y: 20)],
            ),
          ],
          clipPaths: {
            'c': SvgClipPath(
              id: 'c',
              children: [SvgRect(style: SvgStyle(), x: 0, y: 0, width: 28, height: 20)],
            ),
          },
        );
        final generator = SvgGenerator(doc, 'assets/icons/clip_path.svg');
        final code = generator.generateWidgetClass();

        expect(code, contains('canvas.restore()'));
      },
    );

    test('when generating code with a clip-path on a path and no fill, it should not emit draw calls', () {
      const doc = SvgDocument(
        viewBox: SvgViewBox(minX: 0, minY: 0, width: 28, height: 20),
        children: [
          SvgPath(
            style: SvgStyle(fillColor: null, clipPathId: 'c'),
            commands: [],
          ),
        ],
        clipPaths: {
          'c': SvgClipPath(
            id: 'c',
            children: [SvgRect(style: SvgStyle(), x: 0, y: 0, width: 28, height: 20)],
          ),
        },
      );
      final generator = SvgGenerator(doc, 'assets/icons/clip_nofill.svg');
      final code = generator.generateWidgetClass();

      expect(code, isNot(contains('canvas.drawPath')));
    });
  });
}
