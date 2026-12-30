// StringBuffer.writeln returns void. Cascading void calls is valid Dart but
// makes the code harder to read. This is a known false positive.
// ignore_for_file: cascade_invocations

import 'package:dart_style/dart_style.dart';
import 'package:langlottie/langlottie.dart' show LottieSupport;
import 'package:path/path.dart' as p;

import 'generated_asset_spec.dart';
import 'image_generator.dart';
import 'shared_emit.dart';
import 'svg_pattern_emitter.dart';

/// Assembles a complete `.g.dart` file for one namespace.
///
/// Produces a file containing:
/// 1. Generated-code header + imports
/// 2. Shared mixins/helpers (deduplicated once per file)
/// 3. `abstract final class $NamespaceName` with one static method per asset
/// 4. A companion cache class when the namespace contains images or GIFs
/// 5. All widget class + painter definitions
///
/// The [namespaceName] is the PascalCase identifier (e.g. `Icons` — the
/// assembler prepends `$` for the class name).
class NamespaceAssembler {
  NamespaceAssembler({required this.namespaceName, required this.folderSegment, required this.assets});

  /// PascalCase namespace name without the `$` prefix (e.g. `Icons`).
  final String namespaceName;

  /// Lowercase folder segment for the doc comment (e.g. `icons`).
  final String folderSegment;

  /// Assets sorted alphabetically by [GeneratedAssetSpec.accessorName].
  final List<GeneratedAssetSpec> assets;

  /// Produces the complete, formatted Dart source for the namespace file.
  String assemble() {
    final b = StringBuffer();
    _writeHeader(b);
    _writeImports(b);
    _writeSharedCode(b);
    _writeNamespaceClass(b);
    _writeCacheClass(b);
    for (final asset in assets) {
      b.write(asset.widgetSource);
    }
    return DartFormatter(languageVersion: DartFormatter.latestLanguageVersion).format(b.toString());
  }

  String get _className => '\$$namespaceName';

  String get _cacheClassName => '\$${namespaceName}Cache';

  void _writeHeader(StringBuffer b) {
    b.writeln('// GENERATED CODE - DO NOT MODIFY BY HAND');
    b.writeln('// *****************************************************');
    b.writeln('//  dotdart');
    b.writeln('// *****************************************************');
    b.writeln();
    b.writeln('// coverage:ignore-file');
    b.writeln('// Generated canvas and paint sequences intentionally use repeated receiver calls.');
    b.writeln('// ignore_for_file: cascade_invocations, unused_element, unused_element_parameter');
    if (assets.any((asset) => asset.assetType == DotdartAssetType.lottie)) {
      b.writeln('// Langlottie 0.2 infers the ticker return type and emits compact painter code.');
      b.writeln('// ignore_for_file: always_declare_return_types, type_annotate_public_apis');
      b.writeln('// ignore_for_file: avoid_multiple_declarations_per_line, curly_braces_in_flow_control_structures');
      b.writeln('// ignore_for_file: prefer_int_literals');
    }
    b.writeln();
  }

  void _writeImports(StringBuffer b) {
    final types = assets.map((asset) => asset.assetType).toSet();
    if (types.contains(DotdartAssetType.lottie) || types.contains(DotdartAssetType.raster)) {
      b.writeln("import 'dart:async';");
    }
    if (assets.any((asset) => asset.requiresEmbeddedImages)) {
      b.writeln("import 'dart:convert' show base64Decode;");
    }
    if (types.contains(DotdartAssetType.svg) || types.contains(DotdartAssetType.lottie)) {
      b.writeln("import 'dart:math' as math;");
    }
    if (assets.any((asset) => asset.requiresTypedData)) {
      b.writeln("import 'dart:typed_data';");
    }
    if (assets.any((asset) => asset.requiresImageFilter)) {
      b.writeln("import 'dart:ui' show ImageFilter;");
    }
    final uiTypes = [
      if (assets.any((asset) => asset.requiresGradient)) 'Gradient',
      if (assets.any((asset) => asset.requiresLottieBackdrop)) ...['Image', 'PictureRecorder'],
    ];
    if (uiTypes.isNotEmpty) b.writeln("import 'dart:ui' as ui show ${uiTypes.join(', ')};");
    if (assets.any((asset) => asset.requiresPathMetrics)) {
      b.writeln("import 'dart:ui' show PathMetric;");
    }
    if (types.contains(DotdartAssetType.svg) || types.contains(DotdartAssetType.lottie)) {
      b.writeln("import 'package:flutter/rendering.dart' show OverflowBoxFit;");
    }
    b.writeln("import 'package:flutter/widgets.dart';");
    if (types.contains(DotdartAssetType.lottie)) {
      b.writeln("import 'dotdart.g.dart' show LottiePlayback;");
      b.writeln("export 'dotdart.g.dart' show LottiePlayback;");
    }
    b.writeln();
  }

  void _writeSharedCode(StringBuffer b) {
    final types = assets.map((a) => a.assetType).toSet();
    if (assets.any((asset) => asset.requiresEmbeddedImages)) b.write(SvgPatternEmitter.emit());
    if (types.contains(DotdartAssetType.svg) || types.contains(DotdartAssetType.lottie)) {
      // SVG and Lottie painters share this helper, even in mixed namespaces.
      b.write(LottieSupport.applyOpacityFunction());
    }
    if (types.contains(DotdartAssetType.svg)) {
      b.write(SharedEmitter.svgSizingMixin());
    }
    if (types.contains(DotdartAssetType.lottie)) {
      b.write(LottieSupport.lottieAnimationStateMixin());
      if (assets.any((asset) => asset.requiresLottieBackdrop)) b.write(LottieSupport.lottieBackdrop());
    }
    if (types.contains(DotdartAssetType.raster)) {
      b.write(SharedEmitter.thumbhashCode());
      b.write(SharedEmitter.cachedImageProvider());
    }
  }

  void _writeNamespaceClass(StringBuffer b) {
    final className = _className;

    b.writeln('/// Namespace for dotdart-generated widgets from `$folderSegment/`.');
    b.writeln('///');
    b.writeln('/// Call a method named after each asset to render it:');
    b.writeln('///');
    for (final asset in assets) {
      b.writeln('/// ```dart');
      b.writeln('/// $className.${asset.accessorName}(<params>);');
      b.writeln('/// ```');
    }
    b.writeln('abstract final class $className {');
    b.writeln('  $className._();');
    b.writeln();

    for (final asset in assets) {
      _writeAccessorMethod(b, asset);
    }
    _writeFindByNameMethod(b);

    b.writeln('}');
    b.writeln();
  }

  void _writeFindByNameMethod(StringBuffer b) {
    final hasImages = assets.any((asset) => asset.assetType == DotdartAssetType.raster);
    b.writeln('  /// Builds the asset matching [fileName], or returns null if it is absent.');
    b.writeln('  ///');
    b.writeln('  /// Pass the original filename, including its extension and exact case.');
    b.writeln('  /// Directory paths and extensionless names do not match.');
    b.writeln('  /// [key] is forwarded to the generated widget. [width] and [height] are');
    b.writeln('  /// logical pixels and use the same sizing rules as the named accessor.');
    b.writeln('  /// All asset-specific options keep their defaults.');
    if (hasImages) {
      b.writeln('  /// [package] identifies the package containing an image or GIF.');
      b.writeln('  /// [imageCache] selects the same optional cache used by the named accessor.');
    }
    b.writeln('  static Widget? findByName(');
    b.writeln('    String fileName, {');
    b.writeln('    Key? key,');
    b.writeln('    double? width,');
    b.writeln('    double? height,');
    if (hasImages) {
      b.writeln('    String? package,');
      b.writeln('    ImageCache? imageCache,');
    }
    b.writeln('  }) => switch (fileName) {');
    for (final asset in assets) {
      final packageArgument = asset.assetType == DotdartAssetType.raster
          ? ', package: package, imageCache: imageCache'
          : '';
      b.writeln(
        '    ${_fileNameLiteral(asset.sourcePath)} => '
        '${asset.accessorName}(key: key, width: width, height: height$packageArgument),',
      );
    }
    b.writeln('    _ => null,');
    b.writeln('  };');
    b.writeln();
  }

  String _fileNameLiteral(String sourcePath) {
    final escaped = StringBuffer("'");
    for (final rune in p.posix.basename(sourcePath).runes) {
      switch (rune) {
        case 0x5c:
          escaped.write(r'\\');
        case 0x27:
          escaped.write(r"\'");
        case 0x24:
          escaped.write(r'\$');
        case < 0x20 || 0x7f || 0x2028 || 0x2029:
          escaped.write('\\u${rune.toRadixString(16).padLeft(4, '0')}');
        default:
          escaped.writeCharCode(rune);
      }
    }
    escaped.write("'");
    return escaped.toString();
  }

  void _writeCacheClass(StringBuffer b) {
    final rasterAssets = assets.where((asset) => asset.assetType == DotdartAssetType.raster).toList(growable: false);
    if (rasterAssets.isEmpty) return;

    final cacheClassName = _cacheClassName;
    b.writeln('/// Manages Flutter image-cache entries for `$folderSegment/`.');
    b.writeln('///');
    b.writeln('/// Use the same width and height when caching, rendering, and removing');
    b.writeln('/// an image so every operation addresses the same decoded entry.');
    b.writeln('abstract final class $cacheClassName {');
    b.writeln('  $cacheClassName._();');
    b.writeln();

    for (final asset in rasterAssets) {
      final cacheKey = asset.cacheKey;
      if (cacheKey == null || asset.cacheAspectRatio == null) {
        throw StateError('Image asset `${asset.sourcePath}` is missing cache metadata.');
      }
      b.writeln("  static const _${asset.accessorName}AssetPath = '$cacheKey';");
    }
    b.writeln();

    for (final asset in rasterAssets) {
      _writeCacheMethods(b, asset);
    }

    _writeCacheProvider(b);

    b.writeln('}');
    b.writeln();
  }

  void _writeCacheMethods(StringBuffer b, GeneratedAssetSpec asset) {
    final methodSuffix = asset.accessorName[0].toUpperCase() + asset.accessorName.substring(1);
    final assetPathName = '_${asset.accessorName}AssetPath';
    final aspectRatio = _formatNumber(asset.cacheAspectRatio!);

    b.writeln('  /// Decodes `${asset.accessorName}` before its first render.');
    b.writeln('  ///');
    b.writeln('  /// [width] and [height] are logical pixels. Pass the same values to');
    b.writeln('  /// `$_className.${asset.accessorName}` so it reuses this cache entry.');
    b.writeln('  /// Pass the same [package] as the image widget for package assets.');
    b.writeln('  /// [imageCache] selects the same optional cache used when rendering.');
    b.writeln('  /// [onError] receives failures without preventing a later load.');
    b.writeln("  /// Omitting both values uses the widget's default display size.");
    b.writeln('  static Future<void> precache$methodSuffix(');
    b.writeln('    BuildContext context, {');
    b.writeln('    double? width,');
    b.writeln('    double? height,');
    b.writeln('    String? package,');
    b.writeln('    ImageCache? imageCache,');
    b.writeln('    ImageErrorListener? onError,');
    b.writeln('  }) =>');
    b.writeln('      precacheImage(');
    b.writeln('        _provider(');
    b.writeln('          context,');
    b.writeln('          asset: AssetImage($assetPathName, package: package),');
    b.writeln('          aspectRatio: $aspectRatio,');
    b.writeln('          width: width,');
    b.writeln('          height: height,');
    b.writeln('          cache: imageCache,');
    b.writeln('        ),');
    b.writeln('        context,');
    b.writeln('        onError: onError,');
    b.writeln('      );');
    b.writeln();
    b.writeln("  /// Removes the decoded `${asset.accessorName}` entry from Flutter's image cache.");
    b.writeln('  ///');
    b.writeln('  /// Returns whether the matching entry existed. [width] and [height]');
    b.writeln('  /// must match the values used to precache or render the image.');
    b.writeln('  /// [package] and [imageCache] must match the image widget and precache call.');
    b.writeln('  /// An image that is still displayed remains live until its last listener');
    b.writeln('  /// is removed, preventing a duplicate decode during transitions.');
    b.writeln('  static Future<bool> remove$methodSuffix(');
    b.writeln('    BuildContext context, {');
    b.writeln('    double? width,');
    b.writeln('    double? height,');
    b.writeln('    String? package,');
    b.writeln('    ImageCache? imageCache,');
    b.writeln('  }) async {');
    b.writeln('    final configuration = createLocalImageConfiguration(context);');
    b.writeln('    final provider = _provider(');
    b.writeln('      context,');
    b.writeln('      asset: AssetImage($assetPathName, package: package),');
    b.writeln('      aspectRatio: $aspectRatio,');
    b.writeln('      width: width,');
    b.writeln('      height: height,');
    b.writeln('      cache: imageCache,');
    b.writeln('    );');
    b.writeln('    final key = await provider.obtainKey(configuration);');
    b.writeln('    return (imageCache ?? PaintingBinding.instance.imageCache).evict(key, includeLive: false);');
    b.writeln('  }');
    b.writeln();
  }

  void _writeCacheProvider(StringBuffer b) {
    b.writeln('  static ImageProvider<Object> _provider(');
    b.writeln('    BuildContext context, {');
    b.writeln('    required AssetImage asset,');
    b.writeln('    required double aspectRatio,');
    b.writeln('    double? width,');
    b.writeln('    double? height,');
    b.writeln('    ImageCache? cache,');
    b.writeln('  }) {');
    b.writeln("    assert(width == null || width > 0, 'width must be greater than zero.');");
    b.writeln("    assert(height == null || height > 0, 'height must be greater than zero.');");
    b.writeln(
      '    final resolvedWidth = width ?? '
      '(height != null ? height * aspectRatio : ${ImageGenerator.defaultWidth});',
    );
    b.writeln('    final resolvedHeight = height ?? resolvedWidth / aspectRatio;');
    b.writeln('    final devicePixelRatio = MediaQuery.devicePixelRatioOf(context);');
    b.writeln('    if (cache != null) {');
    b.writeln(
      '      return _DotdartCachedImage(asset, width: (resolvedWidth * devicePixelRatio).ceil(), height: (resolvedHeight * devicePixelRatio).ceil(), cache: cache);',
    );
    b.writeln('    }');
    b.writeln('    return ResizeImage.resizeIfNeeded(');
    b.writeln('      (resolvedWidth * devicePixelRatio).ceil(),');
    b.writeln('      (resolvedHeight * devicePixelRatio).ceil(),');
    b.writeln('      asset,');
    b.writeln('    );');
    b.writeln('  }');
    b.writeln();
  }

  void _writeAccessorMethod(StringBuffer b, GeneratedAssetSpec asset) {
    final docPrefix = asset.accessorName[0].toUpperCase() + asset.accessorName.substring(1);
    final fileExt = asset.assetType.documentationExtension;
    b.writeln('  /// Builds the `$docPrefix` widget from `${asset.accessorName}.$fileExt`.');
    if (asset.assetType == DotdartAssetType.raster) {
      b.writeln('  /// Pass [package] when this image belongs to a dependency package.');
    }
    b.writeln('  static Widget ${asset.accessorName}({');

    for (var i = 0; i < asset.params.length; i++) {
      final param = asset.params[i];
      if (param.required) {
        b.writeln('    ${param.signature},');
        continue;
      }
      b.writeln('    ${param.signature},');
    }

    b.writeln('  }) =>');
    b.writeln('      ${asset.widgetClassName}(');

    for (var i = 0; i < asset.params.length; i++) {
      final param = asset.params[i];
      final comma = i < asset.params.length - 1 ? ',' : '';
      b.writeln('        ${param.name}: ${param.name}$comma');
    }

    b.writeln('      );');
    b.writeln();
  }

  String _formatNumber(double value) {
    if (value == value.roundToDouble()) return value.toInt().toString();
    return value.toString();
  }
}
