import 'accessor_param.dart';

part 'generated_asset_spec_enums.dart';

/// Immutable source of truth for one asset throughout generation.
class GeneratedAssetSpec {
  const GeneratedAssetSpec({
    required this.sourcePath,
    required this.accessorName,
    required this.widgetClassName,
    required this.params,
    required this.widgetSource,
    required this.assetType,
    this.cacheKey,
    this.cacheAspectRatio,
    this.requiresLottieBackdrop = false,
    this.requiresPathMetrics = false,
    this.requiresTypedData = false,
    this.requiresImageFilter = false,
    this.requiresGradient = false,
    this.requiresEmbeddedImages = false,
  });

  /// Source path relative to the consumer package.
  final String sourcePath;

  /// Public lowerCamelCase accessor name.
  final String accessorName;

  /// Library-private generated widget class name.
  final String widgetClassName;

  /// Parameters shared by the widget constructor and namespace accessor.
  final List<AccessorParam> params;

  /// Generated widget source without file imports or header.
  final String widgetSource;

  /// Pipeline responsible for this asset.
  final DotdartAssetType assetType;

  /// Flutter asset path used by generated image and GIF precaching.
  final String? cacheKey;

  /// Intrinsic aspect ratio used to size generated image cache entries.
  final double? cacheAspectRatio;

  /// Whether this animation can share a fixed background between frames.
  final bool requiresLottieBackdrop;

  /// Whether this asset requires Flutter's `PathMetric` type.
  final bool requiresPathMetrics;

  /// Whether generated fields require Dart typed data.
  final bool requiresTypedData;

  /// Whether the generated code uses the Flutter image-filter type.
  final bool requiresImageFilter;

  /// Whether fills need a native gradient shader.
  final bool requiresGradient;

  /// Whether SVG patterns need the shared embedded PNG loader.
  final bool requiresEmbeddedImages;
}
