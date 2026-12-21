import 'dart:convert';
import 'dart:io';

import 'package:dotdart/src/models/lottie_shape.dart';
import 'package:dotdart/src/models/lottie_shape_enums.dart';
import 'package:dotdart/src/parsers/lottie_parser.dart';
import 'package:flutter_test/flutter_test.dart';

const _minimalLottie = '''
{
  "v": "5.5.2",
  "fr": 60,
  "ip": 0,
  "op": 60,
  "w": 200,
  "h": 200,
  "nm": "Test Animation",
  "layers": [
    {
      "ty": 4,
      "nm": "Test Layer",
      "ip": 0,
      "op": 60,
      "ks": {
        "o": { "a": 0, "k": 100 },
        "r": { "a": 0, "k": 0 },
        "p": { "a": 0, "k": [100, 100] },
        "a": { "a": 0, "k": [0, 0] },
        "s": { "a": 0, "k": [100, 100] }
      },
      "shapes": [
        {
          "ty": "gr",
          "nm": "Rectangle Group",
          "it": [
            {
              "ty": "rc",
              "nm": "Rectangle",
              "p": { "a": 0, "k": [0, 0] },
              "s": { "a": 0, "k": [100, 50] },
              "r": { "a": 0, "k": 10 },
              "d": 1
            },
            {
              "ty": "fl",
              "nm": "Fill",
              "c": { "a": 0, "k": [1, 0, 0, 1] },
              "o": { "a": 0, "k": 100 },
              "r": 1
            },
            {
              "ty": "st",
              "nm": "Stroke",
              "c": { "a": 0, "k": [0, 0, 1, 1] },
              "o": { "a": 0, "k": 100 },
              "w": { "a": 0, "k": 2 },
              "lc": 2,
              "lj": 2
            },
            {
              "ty": "tr",
              "nm": "Transform",
              "p": { "a": 0, "k": [0, 0] },
              "a": { "a": 0, "k": [0, 0] },
              "s": { "a": 0, "k": [100, 100] },
              "r": { "a": 0, "k": 0 },
              "o": { "a": 0, "k": 100 }
            }
          ]
        }
      ]
    }
  ]
}
''';

void main() {
  test('when a path omits its closed flag, it should keep the stroke open', () {
    final asset = File('example/assets/lotties/stroke_motion.json');
    final layer = LottieParser.parse(asset.readAsStringSync()).animation.layers.single;
    expect(layer.shapeGroups.single.items.whereType<LottiePath>().single.closed, isFalse);
  });

  test('when a stroke starts invisible, it should retain both strokes and their initial values', () {
    final asset = File('example/assets/lotties/stroke_motion.json');
    final layer = LottieParser.parse(asset.readAsStringSync()).animation.layers.single;
    final strokes = layer.shapeGroups.single.items.whereType<LottieStroke>();
    expect(strokes.map((stroke) => (stroke.width, stroke.opacity)), [(0, 0), (12, 100)]);
  });

  test('when a stroke changes color, it should retain its colors and default missing paint opacity to 100', () {
    final asset = File('example/assets/lotties/color_stroke.json');
    final layers = LottieParser.parse(asset.readAsStringSync()).animation.layers;
    final stroke = layers.first.shapeGroups.single.items.whereType<LottieStroke>().single;
    final fill = layers.last.shapeGroups.single.items.whereType<LottieFill>().single;
    expect([stroke.opacity, fill.opacity, stroke.colorR, stroke.colorB], [100, 100, 1, 0]);
  });

  test('when ellipse size changes, it should preserve zero size, easing and independent axes', () {
    final animation = LottieParser.parse(File('example/assets/lotties/ellipse_size.json').readAsStringSync()).animation;
    final shapes = animation.layers.map((layer) => layer.shapeGroups.single.items.whereType<LottieEllipse>().single);
    expect(
      [
        for (final shape in shapes)
          (
            shape.width,
            shape.height,
            shape.animatedWidth?.keyframes.first.outX,
            shape.animatedWidth?.keyframes[1].start,
            shape.animatedHeight?.keyframes[1].start,
          ),
      ],
      [(0, 0, 0.4, 44, 44), (12, 44, null, 44, 12)],
    );
  });

  test('when a stroke has fixed dash lengths and an animated offset, it should retain both', () {
    final asset = File('example/assets/lotties/dashed_line.json');
    final layer = LottieParser.parse(asset.readAsStringSync()).animation.layers.single;
    final stroke = layer.shapeGroups.expand((group) => group.items).whereType<LottieStroke>().single;
    expect(
      [stroke.dashLengths, stroke.dashOffset?.keyframes.map((frame) => frame.start).toList()],
      [
        [10, 10],
        [0, 10],
      ],
    );
  });

  group('LottieParser', () {
    test('when a gradient has independent opacity stops, it should merge them into its color stops', () {
      final animation = LottieParser.parse(File('example/assets/lotties/color_fills.json').readAsStringSync())
          .animation;
      final palette = animation.layers.single.shapeGroups.last.items.whereType<LottieFill>().single.palette!;
      expect(
        [palette.stops, palette.poses.single.start],
        [
          [0, 0.5, 1],
          [0xff000000, 0x80000000, 0],
        ],
      );
    });

    test('when a gradient endpoint is animated, it should identify the unsupported property', () {
      final raw = _minimalLottie.replaceFirst('"ty": "fl",', '''
        "ty": "gf", "t":1, "g":{"p":2,"k":{"k":[0,0,0,0,1,1,1,1]}},
        "s":{"a":1,"k":[]}, "e":{"k":[10,0]},''');
      expect(
        () => LottieParser.parse(raw),
        throwsA(
          isA<DotdartUnsupportedFeatureException>().having(
            (e) => e.message,
            'message',
            contains(r'$.layers[0].shapes.it[0].it[1].s'),
          ),
        ),
      );
    });
    test('when a path has animated geometry, it should preserve its poses without warnings', () {
      final result = LottieParser.parse(
        File('test/fixtures/generated_consumer/assets/lotties/path_morph.json').readAsStringSync(),
      );
      expect(result.warnings, isEmpty);
    });

    test('when path poses use modern start values, it should retain their timing and handles', () {
      final fixture = _AnimatedPathFixture();
      final path = fixture.parse();
      expect(
        [
          path.keyframes.length,
          path.keyframes[1].timing.time,
          path.keyframes[1].start.vertices.first,
          path.keyframes.first.start.outTangents.first,
          path.hasAnimatedGeometry,
        ],
        [
          3,
          30,
          [50, 10],
          [5, -10],
          true,
        ],
      );
    });

    test('when a legacy terminal frame has no pose, it should use the previous end pose', () {
      final fixture = _AnimatedPathFixture();
      fixture.frame(1)['e'] = fixture.frame(2).remove('s');
      expect(fixture.parse().keyframes.last.start.vertices.first, [10, 10]);
    });

    test('when a hold terminal frame has no pose, it should retain the previous start pose', () {
      final fixture = _AnimatedPathFixture();
      fixture.frame(1)['h'] = 1;
      fixture.frame(2).remove('s');
      expect(fixture.parse().keyframes.last.start.vertices.first, [50, 10]);
    });

    test('when both next start and legacy end exist, it should prefer the next start pose', () {
      final fixture = _AnimatedPathFixture();
      fixture.frame(0)['e'] = fixture.frame(0)['s'];
      expect(fixture.parse().keyframes.first.end.vertices.first, [50, 10]);
    });

    test('when a shape has hold and array easing values, it should preserve both', () {
      final fixture = _AnimatedPathFixture();
      fixture.frame(0)['h'] = 1;
      fixture.frame(0)['o'] = {
        'x': [0.25],
        'y': [-0.5],
      };
      fixture.frame(0)['i'] = {
        'x': [0.75],
        'y': [1.5],
      };
      final timing = fixture.parse().keyframes.first.timing;
      expect((timing.hold, timing.outX, timing.outY, timing.inX, timing.inY), (true, 0.25, -0.5, 0.75, 1.5));
    });

    for (final field in ['v', 'i', 'o']) {
      test('when a path has a malformed $field point, it should report its property location', () {
        final fixture = _AnimatedPathFixture();
        (fixture.pose(0)[field]! as List<Object?>)[0] = [1, 'invalid'];
        expect(
          fixture.parse,
          throwsA(
            isA<DotdartInvalidLottieException>().having(
              (error) => error.message,
              'location',
              contains('ks.k[0].s[0].$field[0][1]'),
            ),
          ),
        );
      });
    }

    test('when a path has mismatched handle counts, it should reject the malformed geometry', () {
      final fixture = _AnimatedPathFixture();
      (fixture.pose(0)['i']! as List<Object?>).removeLast();
      expect(fixture.parse, throwsA(isA<DotdartInvalidLottieException>()));
    });

    for (final change in ['vertex count', 'closed flag']) {
      test('when path keyframes change the $change, it should reject the unsupported topology', () {
        final fixture = _AnimatedPathFixture();
        if (change == 'closed flag') {
          fixture.pose(1)['c'] = false;
        } else {
          for (final field in ['v', 'i', 'o']) {
            (fixture.pose(1)[field]! as List<Object?>).removeLast();
          }
        }
        expect(
          fixture.parse,
          throwsA(
            isA<DotdartUnsupportedFeatureException>().having((error) => error.message, 'location', contains('ks.k[1]')),
          ),
        );
      });
    }

    for (final time in [0, -1]) {
      test('when path keyframe times are not increasing ($time), it should reject the timeline', () {
        final fixture = _AnimatedPathFixture();
        fixture.frame(1)['t'] = time;
        expect(
          fixture.parse,
          throwsA(
            isA<DotdartInvalidLottieException>().having((error) => error.message, 'location', contains('ks.k[1].t')),
          ),
        );
      });
    }

    test('when a terminal path pose is missing, it should report the missing endpoint', () {
      final fixture = _AnimatedPathFixture();
      fixture.frame(2).remove('s');
      expect(
        fixture.parse,
        throwsA(
          isA<DotdartInvalidLottieException>().having((error) => error.message, 'location', contains('ks.k[2].s')),
        ),
      );
    });

    test('when an animated path is trimmed, it should reject stale path metrics', () {
      final fixture = _AnimatedPathFixture();
      fixture.items.add({
        'ty': 'tm',
        's': {'k': 0},
        'e': {'k': 100},
        'o': {'k': 0},
        'm': 1,
      });
      expect(
        fixture.parse,
        throwsA(
          isA<DotdartUnsupportedFeatureException>().having(
            (error) => error.message,
            'feature',
            contains('animated path geometry with a trim path'),
          ),
        ),
      );
    });

    test('when an easing X handle is outside its domain, it should report the exact handle', () {
      final fixture = _AnimatedPathFixture();
      fixture.frame(0)['o'] = {'x': 1.1, 'y': 0};
      expect(
        fixture.parse,
        throwsA(
          isA<DotdartInvalidLottieException>().having((error) => error.message, 'location', contains('ks.k[0].o.x')),
        ),
      );
    });

    test('when nested groups own parent and child paints, it should preserve the original shape hierarchy', () {
      final result = LottieParser.parse(
        File('test/fixtures/generated_consumer/assets/lotties/nested_shape_paints.json').readAsStringSync(),
      );
      final root = result.animation.layers.single.shapeTree!;
      final animatedAncestor = root.items.whereType<LottieGroup>().single;
      final parent = animatedAncestor.items.whereType<LottieGroup>().single;
      final child = parent.items.whereType<LottieGroup>().single;

      expect(
        (
          parent.items.whereType<LottieFill>().single.colorB,
          child.items.whereType<LottieFill>().single.colorR,
          child.items.whereType<LottieRect>().length,
          result.animation.layers.single.shapeGroups.length,
        ),
        (1.0, 1.0, 2, 1),
      );
    });

    test('when precomposition sizes are on layers, it should parse nested alpha mattes', () {
      final result = LottieParser.parse(File('example/assets/lotties/alpha_matte.json').readAsStringSync());
      expect((result.animation.compositions.length, result.warnings.length), (2, 0));
    });

    test('when rectangles move and resize, it should parse both properties without warnings', () {
      final result = LottieParser.parse(File('example/assets/lotties/rectangle_motion.json').readAsStringSync());
      final rect = result.animation.layers.single.shapeGroups.first.items.whereType<LottieRect>().single;
      expect(
        (result.warnings.length, rect.positionX, rect.positionY, rect.animatedHeight!.keyframes[1].start),
        (0, 18, 20, 40),
      );
    });

    test('when only one rectangle axis moves, it should keep the other coordinates constant', () {
      final layer = LottieParser.parse(File('example/assets/lotties/rectangle_motion.json').readAsStringSync())
          .animation
          .layers
          .single;
      final rect = layer.shapeGroups.first.items.whereType<LottieRect>().single;
      expect(
        (
          rect.animatedPositionX,
          rect.animatedWidth,
          rect.animatedPositionY!.keyframes[1].start,
          rect.animatedPositionY!.keyframes[1].hold,
        ),
        (null, null, 32, true),
      );
    });

    test('when a rectangle uses split position axes, it should retain an independent horizontal animation', () {
      const source = '''
      {"w":64,"h":64,"fr":30,"ip":0,"op":31,"layers":[{"ty":4,"shapes":[
        {"ty":"rc","s":{"k":[16,8]},"p":{"s":true,"y":{"k":13},
         "x":{"a":1,"k":[{"t":0,"s":[7]},{"t":30,"s":[22]}]}}},
        {"ty":"fl","c":{"k":[1,0,0]}}
      ]}]}
      ''';
      final shapes = LottieParser.parse(source).animation.layers.single.shapeGroups.single.items;
      final rect = shapes.whereType<LottieRect>().single;
      expect(
        (
          rect.positionX,
          rect.positionY,
          rect.animatedPositionX!.keyframes.last.start,
          rect.animatedPositionY,
          rect.cornerRadius,
        ),
        (7, 13, 22, null, 0),
      );
    });

    test('when rectangle position keyframes are empty, it should identify the invalid property', () {
      const source = '''
      {"w":64,"h":64,"fr":30,"ip":0,"op":31,"layers":[{"ty":4,"shapes":[
        {"ty":"rc","s":{"k":[16,8]},"p":{"a":1,"k":[]}},{"ty":"fl","c":{"k":[1,0,0]}}
      ]}]}
      ''';
      expect(
        () => LottieParser.parse(source),
        throwsA(isA<DotdartInvalidLottieException>().having((e) => e.message, 'message', contains('shapes.it[0].p'))),
      );
    });

    test('when a moving rectangle has a trim path, it should report the unsupported combination', () {
      const source = '''
      {"w":64,"h":64,"fr":30,"ip":0,"op":31,"layers":[{"ty":4,"shapes":[
        {"ty":"rc","s":{"k":[16,8]},"p":{"a":1,"k":[{"t":0,"s":[0,0]},{"t":30,"s":[9,0]}]}},
        {"ty":"st","w":{"k":2},"c":{"k":[1,0,0]}},
        {"ty":"tm","s":{"k":0},"e":{"k":50},"o":{"k":0},"m":1}
      ]}]}
      ''';
      expect(
        () => LottieParser.parse(source),
        throwsA(
          isA<DotdartUnsupportedFeatureException>().having(
            (e) => e.message,
            'message',
            contains('animated rectangle position'),
          ),
        ),
      );
    });

    test('when group transforms and rectangle sizes animate, it should retain only the changing axes', () {
      final layer = LottieParser.parse(File('example/assets/lotties/group_motion.json').readAsStringSync())
          .animation
          .layers
          .single;
      final group = layer.shapeGroups.first;
      final transform = group.ancestorTransforms.single;
      final rect = group.items.whereType<LottieRect>().first;
      expect(
        (
          transform.animatedRotation!.keyframes.last.start,
          transform.animatedScaleY!.keyframes.first.outX,
          rect.animatedWidth,
          rect.animatedHeight!.keyframes.last.start,
        ),
        (90, 0.3, null, 4),
      );
    });

    test('when resizing ellipses share a fill, it should report unsupported compound geometry', () {
      final asset = File('example/assets/lotties/ellipse_size.json');
      final root = jsonDecode(asset.readAsStringSync()) as Map<String, Object?>;
      final layer = (root['layers']! as List<Object?>).first! as Map<String, Object?>;
      final shapes = layer['shapes']! as List<Object?>;
      shapes.insert(0, shapes.first);
      expect(
        () => LottieParser.parse(jsonEncode(root)),
        throwsA(
          isA<DotdartUnsupportedFeatureException>().having(
            (error) => error.message,
            'message',
            contains('animated ellipse size'),
          ),
        ),
      );
    });

    test('when a resizing rectangle shares paint with an ellipse, it should report the unsupported geometry', () {
      final asset = File('example/assets/lotties/group_motion.json');
      final root = jsonDecode(asset.readAsStringSync()) as Map<String, Object?>;
      final layer = (root['layers']! as List<Object?>).single! as Map<String, Object?>;
      final parent = (layer['shapes']! as List<Object?>).first! as Map<String, Object?>;
      final child = (parent['it']! as List<Object?>).first! as Map<String, Object?>;
      (child['it']! as List<Object?>).insert(0, {
        'ty': 'el',
        'p': {
          'k': [0, 0],
        },
        's': {
          'k': [8, 8],
        },
      });
      expect(
        () => LottieParser.parse(jsonEncode(root)),
        throwsA(
          isA<DotdartUnsupportedFeatureException>().having(
            (e) => e.message,
            'message',
            contains('animated rectangle size'),
          ),
        ),
      );
    });

    test('when nested groups move, it should retain inherited paint and animated translation', () {
      final result = LottieParser.parse(File('example/assets/lotties/alpha_matte.json').readAsStringSync());
      final group = result.animation.compositions['inner']!.layers.first.shapeGroups.single;
      final transform = group.items.whereType<LottieGroupTransform>().single;
      expect(
        (
          group.items.whereType<LottieFill>().length,
          transform.scaleX,
          transform.animatedPositionX!.keyframes.last.start,
        ),
        (1, 100.0, 25.0),
      );
    });

    test('when a rotating path shares a fill with a fixed path, it should retain both contours', () {
      final result = LottieParser.parse(File('example/assets/lotties/rotating_cutout.json').readAsStringSync());
      final items = result.animation.layers.single.shapeTree!.items;
      expect(
        (
          items.whereType<LottieGroup>().single.items.whereType<LottiePath>().length,
          items.whereType<LottiePath>().length,
          items.whereType<LottieFill>().single.fillRule,
          result.warnings.length,
        ),
        (1, 1, 2, 0),
      );
    });

    test('when parent and child fills cross an animated nested group, it should reject the lossy paint stack', () {
      final root = jsonDecode(_minimalLottie) as Map<String, Object?>;
      final layer = (root['layers']! as List<Object?>).single! as Map<String, Object?>;
      layer['shapes'] = [
        {
          'ty': 'gr',
          'nm': 'Parent',
          'it': [
            {
              'ty': 'gr',
              'nm': 'Child',
              'it': [
                {
                  'ty': 'rc',
                  'p': {
                    'a': 0,
                    'k': [20, 20],
                  },
                  's': {
                    'a': 0,
                    'k': [20, 20],
                  },
                  'r': {'a': 0, 'k': 0},
                },
                {
                  'ty': 'fl',
                  'c': {
                    'a': 0,
                    'k': [1, 0, 0, 1],
                  },
                  'o': {'a': 0, 'k': 100},
                },
                {
                  'ty': 'tr',
                  'p': {
                    'a': 1,
                    'k': [
                      {
                        't': 0,
                        's': [0, 0],
                        'e': [20, 0],
                      },
                      {
                        't': 30,
                        's': [20, 0],
                      },
                    ],
                  },
                },
              ],
            },
            {
              'ty': 'fl',
              'c': {
                'a': 0,
                'k': [0, 0, 1, 1],
              },
              'o': {'a': 0, 'k': 50},
            },
          ],
        },
      ];

      expect(
        () => LottieParser.parse(jsonEncode(root)),
        throwsA(
          isA<DotdartUnsupportedFeatureException>().having(
            (error) => error.message,
            'message',
            contains('cannot be preserved exactly'),
          ),
        ),
      );
    });

    test('when partial nested-group opacity spans multiple draws, it should reject atomic compositing', () {
      final root = jsonDecode(_minimalLottie) as Map<String, Object?>;
      final layer = (root['layers']! as List<Object?>).single! as Map<String, Object?>;
      layer['shapes'] = [
        {
          'ty': 'gr',
          'nm': 'Parent',
          'it': [
            {
              'ty': 'gr',
              'nm': 'Child',
              'it': [
                {
                  'ty': 'rc',
                  'p': {
                    'a': 0,
                    'k': [20, 20],
                  },
                  's': {
                    'a': 0,
                    'k': [20, 20],
                  },
                  'r': {'a': 0, 'k': 0},
                },
                {
                  'ty': 'rc',
                  'p': {
                    'a': 0,
                    'k': [40, 20],
                  },
                  's': {
                    'a': 0,
                    'k': [20, 20],
                  },
                  'r': {'a': 0, 'k': 0},
                },
                {
                  'ty': 'tr',
                  'o': {'a': 0, 'k': 50},
                },
              ],
            },
            {
              'ty': 'st',
              'c': {
                'a': 0,
                'k': [0, 0, 1, 1],
              },
              'o': {'a': 0, 'k': 100},
              'w': {'a': 0, 'k': 4},
            },
          ],
        },
      ];

      expect(
        () => LottieParser.parse(jsonEncode(root)),
        throwsA(
          isA<DotdartUnsupportedFeatureException>().having(
            (error) => error.message,
            'message',
            contains('partial group opacity'),
          ),
        ),
      );
    });

    test('when partial top-level group opacity spans multiple draws, it should reject atomic compositing', () {
      final root = jsonDecode(_minimalLottie) as Map<String, Object?>;
      final layer = (root['layers']! as List<Object?>).single! as Map<String, Object?>;
      layer['shapes'] = [
        {
          'ty': 'gr',
          'nm': 'Group',
          'it': [
            {
              'ty': 'rc',
              'p': {
                'a': 0,
                'k': [20, 20],
              },
              's': {
                'a': 0,
                'k': [20, 20],
              },
              'r': {'a': 0, 'k': 0},
            },
            {
              'ty': 'rc',
              'p': {
                'a': 0,
                'k': [30, 20],
              },
              's': {
                'a': 0,
                'k': [20, 20],
              },
              'r': {'a': 0, 'k': 0},
            },
            {
              'ty': 'st',
              'c': {
                'a': 0,
                'k': [0, 0, 1, 1],
              },
              'o': {'a': 0, 'k': 100},
              'w': {'a': 0, 'k': 4},
            },
            {
              'ty': 'tr',
              'o': {'a': 0, 'k': 50},
            },
          ],
        },
      ];

      expect(
        () => LottieParser.parse(jsonEncode(root)),
        throwsA(
          isA<DotdartUnsupportedFeatureException>().having(
            (error) => error.message,
            'message',
            contains('partial group opacity'),
          ),
        ),
      );
    });

    test('when a nested trim path would discard a paint, it should reject the lossy paint stack', () {
      final root = jsonDecode(_minimalLottie) as Map<String, Object?>;
      final layer = (root['layers']! as List<Object?>).single! as Map<String, Object?>;
      layer['shapes'] = [
        {
          'ty': 'gr',
          'nm': 'Parent',
          'it': [
            {
              'ty': 'gr',
              'nm': 'Child',
              'it': [
                {
                  'ty': 'rc',
                  'p': {
                    'a': 0,
                    'k': [20, 20],
                  },
                  's': {
                    'a': 0,
                    'k': [20, 20],
                  },
                  'r': {'a': 0, 'k': 0},
                },
                {
                  'ty': 'tm',
                  's': {'a': 0, 'k': 0},
                  'e': {'a': 0, 'k': 100},
                  'o': {'a': 0, 'k': 0},
                  'm': 1,
                },
                {
                  'ty': 'fl',
                  'c': {
                    'a': 0,
                    'k': [1, 0, 0, 1],
                  },
                  'o': {'a': 0, 'k': 100},
                },
              ],
            },
            {
              'ty': 'fl',
              'c': {
                'a': 0,
                'k': [0, 0, 1, 1],
              },
              'o': {'a': 0, 'k': 100},
            },
          ],
        },
      ];

      expect(
        () => LottieParser.parse(jsonEncode(root)),
        throwsA(
          isA<DotdartUnsupportedFeatureException>().having(
            (error) => error.message,
            'message',
            contains('trim paths with a nested paint stack'),
          ),
        ),
      );
    });

    test('when a group position has curved motion, it should preserve travel on an axis with matching endpoints', () {
      final root = jsonDecode(_minimalLottie) as Map<String, Object?>;
      final layer = (root['layers']! as List<Object?>).single! as Map<String, Object?>;
      final group = (layer['shapes']! as List<Object?>).single! as Map<String, Object?>;
      final transform = (group['it']! as List<Object?>).whereType<Map<String, Object?>>().singleWhere(
        (item) => item['ty'] == 'tr',
      );
      transform['p'] = {
        'a': 1,
        'k': [
          {
            't': 0,
            's': [8, 8],
            'to': [0, 48],
            'ti': [0, 48],
          },
          {
            't': 30,
            's': [56, 8],
          },
        ],
      };
      final parsed = LottieParser.parse(jsonEncode(root)).animation.layers.single;
      final samples = parsed.shapeGroups.single.items
          .whereType<LottieGroupTransform>()
          .single
          .animatedPositionY!
          .keyframes
          .first
          .motionSamples;
      expect(samples[samples.length ~/ 2], closeTo(44, 0.02));
    });

    test('when layer and group positions use split axes, it should parse each scalar property independently', () {
      final root = jsonDecode(_minimalLottie) as Map<String, Object?>;
      final layer = (root['layers']! as List<Object?>).single! as Map<String, Object?>;
      final transform = ((layer['shapes']! as List<Object?>).single! as Map<String, Object?>)['it']! as List<Object?>;
      (layer['ks']! as Map<String, Object?>)['p'] = {
        's': true,
        'x': {'a': 0, 'k': 12},
        'y': {
          'a': 1,
          'k': [
            {
              't': 0,
              's': [4],
              'e': [14],
            },
            {
              't': 30,
              's': [14],
            },
          ],
        },
      };
      (transform.last! as Map<String, Object?>)['p'] = {
        's': true,
        'x': {'a': 0, 'k': 3},
        'y': {
          'a': 1,
          'k': [
            {
              't': 0,
              's': [5],
              'e': [15],
            },
            {
              't': 30,
              's': [15],
            },
          ],
        },
      };

      final parsed = LottieParser.parse(jsonEncode(root)).animation.layers.single;
      final groupTransform = parsed.shapeGroups.single.items.whereType<LottieGroupTransform>().single;

      expect(
        (
          parsed.positionX!.staticValue,
          parsed.positionY!.keyframes.last.start,
          groupTransform.positionX,
          groupTransform.animatedPositionY!.keyframes.last.start,
        ),
        (12.0, 14.0, 3.0, 15.0),
      );
    });

    for (final invalid in [0, -1, 'wide', null]) {
      test('when a precomposition width is $invalid, it should reject the invalid layer size', () {
        final root =
            jsonDecode(File('example/assets/lotties/alpha_matte.json').readAsStringSync()) as Map<String, Object?>;
        final layers = root['layers']! as List<Object?>;
        (layers.first! as Map<String, Object?>)['w'] = invalid;
        expect(() => LottieParser.parse(jsonEncode(root)), throwsA(isA<DotdartInvalidLottieException>()));
      });
    }

    for (final mode in [3, 4, 9]) {
      test('when a matte mode is $mode, it should reject unsupported masking', () {
        final root = jsonDecode(_minimalLottie) as Map<String, Object?>;
        final layers = root['layers']! as List<Object?>;
        (layers.first! as Map<String, Object?>)['tt'] = mode;
        expect(() => LottieParser.parse(jsonEncode(root)), throwsA(isA<DotdartUnsupportedFeatureException>()));
      });
    }

    test('when a matte has no preceding layer, it should reject the missing source', () {
      final root = jsonDecode(_minimalLottie) as Map<String, Object?>;
      ((root['layers']! as List<Object?>).first! as Map<String, Object?>)['tt'] = 1;
      expect(() => LottieParser.parse(jsonEncode(root)), throwsA(isA<DotdartUnsupportedFeatureException>()));
    });

    test('when duplicate indexes are used as a parent, it should reject the ambiguous reference', () {
      final root = jsonDecode(_minimalLottie) as Map<String, Object?>;
      root['layers'] = [
        {'ty': 3, 'ind': 1},
        {'ty': 3, 'ind': 1},
        {'ty': 3, 'ind': 2, 'parent': 1},
      ];
      expect(() => LottieParser.parse(jsonEncode(root)), throwsA(isA<DotdartInvalidLottieException>()));
    });

    test('when transforms omit scale and rotation, it should retain their identity defaults', () {
      final root = jsonDecode(_minimalLottie) as Map<String, Object?>;
      final layer = (root['layers']! as List<Object?>).first! as Map<String, Object?>;
      layer['ks'] = <String, Object?>{};
      final result = LottieParser.parse(jsonEncode(root)).animation.layers.single;
      expect((result.rotation, result.scaleX, result.scaleY), (null, null, null));
    });

    test('when a matte source has an unsupported layer type, it should reject instead of changing the pairing', () {
      final root = jsonDecode(_minimalLottie) as Map<String, Object?>;
      root['layers'] = [
        {'ty': 2},
        {'ty': 4, 'tt': 1},
      ];
      expect(() => LottieParser.parse(jsonEncode(root)), throwsA(isA<DotdartUnsupportedFeatureException>()));
    });

    test('when a matte source is itself masked, it should reject the unsupported chain', () {
      final root = jsonDecode(_minimalLottie) as Map<String, Object?>;
      root['layers'] = [
        {'ty': 4},
        {'ty': 4, 'tt': 1},
        {'ty': 4, 'tt': 2},
      ];
      expect(() => LottieParser.parse(jsonEncode(root)), throwsA(isA<DotdartUnsupportedFeatureException>()));
    });

    test('when a precomposition has no dimensions on its layer or asset, it should report the reference', () {
      final root = jsonDecode(_minimalLottie) as Map<String, Object?>;
      root['assets'] = [
        {'id': 'missing', 'layers': <Object?>[]},
      ];
      root['layers'] = [
        {'ty': 0, 'refId': 'missing'},
      ];
      expect(
        () => LottieParser.parse(jsonEncode(root)),
        throwsA(isA<DotdartInvalidLottieException>().having((error) => error.message, 'message', contains('missing'))),
      );
    });

    test('when parsing the job card carousel, it should retain precomposition and parent controller layers', () {
      final source = File('example/assets/lotties/cataqui_job_cards_carousel.json').readAsStringSync();

      final result = LottieParser.parse(source);

      expect(
        (result.animation.layers.length, result.animation.compositions.length),
        (18, 6),
      );
    });

    test('when an unused asset is not a precomposition, it should leave it out of parsed compositions', () {
      final json = jsonEncode({
        'v': '5.7.0',
        'fr': 30,
        'w': 100,
        'h': 100,
        'ip': 0,
        'op': 30,
        'assets': [
          {'id': 'sound', 'p': 'sound.mp3'},
        ],
        'layers': <Object?>[],
      });

      expect(LottieParser.parse(json).animation.compositions, isEmpty);
    });

    test('when a precomposition layer references a non-composition asset, it should reject the reference', () {
      final json = jsonEncode({
        'v': '5.7.0',
        'fr': 30,
        'w': 100,
        'h': 100,
        'ip': 0,
        'op': 30,
        'assets': [
          {'id': 'image', 'w': 10, 'h': 10, 'p': 'image.png'},
        ],
        'layers': [
          {'ty': 0, 'refId': 'image'},
        ],
      });

      expect(
        () => LottieParser.parse(json),
        throwsA(
          isA<DotdartInvalidLottieException>().having((error) => error.message, 'message', contains('precomposition')),
        ),
      );
    });

    test('when parsing a parented layer, it should retain the child and parent indexes', () {
      final source = File('example/assets/lotties/cataqui_job_cards_carousel.json').readAsStringSync();

      final layers = LottieParser.parse(source).animation.layers;

      expect(
        (layers.first.layerIndex, layers.first.parentIndex, layers.last.layerIndex, layers.last.parentIndex),
        (1, 13, 18, null),
      );
    });

    test('when a parent index does not exist, it should reject the layer hierarchy', () {
      final decoded = jsonDecode(_minimalLottie) as Map<String, dynamic>;
      final layer = (decoded['layers'] as List<dynamic>).single as Map<String, dynamic>;
      layer['ind'] = 1;
      layer['parent'] = 2;

      expect(
        () => LottieParser.parse(jsonEncode(decoded)),
        throwsA(
          isA<DotdartInvalidLottieException>().having(
            (error) => error.message,
            'message',
            contains('Expected parent 2'),
          ),
        ),
      );
    });

    test('when parent indexes form a cycle, it should reject the layer hierarchy', () {
      const source = '''
{"v":"5.7.0","fr":30,"w":100,"h":100,"ip":0,"op":30,"layers":[
  {"ty":3,"ind":1,"parent":2,"nm":"One","ks":{}},
  {"ty":3,"ind":2,"parent":1,"nm":"Two","ks":{}}
]}
''';

      expect(
        () => LottieParser.parse(source),
        throwsA(
          isA<DotdartInvalidLottieException>().having(
            (error) => error.message,
            'message',
            contains('acyclic layer parent hierarchy'),
          ),
        ),
      );
    });

    test('when parsing the job card carousel, it should retain its editable named text layers', () {
      final source = File('example/assets/lotties/cataqui_job_cards_carousel.json').readAsStringSync();

      final result = LottieParser.parse(source);
      final textLayers = result.animation.compositions.values
          .expand((composition) => composition.layers)
          .where((layer) => layer.text != null)
          .toList();

      expect(
        (textLayers.length, textLayers.first.name, textLayers.last.name),
        (24, 'Job Card 01 / Text / Posted Time', 'Job Card 06 / Text / Description'),
      );
    });

    test('when parsing the job card carousel, it should retain its rounded card masks', () {
      final source = File('example/assets/lotties/cataqui_job_cards_carousel.json').readAsStringSync();

      final result = LottieParser.parse(source);
      final maskCount = result.animation.compositions.values
          .expand((composition) => composition.layers)
          .expand((layer) => layer.masks)
          .length;

      expect(maskCount, 6);
    });

    test('when a layer entry is not an object, it should report the failing JSON path', () {
      const source = '''
{"v":"5.7.0","fr":30,"w":100,"h":100,"ip":0,"op":30,"layers":[false]}
''';

      expect(
        () => LottieParser.parse(source),
        throwsA(
          isA<DotdartInvalidLottieException>().having((error) => error.message, 'message', contains(r'$.layers[0]')),
        ),
      );
    });
    test('when parsing a minimal valid Lottie JSON, it should return an animation with correct metadata', () {
      final result = LottieParser.parse(_minimalLottie);

      expect(
        (
          result.animation.width,
          result.animation.height,
          result.animation.frameRate,
          result.animation.inPoint,
          result.animation.outPoint,
          result.animation.name,
        ),
        (200, 200, 60, 0, 60, 'Test Animation'),
      );
    });

    test('when parsing a minimal valid Lottie JSON, it should return one layer', () {
      final result = LottieParser.parse(_minimalLottie);

      expect(result.animation.layers.length, 1);
    });

    test('when parsing a minimal valid Lottie JSON, it should parse layer metadata', () {
      final result = LottieParser.parse(_minimalLottie);
      final layer = result.animation.layers.first;

      expect((layer.name, layer.inPoint, layer.outPoint), ('Test Layer', 0, 60));
    });

    test('when parsing a minimal valid Lottie JSON, it should parse layer transform properties', () {
      final result = LottieParser.parse(_minimalLottie);
      final layer = result.animation.layers.first;

      expect(
        (
          layer.opacity?.animated,
          layer.opacity?.staticValue,
          layer.rotation?.animated,
          layer.rotation?.staticValue,
          layer.positionX?.animated,
          layer.positionX?.staticValue,
          layer.positionY?.animated,
          layer.positionY?.staticValue,
          layer.anchorX,
          layer.anchorY,
          layer.scaleX?.animated,
          layer.scaleX?.staticValue,
          layer.scaleY?.animated,
          layer.scaleY?.staticValue,
        ),
        (false, 100, false, 0, false, 100, false, 100, 0, 0, false, 100, false, 100),
      );
    });

    test('when parsing a minimal valid Lottie JSON, it should parse one shape group', () {
      final result = LottieParser.parse(_minimalLottie);
      final layer = result.animation.layers.first;

      expect(layer.shapeGroups.length, 1);
    });

    test('when parsing a minimal valid Lottie JSON, it should parse the shape group name', () {
      final result = LottieParser.parse(_minimalLottie);
      final group = result.animation.layers.first.shapeGroups.first;

      expect(group.name, 'Rectangle Group');
    });

    test('when parsing a minimal valid Lottie JSON, it should parse a rect shape', () {
      final result = LottieParser.parse(_minimalLottie);
      final items = result.animation.layers.first.shapeGroups.first.items;

      final rect = items.whereType<LottieRect>().first;
      expect(
        (rect.positionX, rect.positionY, rect.width, rect.height, rect.cornerRadius, rect.direction),
        (0, 0, 100, 50, 10, 1),
      );
    });

    test('when parsing a minimal valid Lottie JSON, it should parse a fill shape', () {
      final result = LottieParser.parse(_minimalLottie);
      final items = result.animation.layers.first.shapeGroups.first.items;

      final fill = items.whereType<LottieFill>().first;
      expect((fill.colorR, fill.colorG, fill.colorB, fill.colorA, fill.opacity, fill.fillRule), (1, 0, 0, 1, 100, 1));
    });

    test('when parsing a minimal valid Lottie JSON, it should parse a stroke shape', () {
      final result = LottieParser.parse(_minimalLottie);
      final items = result.animation.layers.first.shapeGroups.first.items;

      final stroke = items.whereType<LottieStroke>().first;
      expect(
        (
          stroke.colorR,
          stroke.colorG,
          stroke.colorB,
          stroke.colorA,
          stroke.opacity,
          stroke.width,
          stroke.lineCap,
          stroke.lineJoin,
        ),
        (0, 0, 1, 1, 100, 2, 2, 2),
      );
    });

    test('when parsing a minimal valid Lottie JSON, it should parse a group transform', () {
      final result = LottieParser.parse(_minimalLottie);
      final items = result.animation.layers.first.shapeGroups.first.items;

      final transform = items.whereType<LottieGroupTransform>().first;
      expect(
        (
          transform.positionX,
          transform.positionY,
          transform.anchorX,
          transform.anchorY,
          transform.scaleX,
          transform.scaleY,
          transform.rotation,
          transform.opacity,
        ),
        (0, 0, 0, 0, 100, 100, 0, 100),
      );
    });

    test('when parsing a minimal valid Lottie JSON, it should have no warnings', () {
      final result = LottieParser.parse(_minimalLottie);

      expect(result.warnings, isEmpty);
    });

    test('when parsing a Lottie JSON with an unsupported layer, it should skip it with a warning', () {
      final json = jsonEncode({
        'v': '5.5.2',
        'fr': 30,
        'w': 100,
        'h': 100,
        'ip': 0,
        'op': 30,
        'nm': 'With Solid Layer',
        'layers': [
          <String, dynamic>{
            'ty': 1,
            'nm': 'Solid Layer',
            'ip': 0,
            'op': 30,
            'ks': <String, dynamic>{},
            'shapes': <Object?>[],
          },
          {
            'ty': 4,
            'nm': 'Shape Layer',
            'ip': 0,
            'op': 30,
            'ks': {
              'o': {'a': 0, 'k': 100},
              'r': {'a': 0, 'k': 0},
              'p': {
                'a': 0,
                'k': [50, 50],
              },
              'a': {
                'a': 0,
                'k': [0, 0],
              },
              's': {
                'a': 0,
                'k': [100, 100],
              },
            },
            'shapes': <Object?>[],
          },
        ],
      });

      final result = LottieParser.parse(json);

      expect(
        (result.animation.layers.length, result.warnings.length, result.warnings.first.contains('Solid Layer')),
        (1, 1, true),
      );
    });

    test('when parsing a Lottie JSON without a positive width, it should throw an actionable invalid Lottie error', () {
      final json = jsonEncode({'v': '5.5.2', 'fr': 30, 'w': 0, 'h': 100, 'ip': 0, 'op': 30, 'layers': <Object?>[]});

      expect(() => LottieParser.parse(json), throwsA(isA<DotdartInvalidLottieException>()));
    });

    test('when computing duration, it should return correct milliseconds', () {
      final result = LottieParser.parse(_minimalLottie);

      expect(result.animation.durationMs, 1000);
    });

    test('when computing total frames, it should return correct frame count', () {
      final result = LottieParser.parse(_minimalLottie);

      expect(result.animation.totalFrames, 60);
    });
  });

  group('LottieParser animated keyframes', () {
    test('when parsing animated opacity keyframes, it should set animated to true', () {
      final json = jsonEncode({
        'v': '5.5.2',
        'fr': 30,
        'w': 100,
        'h': 100,
        'ip': 0,
        'op': 30,
        'nm': 'Animated',
        'layers': [
          {
            'ty': 4,
            'nm': 'Layer',
            'ip': 0,
            'op': 30,
            'ks': {
              'o': {
                'a': 1,
                'k': [
                  {
                    't': 0,
                    's': [100],
                    'e': [50],
                  },
                  {
                    't': 15,
                    's': [50],
                  },
                ],
              },
              'r': {'a': 0, 'k': 0},
              'p': {
                'a': 0,
                'k': [0, 0],
              },
              'a': {
                'a': 0,
                'k': [0, 0],
              },
              's': {
                'a': 0,
                'k': [100, 100],
              },
            },
            'shapes': <Object?>[],
          },
        ],
      });

      final result = LottieParser.parse(json);
      final opacity = result.animation.layers.first.opacity!;

      expect((opacity.animated, opacity.keyframes.length), (true, 2));
    });

    test('when parsing animated keyframes with hold, it should set hold to true', () {
      final json = jsonEncode({
        'v': '5.5.2',
        'fr': 30,
        'w': 100,
        'h': 100,
        'ip': 0,
        'op': 30,
        'nm': 'Hold',
        'layers': [
          {
            'ty': 4,
            'nm': 'Layer',
            'ip': 0,
            'op': 30,
            'ks': {
              'o': {
                'a': 1,
                'k': [
                  {
                    't': 0,
                    's': [100],
                    'e': [100],
                    'h': 1,
                  },
                ],
              },
              'r': {'a': 0, 'k': 0},
              'p': {
                'a': 0,
                'k': [0, 0],
              },
              'a': {
                'a': 0,
                'k': [0, 0],
              },
              's': {
                'a': 0,
                'k': [100, 100],
              },
            },
            'shapes': <Object?>[],
          },
        ],
      });

      final result = LottieParser.parse(json);
      final kf = result.animation.layers.first.opacity!.keyframes.first;

      expect(kf.hold, isTrue);
    });

    test('when parsing animated keyframes with bezier easing, it should parse the handles', () {
      final json = jsonEncode({
        'v': '5.5.2',
        'fr': 30,
        'w': 100,
        'h': 100,
        'ip': 0,
        'op': 30,
        'nm': 'Eased',
        'layers': [
          {
            'ty': 4,
            'nm': 'Layer',
            'ip': 0,
            'op': 30,
            'ks': {
              'o': {
                'a': 1,
                'k': [
                  {
                    't': 0,
                    's': [100],
                    'e': [50],
                    'o': {
                      'x': [0.42],
                      'y': [0],
                    },
                    'i': {
                      'x': [0.58],
                      'y': [1],
                    },
                  },
                ],
              },
              'r': {'a': 0, 'k': 0},
              'p': {
                'a': 0,
                'k': [0, 0],
              },
              'a': {
                'a': 0,
                'k': [0, 0],
              },
              's': {
                'a': 0,
                'k': [100, 100],
              },
            },
            'shapes': <Object?>[],
          },
        ],
      });

      final result = LottieParser.parse(json);
      final kf = result.animation.layers.first.opacity!.keyframes.first;

      expect((kf.outX, kf.outY, kf.inX, kf.inY), (0.42, 0, 0.58, 1));
    });

    test('when parsing easing split across adjacent keyframes, it should use the next incoming handle', () {
      final json = jsonEncode({
        'v': '5.5.2',
        'fr': 30,
        'w': 100,
        'h': 100,
        'ip': 0,
        'op': 30,
        'nm': 'Split Easing',
        'layers': [
          {
            'ty': 4,
            'nm': 'Layer',
            'ip': 0,
            'op': 30,
            'ks': {
              'o': {
                'a': 1,
                'k': [
                  {
                    't': 0,
                    's': [100],
                    'e': [50],
                    'o': {
                      'x': [0.2],
                      'y': [0.75],
                    },
                  },
                  {
                    't': 15,
                    's': [50],
                    'i': {
                      'x': [0.34],
                      'y': [0.94],
                    },
                  },
                ],
              },
              'r': {'a': 0, 'k': 0},
              'p': {
                'a': 0,
                'k': [0, 0],
              },
              'a': {
                'a': 0,
                'k': [0, 0],
              },
              's': {
                'a': 0,
                'k': [100, 100],
              },
            },
            'shapes': <Object?>[],
          },
        ],
      });

      final result = LottieParser.parse(json);
      final keyframe = result.animation.layers.first.opacity!.keyframes.first;

      expect((keyframe.outX, keyframe.outY, keyframe.inX, keyframe.inY), (0.2, 0.75, 0.34, 0.94));
    });

    test('when parsing animated array-based keyframes for position, it should extract both axes', () {
      final json = jsonEncode({
        'v': '5.5.2',
        'fr': 30,
        'w': 100,
        'h': 100,
        'ip': 0,
        'op': 30,
        'nm': 'Position Anim',
        'layers': [
          {
            'ty': 4,
            'nm': 'Layer',
            'ip': 0,
            'op': 30,
            'ks': {
              'o': {'a': 0, 'k': 100},
              'r': {'a': 0, 'k': 0},
              'p': {
                'a': 1,
                'k': [
                  {
                    't': 0,
                    's': [0, 0],
                    'e': [100, 50],
                  },
                  {
                    't': 30,
                    's': [100, 50],
                  },
                ],
              },
              'a': {
                'a': 0,
                'k': [0, 0],
              },
              's': {
                'a': 0,
                'k': [100, 100],
              },
            },
            'shapes': <Object?>[],
          },
        ],
      });

      final result = LottieParser.parse(json);
      final layer = result.animation.layers.first;

      expect((layer.positionX!.animated, layer.positionY!.animated), (true, true));
    });
  });

  group('LottieParser shapes', () {
    test('when parsing an animated trim path, it should retain it without warnings', () {
      final source = File('example/assets/lotties/trim_path.json').readAsStringSync();

      final result = LottieParser.parse(source);
      final trim = result.animation.layers.single.shapeGroups.single.items.whereType<LottieTrimPath>().single;

      expect(
        (
          result.warnings.length,
          trim.start.staticValue,
          trim.end.animated,
          trim.end.keyframes.length,
          trim.offset.staticValue,
          trim.mode,
        ),
        (0, 0, true, 2, 0, LottieTrimPathMode.parallel),
      );
    });

    test('when parsing a sequential trim path, it should retain the multiple-shape mode', () {
      final decoded =
          jsonDecode(File('example/assets/lotties/trim_path.json').readAsStringSync()) as Map<String, dynamic>;
      final layers = decoded['layers'] as List<dynamic>;
      final layer = layers.single as Map<String, dynamic>;
      final groups = layer['shapes'] as List<dynamic>;
      final group = groups.single as Map<String, dynamic>;
      final items = group['it'] as List<dynamic>;
      (items[2] as Map<String, dynamic>)['m'] = 2;

      final trim = LottieParser.parse(
        jsonEncode(decoded),
      ).animation.layers.single.shapeGroups.single.items.whereType<LottieTrimPath>().single;

      expect(trim.mode, LottieTrimPathMode.sequential);
    });

    test('when a shape group has multiple trim paths, it should reject the ambiguous modifiers', () {
      final decoded =
          jsonDecode(File('example/assets/lotties/trim_path.json').readAsStringSync()) as Map<String, dynamic>;
      final layers = decoded['layers'] as List<dynamic>;
      final layer = layers.single as Map<String, dynamic>;
      final groups = layer['shapes'] as List<dynamic>;
      final group = groups.single as Map<String, dynamic>;
      final items = group['it'] as List<dynamic>;
      items.insert(3, Map<String, dynamic>.from(items[2] as Map<String, dynamic>));

      expect(
        () => LottieParser.parse(jsonEncode(decoded)),
        throwsA(
          isA<DotdartUnsupportedFeatureException>().having(
            (error) => error.message,
            'message',
            contains('more than one trim-path modifier'),
          ),
        ),
      );
    });

    test('when a trim path modifies reversed geometry, it should reject the unsupported direction', () {
      final decoded =
          jsonDecode(File('example/assets/lotties/trim_path.json').readAsStringSync()) as Map<String, dynamic>;
      final layers = decoded['layers'] as List<dynamic>;
      final layer = layers.single as Map<String, dynamic>;
      final groups = layer['shapes'] as List<dynamic>;
      final group = groups.single as Map<String, dynamic>;
      final items = group['it'] as List<dynamic>;
      (items.first as Map<String, dynamic>)['d'] = 3;

      expect(
        () => LottieParser.parse(jsonEncode(decoded)),
        throwsA(
          isA<DotdartUnsupportedFeatureException>().having(
            (error) => error.message,
            'message',
            contains('reversed shape direction'),
          ),
        ),
      );
    });

    test('when parsing an ellipse shape, it should parse position, size, and direction', () {
      final json = jsonEncode({
        'v': '5.5.2',
        'fr': 30,
        'w': 100,
        'h': 100,
        'ip': 0,
        'op': 30,
        'nm': 'Ellipse Anim',
        'layers': [
          {
            'ty': 4,
            'nm': 'Layer',
            'ip': 0,
            'op': 30,
            'ks': {
              'o': {'a': 0, 'k': 100},
              'r': {'a': 0, 'k': 0},
              'p': {
                'a': 0,
                'k': [50, 50],
              },
              'a': {
                'a': 0,
                'k': [0, 0],
              },
              's': {
                'a': 0,
                'k': [100, 100],
              },
            },
            'shapes': [
              {
                'ty': 'gr',
                'nm': 'Ellipse Group',
                'it': [
                  {
                    'ty': 'el',
                    'nm': 'Circle',
                    'p': {
                      'a': 0,
                      'k': [0, 0],
                    },
                    's': {
                      'a': 0,
                      'k': [80, 80],
                    },
                    'd': 1,
                  },
                  {
                    'ty': 'fl',
                    'c': {
                      'a': 0,
                      'k': [1, 0, 0, 1],
                    },
                    'o': {'a': 0, 'k': 100},
                    'r': 1,
                  },
                  {
                    'ty': 'tr',
                    'p': {
                      'a': 0,
                      'k': [0, 0],
                    },
                    'a': {
                      'a': 0,
                      'k': [0, 0],
                    },
                    's': {
                      'a': 0,
                      'k': [100, 100],
                    },
                    'r': {'a': 0, 'k': 0},
                    'o': {'a': 0, 'k': 100},
                  },
                ],
              },
            ],
          },
        ],
      });

      final result = LottieParser.parse(json);
      final items = result.animation.layers.first.shapeGroups.first.items;
      final ellipse = items.whereType<LottieEllipse>().first;

      expect(
        (ellipse.positionX, ellipse.positionY, ellipse.width, ellipse.height, ellipse.direction),
        (0, 0, 80, 80, 1),
      );
    });

    test('when parsing a path shape, it should parse vertices and tangents', () {
      final json = jsonEncode({
        'v': '5.5.2',
        'fr': 30,
        'w': 100,
        'h': 100,
        'ip': 0,
        'op': 30,
        'nm': 'Path Anim',
        'layers': [
          {
            'ty': 4,
            'nm': 'Layer',
            'ip': 0,
            'op': 30,
            'ks': {
              'o': {'a': 0, 'k': 100},
              'r': {'a': 0, 'k': 0},
              'p': {
                'a': 0,
                'k': [50, 50],
              },
              'a': {
                'a': 0,
                'k': [0, 0],
              },
              's': {
                'a': 0,
                'k': [100, 100],
              },
            },
            'shapes': [
              {
                'ty': 'gr',
                'nm': 'Path Group',
                'it': [
                  {
                    'ty': 'sh',
                    'nm': 'Triangle',
                    'ks': {
                      'a': 0,
                      'k': {
                        'v': [
                          [0, -10],
                          [10, 10],
                          [-10, 10],
                        ],
                        'i': [
                          [0, 0],
                          [0, 0],
                          [0, 0],
                        ],
                        'o': [
                          [0, 0],
                          [0, 0],
                          [0, 0],
                        ],
                        'c': true,
                      },
                    },
                  },
                  {
                    'ty': 'fl',
                    'c': {
                      'a': 0,
                      'k': [1, 0, 0, 1],
                    },
                    'o': {'a': 0, 'k': 100},
                    'r': 1,
                  },
                  {
                    'ty': 'tr',
                    'p': {
                      'a': 0,
                      'k': [0, 0],
                    },
                    'a': {
                      'a': 0,
                      'k': [0, 0],
                    },
                    's': {
                      'a': 0,
                      'k': [100, 100],
                    },
                    'r': {'a': 0, 'k': 0},
                    'o': {'a': 0, 'k': 100},
                  },
                ],
              },
            ],
          },
        ],
      });

      final result = LottieParser.parse(json);
      final items = result.animation.layers.first.shapeGroups.first.items;
      final path = items.whereType<LottiePath>().first;

      expect((path.vertices.length, path.inTangents.length, path.outTangents.length, path.closed), (3, 3, 3, true));
    });

    test('when parsing a fill with even-odd fill rule, it should set fillRule to 2', () {
      final json = jsonEncode({
        'v': '5.5.2',
        'fr': 30,
        'w': 100,
        'h': 100,
        'ip': 0,
        'op': 30,
        'nm': 'EvenOdd',
        'layers': [
          {
            'ty': 4,
            'nm': 'Layer',
            'ip': 0,
            'op': 30,
            'ks': {
              'o': {'a': 0, 'k': 100},
              'r': {'a': 0, 'k': 0},
              'p': {
                'a': 0,
                'k': [0, 0],
              },
              'a': {
                'a': 0,
                'k': [0, 0],
              },
              's': {
                'a': 0,
                'k': [100, 100],
              },
            },
            'shapes': [
              {
                'ty': 'gr',
                'nm': 'Group',
                'it': [
                  {
                    'ty': 'rc',
                    'p': {
                      'a': 0,
                      'k': [0, 0],
                    },
                    's': {
                      'a': 0,
                      'k': [50, 50],
                    },
                    'r': {'a': 0, 'k': 0},
                    'd': 1,
                  },
                  {
                    'ty': 'fl',
                    'c': {
                      'a': 0,
                      'k': [0, 1, 0, 1],
                    },
                    'o': {'a': 0, 'k': 100},
                    'r': 2,
                  },
                  {
                    'ty': 'tr',
                    'p': {
                      'a': 0,
                      'k': [0, 0],
                    },
                    'a': {
                      'a': 0,
                      'k': [0, 0],
                    },
                    's': {
                      'a': 0,
                      'k': [100, 100],
                    },
                    'r': {'a': 0, 'k': 0},
                    'o': {'a': 0, 'k': 100},
                  },
                ],
              },
            ],
          },
        ],
      });

      final result = LottieParser.parse(json);
      final items = result.animation.layers.first.shapeGroups.first.items;
      final fill = items.whereType<LottieFill>().first;

      expect(fill.fillRule, 2);
    });

    test('when parsing a stroke with butt cap and bevel join, it should set the correct line cap and join', () {
      final json = jsonEncode({
        'v': '5.5.2',
        'fr': 30,
        'w': 100,
        'h': 100,
        'ip': 0,
        'op': 30,
        'nm': 'Line Styles',
        'layers': [
          {
            'ty': 4,
            'nm': 'Layer',
            'ip': 0,
            'op': 30,
            'ks': {
              'o': {'a': 0, 'k': 100},
              'r': {'a': 0, 'k': 0},
              'p': {
                'a': 0,
                'k': [0, 0],
              },
              'a': {
                'a': 0,
                'k': [0, 0],
              },
              's': {
                'a': 0,
                'k': [100, 100],
              },
            },
            'shapes': [
              {
                'ty': 'gr',
                'nm': 'Group',
                'it': [
                  {
                    'ty': 'rc',
                    'p': {
                      'a': 0,
                      'k': [0, 0],
                    },
                    's': {
                      'a': 0,
                      'k': [50, 50],
                    },
                    'r': {'a': 0, 'k': 0},
                    'd': 1,
                  },
                  {
                    'ty': 'st',
                    'c': {
                      'a': 0,
                      'k': [0, 0, 0, 1],
                    },
                    'o': {'a': 0, 'k': 100},
                    'w': {'a': 0, 'k': 3},
                    'lc': 1,
                    'lj': 3,
                  },
                  {
                    'ty': 'tr',
                    'p': {
                      'a': 0,
                      'k': [0, 0],
                    },
                    'a': {
                      'a': 0,
                      'k': [0, 0],
                    },
                    's': {
                      'a': 0,
                      'k': [100, 100],
                    },
                    'r': {'a': 0, 'k': 0},
                    'o': {'a': 0, 'k': 100},
                  },
                ],
              },
            ],
          },
        ],
      });

      final result = LottieParser.parse(json);
      final items = result.animation.layers.first.shapeGroups.first.items;
      final stroke = items.whereType<LottieStroke>().first;

      expect((stroke.lineCap, stroke.lineJoin), (1, 3));
    });
  });

  group('LottieParser error cases', () {
    test('when precomposition asset ids are duplicated, it should reject the ambiguous references', () {
      final json = jsonEncode({
        'v': '5.7.0',
        'fr': 30,
        'w': 100,
        'h': 100,
        'ip': 0,
        'op': 30,
        'assets': [
          {'id': 'shared', 'w': 100, 'h': 100, 'layers': <Object?>[]},
          {'id': 'shared', 'w': 100, 'h': 100, 'layers': <Object?>[]},
        ],
        'layers': <Object?>[],
      });

      expect(
        () => LottieParser.parse(json),
        throwsA(
          isA<DotdartInvalidLottieException>().having((error) => error.message, 'message', contains('duplicate id')),
        ),
      );
    });

    test('when precompositions reference each other recursively, it should reject the cycle', () {
      final json = jsonEncode({
        'v': '5.7.0',
        'fr': 30,
        'w': 100,
        'h': 100,
        'ip': 0,
        'op': 30,
        'assets': [
          {
            'id': 'a',
            'w': 100,
            'h': 100,
            'layers': [
              {'ty': 0, 'refId': 'b'},
            ],
          },
          {
            'id': 'b',
            'w': 100,
            'h': 100,
            'layers': [
              {'ty': 0, 'refId': 'a'},
            ],
          },
        ],
        'layers': <Object?>[],
      });

      expect(
        () => LottieParser.parse(json),
        throwsA(isA<DotdartInvalidLottieException>().having((error) => error.message, 'message', contains('cycle'))),
      );
    });

    test('when a mask has partial opacity, it should reject the unsupported mask transfer', () {
      final json = jsonEncode({
        'v': '5.7.0',
        'fr': 30,
        'w': 100,
        'h': 100,
        'ip': 0,
        'op': 30,
        'layers': [
          {
            'ty': 4,
            'nm': 'Masked',
            'masksProperties': [
              {
                'mode': 'a',
                'inv': false,
                'pt': {
                  'a': 0,
                  'k': {
                    'c': true,
                    'v': [
                      [0, 0],
                      [10, 0],
                      [10, 10],
                    ],
                    'i': [
                      [0, 0],
                      [0, 0],
                      [0, 0],
                    ],
                    'o': [
                      [0, 0],
                      [0, 0],
                      [0, 0],
                    ],
                  },
                },
                'o': {'a': 0, 'k': 50},
                'x': {'a': 0, 'k': 0},
              },
            ],
          },
        ],
      });

      expect(
        () => LottieParser.parse(json),
        throwsA(
          isA<DotdartUnsupportedFeatureException>().having((error) => error.message, 'message', contains('opacity')),
        ),
      );
    });

    test('when a precomposition uses time remapping, it should reject the unsupported timeline', () {
      final json = jsonEncode({
        'v': '5.7.0',
        'fr': 30,
        'w': 100,
        'h': 100,
        'ip': 0,
        'op': 30,
        'assets': [
          {'id': 'child', 'w': 100, 'h': 100, 'layers': <Object?>[]},
        ],
        'layers': [
          {
            'ty': 0,
            'refId': 'child',
            'tm': {'a': 0, 'k': 0},
          },
        ],
      });

      expect(
        () => LottieParser.parse(json),
        throwsA(
          isA<DotdartUnsupportedFeatureException>().having(
            (error) => error.message,
            'message',
            contains('time remapping'),
          ),
        ),
      );
    });

    test('when the root JSON is not a Map, it should throw an invalid Lottie error', () {
      expect(() => LottieParser.parse(jsonEncode([])), throwsA(isA<DotdartInvalidLottieException>()));
    });

    test('when inPoint and outPoint are equal, it should throw an invalid Lottie error', () {
      final json = jsonEncode({
        'v': '5.5.2',
        'fr': 30,
        'w': 100,
        'h': 100,
        'ip': 10,
        'op': 10,
        'nm': 'Bad Range',
        'layers': <Object?>[],
      });

      expect(() => LottieParser.parse(json), throwsA(isA<DotdartInvalidLottieException>()));
    });

    test('when inPoint is greater than outPoint, it should throw an invalid Lottie error', () {
      final json = jsonEncode({
        'v': '5.5.2',
        'fr': 30,
        'w': 100,
        'h': 100,
        'ip': 20,
        'op': 10,
        'nm': 'Bad Range',
        'layers': <Object?>[],
      });

      expect(() => LottieParser.parse(json), throwsA(isA<DotdartInvalidLottieException>()));
    });

    test('when a shape has an unsupported ty, it should skip it with a warning', () {
      final json = jsonEncode({
        'v': '5.5.2',
        'fr': 30,
        'w': 100,
        'h': 100,
        'ip': 0,
        'op': 30,
        'nm': 'Unsupported',
        'layers': [
          {
            'ty': 4,
            'nm': 'Layer',
            'ip': 0,
            'op': 30,
            'ks': {
              'o': {'a': 0, 'k': 100},
              'r': {'a': 0, 'k': 0},
              'p': {
                'a': 0,
                'k': [0, 0],
              },
              'a': {
                'a': 0,
                'k': [0, 0],
              },
              's': {
                'a': 0,
                'k': [100, 100],
              },
            },
            'shapes': [
              {
                'ty': 'gr',
                'nm': 'Group',
                'it': [
                  {'ty': '??', 'nm': 'Unknown'},
                  {
                    'ty': 'tr',
                    'p': {
                      'a': 0,
                      'k': [0, 0],
                    },
                    'a': {
                      'a': 0,
                      'k': [0, 0],
                    },
                    's': {
                      'a': 0,
                      'k': [100, 100],
                    },
                    'r': {'a': 0, 'k': 0},
                    'o': {'a': 0, 'k': 100},
                  },
                ],
              },
            ],
          },
        ],
      });

      final result = LottieParser.parse(json);

      expect(result.warnings.length, 1);
    });

    test('when parse is called with missing frame rate, it should throw an invalid Lottie error', () {
      final json = jsonEncode(<String, dynamic>{
        'v': '5.5.2',
        'w': 100,
        'h': 100,
        'ip': 0,
        'op': 30,
        'layers': <Object?>[],
      });

      expect(() => LottieParser.parse(json), throwsA(isA<DotdartInvalidLottieException>()));
    });

    test('when parse is called with missing height, it should throw an invalid Lottie error', () {
      final json = jsonEncode(<String, dynamic>{
        'v': '5.5.2',
        'fr': 30,
        'w': 100,
        'ip': 0,
        'op': 30,
        'layers': <Object?>[],
      });

      expect(() => LottieParser.parse(json), throwsA(isA<DotdartInvalidLottieException>()));
    });
  });

  group('DotdartInvalidLottieException', () {
    test('when toString is called, it should include the message', () {
      const ex = DotdartInvalidLottieException('something went wrong');

      expect(ex.toString(), contains('something went wrong'));
    });

    test('when the offset and source getters are accessed, they should return null', () {
      const ex = DotdartInvalidLottieException('error');

      expect(ex.offset, isNull);
      expect(ex.source, isNull);
    });
  });

  group('DotdartUnsupportedFeatureException', () {
    test('when toString is called, it should include the message', () {
      const ex = DotdartUnsupportedFeatureException('gradient not supported');

      expect(ex.toString(), contains('gradient not supported'));
    });
  });
}

class _AnimatedPathFixture {
  final _root = jsonDecode(
    File('test/fixtures/generated_consumer/assets/lotties/path_morph.json').readAsStringSync(),
  ) as Map<String, Object?>;

  List<Object?> get items {
    final layer = (_root['layers']! as List<Object?>).single! as Map<String, Object?>;
    final group = (layer['shapes']! as List<Object?>).single! as Map<String, Object?>;
    return group['it']! as List<Object?>;
  }

  Map<String, Object?> frame(int index) {
    final shape = items.first! as Map<String, Object?>;
    final property = shape['ks']! as Map<String, Object?>;
    return (property['k']! as List<Object?>)[index]! as Map<String, Object?>;
  }

  Map<String, Object?> pose(int index) => (frame(index)['s']! as List<Object?>).single! as Map<String, Object?>;

  LottiePath parse() =>
      LottieParser.parse(jsonEncode(_root)).animation.layers.single.shapeGroups.single.items
          .whereType<LottiePath>()
          .single;
}
