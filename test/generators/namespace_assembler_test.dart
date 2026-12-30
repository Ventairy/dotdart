import 'package:dotdart/src/generators/accessor_param.dart';
import 'package:dotdart/src/generators/generated_asset_spec.dart';
import 'package:dotdart/src/generators/namespace_assembler.dart';
import 'package:dotdart/src/generators/naming.dart';

import 'package:flutter_test/flutter_test.dart';

void main() {
  for (final type in [DotdartAssetType.svg, DotdartAssetType.lottie]) {
    test('when generating ${type.name}, it should limit Langlottie style exceptions to Lottie libraries', () {
      final source = NamespaceAssembler(
        namespaceName: 'Assets',
        folderSegment: 'assets',
        assets: [
          GeneratedAssetSpec(
            sourcePath: type == DotdartAssetType.lottie ? 'assets/badge.json' : 'assets/badge.svg',
            accessorName: 'badge',
            widgetClassName: '_Badge',
            params: [const AccessorParam(name: 'key', type: 'Key?')],
            widgetSource: 'class _Badge {}',
            assetType: type,
          ),
        ],
      ).assemble();
      expect(source.contains('// ignore_for_file: always_declare_return_types'), type == DotdartAssetType.lottie);
    });
  }

  for (final enabled in [false, true]) {
    test('when fixed background caching is $enabled, it should emit only the required image helpers', () {
      final source = NamespaceAssembler(
        namespaceName: 'Lotties',
        folderSegment: 'lotties',
        assets: [
          GeneratedAssetSpec(
            sourcePath: 'assets/lotties/test.json',
            accessorName: 'badge',
            widgetClassName: '_Badge',
            params: [const AccessorParam(name: 'key', type: 'Key?')],
            widgetSource: 'class _Badge {}',
            assetType: DotdartAssetType.lottie,
            requiresGradient: true,
            requiresLottieBackdrop: enabled,
          ),
        ],
      ).assemble();
      expect(
        (
          source.contains("import 'dart:ui' as ui show Gradient, Image, PictureRecorder;"),
          source.contains('class _DotdartLottieBackdrop'),
        ),
        (enabled, enabled),
      );
    });
  }

  for (final requiresEmbeddedImages in [false, true]) {
    test('when embedded SVG images are $requiresEmbeddedImages, it should import decoding only when needed', () {
      final source = NamespaceAssembler(
        namespaceName: 'Icons',
        folderSegment: 'icons',
        assets: [
          GeneratedAssetSpec(
            sourcePath: 'assets/icons/map.svg',
            accessorName: 'map',
            widgetClassName: '_Map',
            params: [const AccessorParam(name: 'key', type: 'Key?')],
            widgetSource: 'class _Map {}',
            assetType: DotdartAssetType.svg,
            requiresEmbeddedImages: requiresEmbeddedImages,
          ),
        ],
      ).assemble();
      expect(source.contains("import 'dart:convert' show base64Decode;"), requiresEmbeddedImages);
    });
  }

  for (final requiresGradient in [false, true]) {
    test('when radial shaders are $requiresGradient, it should import their constructor only when needed', () {
      final source = NamespaceAssembler(
        namespaceName: 'Icons',
        folderSegment: 'icons',
        assets: [
          GeneratedAssetSpec(
            sourcePath: 'assets/icons/icon.svg',
            accessorName: 'icon',
            widgetClassName: '_Icon',
            params: [const AccessorParam(name: 'key', type: 'Key?')],
            widgetSource: 'class _Icon {}',
            assetType: DotdartAssetType.svg,
            requiresGradient: requiresGradient,
          ),
        ],
      ).assemble();
      expect(source.contains("import 'dart:ui' as ui show Gradient;"), requiresGradient);
    });
  }
  for (final requiresTypedData in [false, true]) {
    test('when typed data is $requiresTypedData, it should emit only the required import', () {
      final source = NamespaceAssembler(
        namespaceName: 'Icons',
        folderSegment: 'icons',
        assets: [
          GeneratedAssetSpec(
            sourcePath: 'assets/icons/icon.svg',
            accessorName: 'icon',
            widgetClassName: '_Icon',
            params: [const AccessorParam(name: 'key', type: 'Key?')],
            widgetSource: 'class _Icon {}',
            assetType: DotdartAssetType.svg,
            requiresTypedData: requiresTypedData,
          ),
        ],
      ).assemble();
      expect(source.contains("import 'dart:typed_data';"), requiresTypedData);
    });
  }

  for (final requiresImageFilter in [false, true]) {
    test('when image filters are $requiresImageFilter, it should import the filter type only when needed', () {
      final source = NamespaceAssembler(
        namespaceName: 'Icons',
        folderSegment: 'icons',
        assets: [
          GeneratedAssetSpec(
            sourcePath: 'assets/icons/icon.svg',
            accessorName: 'icon',
            widgetClassName: '_Icon',
            params: [const AccessorParam(name: 'key', type: 'Key?')],
            widgetSource: 'class _Icon {}',
            assetType: DotdartAssetType.svg,
            requiresImageFilter: requiresImageFilter,
          ),
        ],
      ).assemble();
      expect(source.contains("import 'dart:ui' show ImageFilter;"), requiresImageFilter);
    });
  }

  const crossAsset = GeneratedAssetSpec(
    sourcePath: 'assets/icons/cross.svg',
    accessorName: 'cross',
    widgetClassName: '_Cross',
    params: [
      AccessorParam(name: 'key', type: 'Key?'),
      AccessorParam(name: 'width', type: 'double?'),
      AccessorParam(name: 'height', type: 'double?'),
      AccessorParam(name: 'color1', type: 'Color?'),
    ],
    widgetSource: 'class _Cross extends StatelessWidget {}',
    assetType: DotdartAssetType.svg,
  );

  const phoneAsset = GeneratedAssetSpec(
    sourcePath: 'assets/icons/phone.svg',
    accessorName: 'phone',
    widgetClassName: '_Phone',
    params: [
      AccessorParam(name: 'key', type: 'Key?'),
      AccessorParam(name: 'width', type: 'double?'),
      AccessorParam(name: 'height', type: 'double?'),
      AccessorParam(name: 'color1', type: 'Color?'),
    ],
    widgetSource: 'class _Phone extends StatelessWidget {}',
    assetType: DotdartAssetType.svg,
  );

  const lottieAsset = GeneratedAssetSpec(
    sourcePath: 'assets/lotties/swipe_up_animation.json',
    accessorName: 'swipeUpAnimation',
    widgetClassName: '_SwipeUpAnimation',
    params: [
      AccessorParam(name: 'key', type: 'Key?'),
      AccessorParam(name: 'respectDisableAnimations', type: 'bool', defaultValue: 'true'),
    ],
    widgetSource: 'class _SwipeUpAnimation extends StatefulWidget {}',
    assetType: DotdartAssetType.lottie,
  );

  const rasterAsset = GeneratedAssetSpec(
    sourcePath: 'assets/images/landscape.png',
    accessorName: 'landscape',
    widgetClassName: '_Landscape',
    params: [AccessorParam(name: 'key', type: 'Key?')],
    widgetSource: 'class _Landscape extends StatelessWidget {}',
    assetType: DotdartAssetType.raster,
    cacheKey: 'assets/images/landscape.png',
    cacheAspectRatio: 2,
  );

  const portraitRasterAsset = GeneratedAssetSpec(
    sourcePath: 'assets/images/avatar.png',
    accessorName: 'avatar',
    widgetClassName: '_Avatar',
    params: [AccessorParam(name: 'key', type: 'Key?')],
    widgetSource: 'class _Avatar extends StatelessWidget {}',
    assetType: DotdartAssetType.raster,
    cacheKey: 'assets/images/avatar.png',
    cacheAspectRatio: 0.5,
  );

  const trimPathAsset = GeneratedAssetSpec(
    sourcePath: 'assets/lotties/trim_path.json',
    accessorName: 'trimPath',
    widgetClassName: '_TrimPath',
    params: [AccessorParam(name: 'key', type: 'Key?')],
    widgetSource: 'class _TrimPath extends StatefulWidget {}',
    assetType: DotdartAssetType.lottie,
    requiresPathMetrics: true,
  );

  group('NamespaceAssembler', () {
    for (final asset in [crossAsset, lottieAsset]) {
      test('when lookup contains only ${asset.assetType.name}, it should omit image-cache options', () {
        final source = NamespaceAssembler(namespaceName: 'Assets', folderSegment: 'assets', assets: [asset]).assemble();
        expect(source, isNot(contains('ImageCache? imageCache')));
      });
    }

    test('when assembling lookup, it should document matching and sizing behavior', () {
      final code = NamespaceAssembler(namespaceName: 'Icons', folderSegment: 'icons', assets: [crossAsset]).assemble();

      expect(
        code,
        allOf(
          contains('static Widget? findByName('),
          contains('including its extension and exact case'),
          contains('_ => null'),
        ),
      );
    });

    test('when a generated asset uses trim paths, it should import Flutter path metrics', () {
      final assembler = NamespaceAssembler(namespaceName: 'Lotties', folderSegment: 'lotties', assets: [trimPathAsset]);

      expect(assembler.assemble(), contains("import 'dart:ui' show PathMetric;"));
    });

    test('when assembling a namespace with one asset, it should include the generated code header', () {
      final assembler = NamespaceAssembler(namespaceName: 'Icons', folderSegment: 'icons', assets: [crossAsset]);
      final code = assembler.assemble();

      expect(code, allOf(contains('// GENERATED CODE - DO NOT MODIFY BY HAND'), contains('//  dotdart')));
    });

    test('when assembling a namespace with one asset, it should include the coverage ignore directive', () {
      final assembler = NamespaceAssembler(namespaceName: 'Icons', folderSegment: 'icons', assets: [crossAsset]);
      final code = assembler.assemble();

      expect(code, contains('// coverage:ignore-file'));
    });

    test('when assembling a namespace, it should include the correct imports', () {
      final assembler = NamespaceAssembler(namespaceName: 'Icons', folderSegment: 'icons', assets: [crossAsset]);
      final code = assembler.assemble();

      expect(
        code,
        allOf(
          contains("import 'dart:math' as math;"),
          contains("import 'package:flutter/widgets.dart';"),
          isNot(contains('package:flutter/material.dart')),
          contains("import 'package:flutter/rendering.dart' show OverflowBoxFit;"),
        ),
      );
    });

    test('when assembling only images, it should omit animation math imports', () {
      final assembler = NamespaceAssembler(
        namespaceName: 'Images',
        folderSegment: 'images',
        assets: [rasterAsset],
      );

      expect(assembler.assemble(), isNot(contains("import 'dart:math' as math;")));
    });

    test('when assembling a namespace, it should emit the abstract final class with dollar prefix', () {
      final assembler = NamespaceAssembler(namespaceName: 'Icons', folderSegment: 'icons', assets: [crossAsset]);
      final code = assembler.assemble();

      expect(code, contains(r'abstract final class $Icons {'));
    });

    test('when assembling a namespace with one asset, it should emit one accessor method', () {
      final assembler = NamespaceAssembler(namespaceName: 'Icons', folderSegment: 'icons', assets: [crossAsset]);
      final code = assembler.assemble();

      expect(code, contains('static Widget cross({'));
      expect(code, contains('double? width,'));
      expect(code, contains('double? height,'));
      expect(code, contains('Color? color1,'));
    });

    test('when assembling a namespace with one asset, the accessor should delegate to the widget constructor', () {
      final assembler = NamespaceAssembler(namespaceName: 'Icons', folderSegment: 'icons', assets: [crossAsset]);
      final code = assembler.assemble();

      expect(code, contains('_Cross('));
    });

    test(
      'when assembling a namespace with multiple assets, it should emit one accessor per asset in alphabetical order',
      () {
        const arrowAsset = GeneratedAssetSpec(
          sourcePath: 'assets/icons/arrow.svg',
          accessorName: 'arrow',
          widgetClassName: '_Arrow',
          params: [AccessorParam(name: 'key', type: 'Key?')],
          widgetSource: 'class _Arrow extends StatelessWidget {}',
          assetType: DotdartAssetType.svg,
        );
        final assembler = NamespaceAssembler(
          namespaceName: 'Icons',
          folderSegment: 'icons',
          assets: [arrowAsset, crossAsset, phoneAsset],
        );
        final code = assembler.assemble();

        final arrowIdx = code.indexOf('static Widget arrow({');
        final crossIdx = code.indexOf('static Widget cross({');
        final phoneIdx = code.indexOf('static Widget phone({');

        expect(arrowIdx, lessThan(crossIdx));
        expect(crossIdx, lessThan(phoneIdx));
      },
    );

    test('when assembling a namespace, it should include all widget classes after the namespace class', () {
      final assembler = NamespaceAssembler(
        namespaceName: 'Icons',
        folderSegment: 'icons',
        assets: [crossAsset, phoneAsset],
      );
      final code = assembler.assemble();

      final namespaceClassEnd = code.indexOf(r'abstract final class $Icons {');
      expect(namespaceClassEnd, greaterThan(0));
      expect(code, contains('class _Cross extends StatelessWidget {}'));
      expect(code, contains('class _Phone extends StatelessWidget {}'));
    });

    test(
      'when assembling a namespace with a param that has a default value, it should include the default in the accessor',
      () {
        final assembler = NamespaceAssembler(namespaceName: 'Lotties', folderSegment: 'lotties', assets: [lottieAsset]);
        final code = assembler.assemble();

        expect(code, contains('bool respectDisableAnimations = true'));
      },
    );

    test('when using naming helpers with underscore filenames, it should produce correct accessor names', () {
      final arrowLeft = Naming.accessorName('assets/icons/arrow_left.svg');
      final exclamationCircle = Naming.accessorName('assets/icons/exclamation_circle.svg');
      final swipeUp = Naming.accessorName('assets/lottie/swipe_up_phone_animation.json');

      expect(arrowLeft, 'arrowLeft');
      expect(exclamationCircle, 'exclamationCircle');
      expect(swipeUp, 'swipeUpPhoneAnimation');
    });

    test('when using naming helpers, it should produce correct namespace names', () {
      expect(Naming.namespaceNameFromFolder('icons'), 'Icons');
      expect(Naming.namespaceNameFromFolder('lotties'), 'Lotties');
      expect(Naming.namespaceNameFromFolder('my_icons'), 'MyIcons');
    });

    test('when assembling SVG assets, it should emit the shared _dotdartApplyOpacity function', () {
      final assembler = NamespaceAssembler(namespaceName: 'Icons', folderSegment: 'icons', assets: [crossAsset]);
      final code = assembler.assemble();

      expect(code, contains('Color _dotdartApplyOpacity(Color color, double opacity)'));
    });

    test('when assembling SVG assets, it should emit the shared _DotdartSvgSizing mixin', () {
      final assembler = NamespaceAssembler(namespaceName: 'Icons', folderSegment: 'icons', assets: [crossAsset]);
      final code = assembler.assemble();

      expect(code, contains('mixin _DotdartSvgSizing on StatelessWidget'));
    });

    test('when assembling SVG assets, it should not emit the Lottie animation state mixin', () {
      final assembler = NamespaceAssembler(namespaceName: 'Icons', folderSegment: 'icons', assets: [crossAsset]);
      final code = assembler.assemble();

      expect(code, isNot(contains('_DotdartLottieAnimationState')));
    });

    test('when assembling Lottie assets, it should emit the shared _DotdartLottieAnimationState mixin', () {
      final assembler = NamespaceAssembler(namespaceName: 'Lotties', folderSegment: 'lotties', assets: [lottieAsset]);
      final code = assembler.assemble();

      expect(code, contains('mixin _DotdartLottieAnimationState<T extends StatefulWidget>'));
    });

    test('when assembling Lotties, it should expose playback through the widget alone', () {
      final code = NamespaceAssembler(
        namespaceName: 'Icons',
        folderSegment: 'icons',
        assets: [trimPathAsset, crossAsset],
      ).assemble();

      expect(
        code,
        allOf(
          contains('static Widget trimPath('),
          isNot(contains('static CustomPainter ')),
        ),
      );
    });

    test('when assembling Lottie assets, it should import and export the shared playback enum', () {
      final assembler = NamespaceAssembler(namespaceName: 'Lotties', folderSegment: 'lotties', assets: [lottieAsset]);
      final code = assembler.assemble();

      expect(
        code,
        allOf(
          contains("import 'dotdart.g.dart' show LottiePlayback;"),
          contains("export 'dotdart.g.dart' show LottiePlayback;"),
        ),
      );
    });

    test('when assembling Lottie assets, it should not emit the SVG sizing mixin', () {
      final assembler = NamespaceAssembler(namespaceName: 'Lotties', folderSegment: 'lotties', assets: [lottieAsset]);
      final code = assembler.assemble();

      expect(code, isNot(contains('_DotdartSvgSizing')));
    });

    test('when mixing SVG and Lottie, it should emit both mixins and one opacity helper', () {
      final assembler = NamespaceAssembler(
        namespaceName: 'Mixed',
        folderSegment: 'mixed',
        assets: [crossAsset, lottieAsset],
      );
      final code = assembler.assemble();

      expect(code, allOf(contains('_DotdartSvgSizing'), contains('_DotdartLottieAnimationState')));
      expect('Color _dotdartApplyOpacity('.allMatches(code), hasLength(1));
    });

    test('when assembling mixed SVG, Lottie, and image assets, it should emit every required shared helper', () {
      final assembler = NamespaceAssembler(
        namespaceName: 'Icons',
        folderSegment: 'icons',
        assets: [crossAsset, lottieAsset, rasterAsset],
      );
      final code = assembler.assemble();

      expect(
        code,
        allOf(
          contains('_DotdartSvgSizing'),
          contains('_DotdartLottieAnimationState'),
          contains('_DotdartThumbhashPainter'),
          contains(r'abstract final class $IconsCache'),
        ),
      );
    });

    test('when assembling Lottie assets, the accessor doc should reference .json extension', () {
      final assembler = NamespaceAssembler(namespaceName: 'Lotties', folderSegment: 'lotties', assets: [lottieAsset]);
      final code = assembler.assemble();

      expect(code, contains('swipeUpAnimation.json'));
    });

    test('when assembling SVG assets, the accessor doc should reference .svg extension', () {
      final assembler = NamespaceAssembler(namespaceName: 'Icons', folderSegment: 'icons', assets: [crossAsset]);
      final code = assembler.assemble();

      expect(code, contains('cross.svg'));
    });

    test('when assembling image assets, it should expose a per-asset cache class', () {
      final assembler = NamespaceAssembler(namespaceName: 'Images', folderSegment: 'images', assets: [rasterAsset]);
      final code = assembler.assemble();

      expect(
        code,
        allOf(
          contains(r'abstract final class $ImagesCache'),
          contains('static Future<void> precacheLandscape('),
          contains('static Future<bool> removeLandscape('),
          isNot(contains('static Future<void> precache(BuildContext context)')),
        ),
      );
    });

    test('when assembling image cache methods, it should emit matching resized provider logic', () {
      final assembler = NamespaceAssembler(namespaceName: 'Images', folderSegment: 'images', assets: [rasterAsset]);
      final code = assembler.assemble();

      expect(
        code,
        allOf([
          contains('width ?? (height != null ? height * aspectRatio : 280);'),
          contains('final resolvedHeight = height ?? resolvedWidth / aspectRatio;'),
          contains('(resolvedWidth * devicePixelRatio).ceil()'),
          contains('(resolvedHeight * devicePixelRatio).ceil()'),
          contains("static const _landscapeAssetPath = 'assets/images/landscape.png'"),
          contains('aspectRatio: 2,'),
          contains('final key = await provider.obtainKey(configuration);'),
          contains('(imageCache ?? PaintingBinding.instance.imageCache).evict('),
        ]),
      );
    });

    test('when caching a package image, it should forward the package to the asset provider', () {
      final code = NamespaceAssembler(
        namespaceName: 'Images',
        folderSegment: 'images',
        assets: [rasterAsset],
      ).assemble();

      expect(code, allOf(contains('String? package,'), contains('AssetImage(_landscapeAssetPath, package: package)')));
    });

    test('when assembling a namespace without images, it should omit the cache class', () {
      final assembler = NamespaceAssembler(namespaceName: 'Icons', folderSegment: 'icons', assets: [crossAsset]);
      final code = assembler.assemble();

      expect(code, isNot(contains(r'class $IconsCache')));
    });

    test('when assembling multiple image assets, it should preserve their cache method order', () {
      final assembler = NamespaceAssembler(
        namespaceName: 'Images',
        folderSegment: 'images',
        assets: [portraitRasterAsset, rasterAsset],
      );
      final code = assembler.assemble();

      expect(code.indexOf('precacheAvatar'), lessThan(code.indexOf('precacheLandscape')));
    });

    test('when assembling a mixed namespace, it should cache only image assets', () {
      final assembler = NamespaceAssembler(
        namespaceName: 'Icons',
        folderSegment: 'icons',
        assets: [crossAsset, rasterAsset],
      );
      final code = assembler.assemble();

      expect(code, allOf(contains('precacheLandscape'), isNot(contains('precacheCross'))));
    });
  });
}
