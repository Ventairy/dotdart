/// Emits shared, file-level Dart source that is deduplicated across all
/// widget and painter classes inside a single namespace file.
///
/// The returned strings are raw Dart source fragments (not formatted). The
/// `NamespaceAssembler` places them after imports and before the namespace
/// class.
class SharedEmitter {
  SharedEmitter._();

  /// The raster provider that routes decoded images to a caller-owned cache.
  static String cachedImageProvider() => '''
class _DotdartCachedImage extends ResizeImage {
  const _DotdartCachedImage(
    super.image, {
    required int width,
    required int height,
    required this.cache,
  }) : super(width: width, height: height);

  final ImageCache cache;

  @override
  void resolveStreamForKey(ImageConfiguration configuration, ImageStream stream,
      ResizeImageKey key, ImageErrorListener handleError) {
    final completer = cache.putIfAbsent(
      key,
      () {
        if (stream.completer != null) return stream.completer!;
        final completer = loadImage(key, PaintingBinding.instance.instantiateImageCodecWithSize);
        // AssetImage evicts Flutter's global cache on failure. This provider
        // must also release a failed request from the caller-owned pool.
        late ImageStreamListener listener;
        listener = ImageStreamListener((image, _) {
          image.dispose();
          completer.removeListener(listener);
        }, onError: (_, _) {
          scheduleMicrotask(() => cache.evict(key));
          completer.removeListener(listener);
        });
        completer.addListener(listener);
        return completer;
      },
      onError: handleError,
    );
    if (completer != null && stream.completer == null) {
      stream.setCompleter(completer);
    }
  }

  @override
  Future<ImageCacheStatus?> obtainCacheStatus({required ImageConfiguration configuration, ImageErrorListener? handleError}) async {
    try {
      return cache.statusForKey(await obtainKey(configuration));
    } on Object catch (error, stack) {
      if (handleError != null) {
        handleError(error, stack);
      } else {
        FlutterError.reportError(FlutterErrorDetails(exception: error, stack: stack, library: 'dotdart'));
      }
      return null;
    }
  }

  @override
  Future<bool> evict({ImageCache? cache, ImageConfiguration configuration = ImageConfiguration.empty}) async =>
      (cache ?? this.cache).evict(await obtainKey(configuration));

  @override
  bool operator ==(Object other) => other is _DotdartCachedImage && identical(cache, other.cache) && super == other;

  @override
  int get hashCode => Object.hash(super.hashCode, identityHashCode(cache));
}

''';

  /// The shared sizing mixin for SVG `StatelessWidget` subclasses.
  ///
  /// Provides `_defaultSizeFor` and `build` so each SVG widget only declares
  /// its fields, viewBox getters, and `buildPainter`.
  ///
  /// This also fixes the pre-existing bug where the SVG generator emitted
  /// `widget.width` inside a `StatelessWidget.build()` — `StatelessWidget`
  /// has no `widget` property. The mixin accesses `width` / `height` directly
  /// as instance fields via abstract getters.
  static String svgSizingMixin() {
    return '''
mixin _DotdartSvgSizing on StatelessWidget {
  double? get svgWidgetWidth;
  double? get svgWidgetHeight;
  double get svgNativeWidth;
  double get svgNativeHeight;
  double get svgViewBoxWidth;
  double get svgViewBoxHeight;
  bool get svgMaintainAspectRatio;

  Widget buildPainter({required double width, required double height});

  Size _defaultSizeFor(BoxConstraints constraints) {
    final aspect = svgViewBoxHeight / svgViewBoxWidth;
    var w = svgNativeWidth;
    if (constraints.hasBoundedWidth) {
      w = math.min(w, constraints.maxWidth);
    }
    if (constraints.hasBoundedHeight) {
      w = math.min(w, constraints.maxHeight / aspect);
    }
    return Size(w, w * aspect);
  }

  Size _resolveSize(double aspect) {
    if (svgWidgetWidth != null && svgWidgetHeight != null) {
      if (!svgMaintainAspectRatio) {
        return Size(svgWidgetWidth!, svgWidgetHeight!);
      }
      return svgWidgetWidth! >= svgWidgetHeight!
          ? Size(svgWidgetWidth!, svgWidgetWidth! * aspect)
          : Size(svgWidgetHeight! / aspect, svgWidgetHeight!);
    }

    final w = svgWidgetWidth ?? svgWidgetHeight! / aspect;
    return Size(w, svgWidgetHeight ?? w * aspect);
  }

  @override
  Widget build(BuildContext context) {
    final hasExplicitSize = svgWidgetWidth != null || svgWidgetHeight != null;

    if (!hasExplicitSize) {
      return LayoutBuilder(
        builder: (context, constraints) {
          final size = _defaultSizeFor(constraints);
          return buildPainter(width: size.width, height: size.height);
        },
      );
    }

    final aspect = svgViewBoxHeight / svgViewBoxWidth;
    final size = _resolveSize(aspect);

    return OverflowBox(
      alignment: Alignment.topLeft,
      fit: OverflowBoxFit.deferToChild,
      minWidth: size.width,
      maxWidth: size.width,
      minHeight: size.height,
      maxHeight: size.height,
      child: buildPainter(width: size.width, height: size.height),
    );
  }
}

''';
  }

  /// The shared thumbhash painter and image frame builder.
  ///
  /// Emitted once per namespace file when any image or GIF is present.
  static String thumbhashCode() {
    return '''
/// Paints a thumbhash placeholder on a [CustomPainter] canvas.
class _DotdartThumbhashPainter extends CustomPainter {
  _DotdartThumbhashPainter(
    this.thumbWidth,
    this.thumbHeight,
    this.pixels,
    this.dominantColor,
  );

  final int thumbWidth;
  final int thumbHeight;
  final List<Color> pixels;
  final Color dominantColor;
  final Paint _paint = Paint();

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, _paint..color = dominantColor);
    if (thumbWidth <= 0 || thumbHeight <= 0 || pixels.length < thumbWidth * thumbHeight) {
      return;
    }

    final pixelW = size.width / thumbWidth;
    final pixelH = size.height / thumbHeight;

    for (var y = 0; y < thumbHeight; y++) {
      for (var x = 0; x < thumbWidth; x++) {
        final color = pixels[y * thumbWidth + x];
        if (color.a == 0) continue;
        canvas.drawRect(
          Rect.fromLTWH(
            (x * pixelW).floorToDouble(),
            (y * pixelH).floorToDouble(),
            pixelW.ceilToDouble(),
            pixelH.ceilToDouble(),
          ),
          _paint..color = color,
        );
      }
    }
  }

  @override
  bool shouldRepaint(covariant _DotdartThumbhashPainter oldDelegate) {
    return oldDelegate.thumbWidth != thumbWidth ||
        oldDelegate.thumbHeight != thumbHeight ||
        oldDelegate.pixels != pixels ||
        oldDelegate.dominantColor != dominantColor;
  }
}

/// Returns a frame builder for [Image] that shows a thumbhash placeholder
/// until the image decodes, then swaps to the real image.
ImageFrameBuilder _dotdartImageFrameBuilder(
  int thumbWidth,
  int thumbHeight,
  List<Color> pixels,
  Color color,
) {
  return (context, child, frame, sync) {
    if (sync) return child;
    if (frame != null) return child;
    return CustomPaint(
      painter: _DotdartThumbhashPainter(
        thumbWidth,
        thumbHeight,
        pixels,
        color,
      ),
    );
  };
}
''';
  }
}
