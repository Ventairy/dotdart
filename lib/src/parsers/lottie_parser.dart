import 'dart:convert';
import 'dart:math' as math;

import '../models/lottie_animation.dart';
import '../models/lottie_composition.dart';
import '../models/lottie_fill_palette.dart';
import '../models/lottie_keyframe.dart';
import '../models/lottie_layer.dart';
import '../models/lottie_path_keyframe.dart';
import '../models/lottie_shape.dart';
import '../models/lottie_shape_enums.dart';
import '../models/lottie_text.dart';

part 'lottie_fill_parser.dart';

/// Exception thrown when the parser encounters an unsupported Lottie feature.
class DotdartUnsupportedFeatureException implements Exception {
  const DotdartUnsupportedFeatureException(this.message);

  /// Human-readable explanation of what is unsupported.
  final String message;

  @override
  String toString() => 'DotdartUnsupportedFeatureException: $message';
}

/// Exception thrown when a file looks like Lottie JSON but is structurally invalid.
class DotdartInvalidLottieException implements FormatException {
  /// Creates an invalid-Lottie exception with a package-consumer-facing [message].
  const DotdartInvalidLottieException(this.message);

  @override
  final String message;

  @override
  int? get offset => null;

  @override
  Object? get source => null;

  @override
  String toString() => 'DotdartInvalidLottieException: $message';
}

/// Parses a Lottie JSON string into a [LottieAnimation] model.
///
/// Throws [DotdartUnsupportedFeatureException] for features not yet supported.
/// Throws [DotdartInvalidLottieException] when required Lottie metadata is
/// missing or malformed.
class LottieParser {
  /// Parses [jsonString] as a Lottie animation.
  ///
  /// The JSON must have the standard Lottie top-level fields (`v`, `fr`, `w`,
  /// `h`, `layers`). Shape, precomposition, static text, and null controller
  /// layers are parsed. Other layer types are skipped with a warning returned
  /// in the result.
  static LottieParseResult parse(String jsonString) {
    try {
      return _parse(jsonString);
    } on DotdartUnsupportedFeatureException {
      rethrow;
    } on DotdartInvalidLottieException {
      rethrow;
    } on FormatException catch (error) {
      throw DotdartInvalidLottieException('Invalid JSON at \$: ${error.message}');
    } on Object catch (error) {
      throw DotdartInvalidLottieException('Malformed Lottie value at \$: $error');
    }
  }

  static LottieParseResult _parse(String jsonString) {
    final decoded = json.decode(jsonString);
    if (decoded is! Map<String, dynamic>) {
      throw const DotdartInvalidLottieException('Expected the Lottie file root to be a JSON object.');
    }

    final root = decoded;

    final warnings = <String>[];

    final fr = _requiredPositiveDouble(root, 'fr');
    final w = _requiredPositiveInt(root, 'w');
    final h = _requiredPositiveInt(root, 'h');
    final ip = (root['ip'] as num?)?.toInt() ?? 0;
    final op = _requiredPositiveInt(root, 'op');
    if (op <= ip) {
      throw DotdartInvalidLottieException('Expected Lottie "op" ($op) to be greater than "ip" ($ip).');
    }

    final nm = root['nm'] as String? ?? '';
    final fonts = _parseFonts(root['fonts']);
    final assetsRaw = _optionalList(root['assets'], path: r'$.assets');
    final assetMaps = <String, Map<String, dynamic>>{};
    for (var index = 0; index < assetsRaw.length; index++) {
      final path = '\$.assets[$index]';
      final asset = _requiredMap(assetsRaw[index], path: path);
      final id = asset['id'];
      if (id is! String || id.isEmpty) {
        throw DotdartInvalidLottieException('Expected a non-empty string at $path.id.');
      }
      if (assetMaps.containsKey(id)) {
        throw DotdartInvalidLottieException('Expected unique asset ids; found duplicate id "$id" at $path.id.');
      }
      assetMaps[id] = asset;
    }

    final compositionAssets = <String, Map<String, dynamic>>{
      for (final entry in assetMaps.entries)
        if (entry.value.containsKey('layers')) entry.key: entry.value,
    };
    final compositionIds = compositionAssets.keys.toSet();
    final compositions = <String, LottieComposition>{};
    for (final entry in compositionAssets.entries) {
      final asset = entry.value;
      final layers = _parseLayers(
        _optionalList(asset['layers'], path: '\$.assets["${entry.key}"].layers'),
        warnings,
        fonts: fonts,
        compositionIds: compositionIds,
        path: '\$.assets["${entry.key}"].layers',
      );
      compositions[entry.key] = LottieComposition(
        id: entry.key,
        width: _optionalPositiveInt(asset, 'w', path: '\$.assets["${entry.key}"]'),
        height: _optionalPositiveInt(asset, 'h', path: '\$.assets["${entry.key}"]'),
        layers: layers,
      );
    }
    _validateCompositionReferences(compositions);

    final layersRaw = _optionalList(root['layers'], path: r'$.layers');
    final layers = _parseLayers(
      layersRaw,
      warnings,
      fonts: fonts,
      compositionIds: compositionIds,
      path: r'$.layers',
    );

    for (final layer in [...layers, for (final composition in compositions.values) ...composition.layers]) {
      final reference = compositions[layer.referenceId];
      if (reference == null) continue;
      if ((layer.width ?? reference.width) == null || (layer.height ?? reference.height) == null) {
        throw DotdartInvalidLottieException(
          'Expected positive w and h on the layer referencing asset "${reference.id}" or on that asset.',
        );
      }
    }

    return LottieParseResult(
      animation: LottieAnimation(
        width: w,
        height: h,
        frameRate: fr,
        inPoint: ip,
        outPoint: op,
        name: nm,
        layers: layers,
        compositions: compositions,
      ),
      warnings: warnings,
    );
  }

  static List<LottieLayer> _parseLayers(
    List<dynamic> rawLayers,
    List<String> warnings, {
    required Map<String, ({String family, int weight, bool italic})> fonts,
    required Set<String> compositionIds,
    required String path,
  }) {
    final layers = <LottieLayer>[];
    final matteSourceIndexes = <int>{
      for (var index = 1; index < rawLayers.length; index++)
        if (_requiredMap(rawLayers[index], path: '$path[$index]')['tt'] case 1 || 2) index - 1,
    };
    for (var index = 0; index < rawLayers.length; index++) {
      final layerPath = '$path[$index]';
      final layer = _parseLayer(
        _requiredMap(rawLayers[index], path: layerPath),
        warnings,
        fonts: fonts,
        compositionIds: compositionIds,
        path: layerPath,
      );
      if (layer == null &&
          (matteSourceIndexes.contains(index) ||
              const [1, 2].contains(_requiredMap(rawLayers[index], path: layerPath)['tt']))) {
        throw DotdartUnsupportedFeatureException('$layerPath uses an unsupported layer type in a matte pair.');
      }
      final raw = _requiredMap(rawLayers[index], path: layerPath);
      if (raw['td'] != null && raw['td'] != 0 && !matteSourceIndexes.contains(index)) {
        throw DotdartUnsupportedFeatureException('$layerPath.td needs an adjacent masked layer.');
      }
      if (layer != null) layers.add(layer);
    }
    for (var index = 0; index < layers.length; index++) {
      if (layers[index].matte == LottieMatte.none) continue;
      if (index == 0 || layers[index - 1].matte != LottieMatte.none) {
        throw DotdartUnsupportedFeatureException('$path[$index] needs a preceding, unmasked alpha matte layer.');
      }
    }
    _validateLayerParents(layers, path: path);
    return layers;
  }

  static LottieLayer? _parseLayer(
    Map<String, dynamic> raw,
    List<String> warnings, {
    required Map<String, ({String family, int weight, bool italic})> fonts,
    required Set<String> compositionIds,
    required String path,
  }) {
    if (raw['tp'] != null) {
      throw DotdartUnsupportedFeatureException('$path uses a non-adjacent matte reference (tp).');
    }
    final matte = switch (raw['tt']) {
      null || 0 => LottieMatte.none,
      1 => LottieMatte.alpha,
      2 => LottieMatte.invertedAlpha,
      _ => throw DotdartUnsupportedFeatureException('$path.tt supports only alpha and inverted-alpha mattes.'),
    };
    final ty = raw['ty'] as int?;
    if (ty == null) return null;

    if (ty != 0 && ty != 3 && ty != 4 && ty != 5) {
      final nm = raw['nm'] as String? ?? 'unknown';
      warnings.add('Skipping unsupported layer "$nm" (ty: $ty).');
      return null;
    }

    final nm = raw['nm'] as String? ?? '';
    final ks = _optionalMap(raw['ks'], path: '$path.ks');
    final shapesRaw = ty == 4 ? _optionalList(raw['shapes'], path: '$path.shapes') : const <dynamic>[];
    final ip = (raw['ip'] as num?)?.toInt() ?? 0;
    final op = (raw['op'] as num?)?.toInt() ?? 0;
    final referenceId = raw['refId'] as String?;
    if (ty == 0 && (referenceId == null || !compositionIds.contains(referenceId))) {
      throw DotdartInvalidLottieException('Expected $path.refId to reference a Lottie precomposition asset.');
    }
    if (ty == 0 && raw['tm'] != null) {
      throw DotdartUnsupportedFeatureException('$path uses precomposition time remapping.');
    }

    LottieGroup? shapeTree;
    final shapeGroups = <LottieGroup>[];
    if (shapesRaw.isNotEmpty) {
      final parsedTree = _parseShapeGroup({'ty': 'gr', 'it': shapesRaw}, warnings, path: '$path.shapes');
      if (parsedTree != null) {
        final flattenedGroups = _flattenGroups(parsedTree);
        _validateAnimatedNestedPaints(
          parsedTree,
          flattenedGroups,
          path: '$path.shapes',
        );
        _validateTrimmedNestedPaints(
          parsedTree,
          flattenedGroups,
          path: '$path.shapes',
        );
        _validateNestedGroupOpacity(
          parsedTree,
          flattenedGroups,
          path: '$path.shapes',
        );
        if (flattenedGroups.any((group) => group.repeater != null) &&
            (flattenedGroups.any(
                  (group) => group.repeater != null && group.items.whereType<LottieStroke>().isNotEmpty,
                ) ||
                !_hasExactFlattenedPaintOwnership(parsedTree, flattenedGroups) ||
                _requiresHierarchyForNestedStrokeScale(parsedTree))) {
          throw DotdartUnsupportedFeatureException('$path requires each repeated rectangle to own its fill.');
        }
        _validateAnimatedPrimitives(parsedTree, flattenedGroups, path: '$path.shapes');
        shapeTree = parsedTree;
        shapeGroups.addAll(flattenedGroups);
      }
    }

    final position = ks['p'] as Map<String, dynamic>?;

    return LottieLayer(
      name: nm,
      shapeGroups: shapeGroups,
      shapeTree: shapeTree,
      layerIndex: _optionalInt(raw['ind'], path: '$path.ind'),
      parentIndex: _optionalInt(raw['parent'], path: '$path.parent'),
      referenceId: referenceId,
      width: ty == 0 ? _optionalPositiveInt(raw, 'w', path: path) : null,
      height: ty == 0 ? _optionalPositiveInt(raw, 'h', path: path) : null,
      matte: matte,
      text: ty == 5 ? _parseText(raw, fonts, path: path) : null,
      masks: _parseMasks(raw['masksProperties'], path: '$path.masksProperties'),
      opacity: _parseAnimatedScalar(ks['o'] as Map<String, dynamic>?),
      rotation: ks['r'] == null ? null : _parseAnimatedScalar(ks['r'] as Map<String, dynamic>?),
      positionX: _parsePositionAxis(position, 0, path: '$path.ks.p'),
      positionY: _parsePositionAxis(position, 1, path: '$path.ks.p'),
      anchorX: _parseStaticArrayValue(ks['a'] as Map<String, dynamic>?, 0),
      anchorY: _parseStaticArrayValue(ks['a'] as Map<String, dynamic>?, 1),
      scaleX: ks['s'] == null ? null : _parseAnimatedScalarFromArray(ks['s'] as Map<String, dynamic>?, 0),
      scaleY: ks['s'] == null ? null : _parseAnimatedScalarFromArray(ks['s'] as Map<String, dynamic>?, 1),
      inPoint: ip,
      outPoint: op,
      startTime: (raw['st'] as num?)?.toDouble() ?? 0,
      stretch: (raw['sr'] as num?)?.toDouble() ?? 1,
    );
  }

  static void _validateLayerParents(List<LottieLayer> layers, {required String path}) {
    final layersByIndex = <int, LottieLayer>{};
    final parentIndexes = layers.map((layer) => layer.parentIndex).whereType<int>().toSet();
    for (final layer in layers) {
      final layerIndex = layer.layerIndex;
      if (layerIndex == null) continue;
      if (layersByIndex.containsKey(layerIndex) && parentIndexes.contains(layerIndex)) {
        throw DotdartInvalidLottieException('Expected unique layer indexes at $path; found duplicate ind $layerIndex.');
      }
      layersByIndex[layerIndex] = layer;
    }

    for (final layer in layers) {
      var parentIndex = layer.parentIndex;
      if (parentIndex == null) continue;
      final visited = <int>{};
      final layerIndex = layer.layerIndex;
      if (layerIndex != null) visited.add(layerIndex);
      while (parentIndex != null) {
        final parent = layersByIndex[parentIndex];
        if (parent == null) {
          throw DotdartInvalidLottieException(
            'Expected parent $parentIndex for layer "${layer.name}" to reference a parsed layer at $path.',
          );
        }
        if (!visited.add(parentIndex)) {
          throw DotdartInvalidLottieException('Expected an acyclic layer parent hierarchy at $path.');
        }
        parentIndex = parent.parentIndex;
      }
    }
  }

  static int? _optionalPositiveInt(Map<String, dynamic> raw, String key, {required String path}) {
    if (!raw.containsKey(key)) return null;
    try {
      return _requiredPositiveInt(raw, key);
    } on DotdartInvalidLottieException {
      throw DotdartInvalidLottieException('Expected $path.$key to be a positive number.');
    }
  }

  static void _validateCompositionReferences(Map<String, LottieComposition> compositions) {
    final visiting = <String>{};
    final visited = <String>{};
    for (final id in compositions.keys) {
      _visitComposition(id, compositions, visiting, visited);
    }
  }

  static void _visitComposition(
    String id,
    Map<String, LottieComposition> compositions,
    Set<String> visiting,
    Set<String> visited,
  ) {
    if (visited.contains(id)) return;
    if (!visiting.add(id)) {
      throw DotdartInvalidLottieException('Expected an acyclic precomposition graph; found a cycle at asset "$id".');
    }
    for (final layer in compositions[id]!.layers) {
      final referenceId = layer.referenceId;
      if (referenceId != null) {
        _visitComposition(referenceId, compositions, visiting, visited);
      }
    }
    visiting.remove(id);
    visited.add(id);
  }

  static Map<String, ({String family, int weight, bool italic})> _parseFonts(Object? raw) {
    if (raw == null) return const {};
    final fonts = _requiredMap(raw, path: r'$.fonts');
    final list = _optionalList(fonts['list'], path: r'$.fonts.list');
    final result = <String, ({String family, int weight, bool italic})>{};
    for (var index = 0; index < list.length; index++) {
      final font = _requiredMap(list[index], path: '\$.fonts.list[$index]');
      final name = font['fName'];
      final family = font['fFamily'];
      if (name is! String || family is! String) continue;
      final style = (font['fStyle'] as String? ?? '').toLowerCase();
      result[name] = (
        family: family,
        weight: _fontWeight(style),
        italic: style.contains('italic'),
      );
    }
    return result;
  }

  static int _fontWeight(String style) {
    if (style.contains('thin')) return 100;
    if (style.contains('extralight') || style.contains('ultralight')) return 200;
    if (style.contains('light')) return 300;
    if (style.contains('medium')) return 500;
    if (style.contains('semibold') || style.contains('demibold')) return 600;
    if (style.contains('extrabold') || style.contains('ultrabold')) return 800;
    if (style.contains('bold')) return 700;
    if (style.contains('black') || style.contains('heavy')) return 900;
    return 400;
  }

  static LottieText _parseText(
    Map<String, dynamic> raw,
    Map<String, ({String family, int weight, bool italic})> fonts, {
    required String path,
  }) {
    final text = _requiredMap(raw['t'], path: '$path.t');
    final document = _requiredMap(text['d'], path: '$path.t.d');
    final keyframes = _optionalList(document['k'], path: '$path.t.d.k');
    if (keyframes.length != 1) {
      throw DotdartUnsupportedFeatureException(
        '$path uses animated text documents; only one static text document is supported.',
      );
    }
    final keyframe = _requiredMap(keyframes.single, path: '$path.t.d.k[0]');
    final style = _requiredMap(keyframe['s'], path: '$path.t.d.k[0].s');
    final value = style['t'];
    final fontName = style['f'];
    final fontSize = style['s'];
    if (value is! String || fontName is! String || fontSize is! num) {
      throw DotdartInvalidLottieException('Expected static text, font, and size at $path.t.d.k[0].s.');
    }
    final font = fonts[fontName] ?? (family: fontName, weight: 400, italic: false);
    final color = _numberList(style['fc'], path: '$path.t.d.k[0].s.fc');
    final box = style['sz'] == null ? const <double>[] : _numberList(style['sz'], path: '$path.t.d.k[0].s.sz');
    return LottieText(
      value: value,
      fontFamily: font.family,
      fontWeight: font.weight,
      italic: font.italic,
      fontSize: fontSize.toDouble(),
      lineHeight: (style['lh'] as num?)?.toDouble() ?? fontSize.toDouble(),
      tracking: (style['tr'] as num?)?.toDouble() ?? 0,
      justification: (style['j'] as num?)?.toInt() ?? 0,
      colorR: color.isNotEmpty ? color[0] : 0,
      colorG: color.length > 1 ? color[1] : 0,
      colorB: color.length > 2 ? color[2] : 0,
      colorA: color.length > 3 ? color[3] : 1,
      boxWidth: box.isNotEmpty ? box[0] : null,
      boxHeight: box.length > 1 ? box[1] : null,
    );
  }

  static List<LottiePath> _parseMasks(Object? raw, {required String path}) {
    final masks = _optionalList(raw, path: path);
    final result = <LottiePath>[];
    for (var index = 0; index < masks.length; index++) {
      final maskPath = '$path[$index]';
      final mask = _requiredMap(masks[index], path: maskPath);
      if ((mask['mode'] as String? ?? 'a') != 'a' || (mask['inv'] as bool? ?? false)) {
        throw DotdartUnsupportedFeatureException(
          '$maskPath uses a mask mode other than a non-inverted additive mask.',
        );
      }
      final property = _requiredMap(mask['pt'], path: '$maskPath.pt');
      if ((property['a'] as num?)?.toInt() == 1) {
        throw DotdartUnsupportedFeatureException('$maskPath uses an animated mask path.');
      }
      final opacity = _staticPropertyValue(mask['o'], path: '$maskPath.o', fallback: 100);
      if (opacity != 100) {
        throw DotdartUnsupportedFeatureException('$maskPath uses mask opacity other than 100%.');
      }
      final expansion = _staticPropertyValue(mask['x'], path: '$maskPath.x', fallback: 0);
      if (expansion != 0) {
        throw DotdartUnsupportedFeatureException('$maskPath uses non-zero mask expansion.');
      }
      result.add(_parsePathGeometry(property['k'], path: '$maskPath.pt.k', direction: 1));
    }
    return result;
  }

  static double _staticPropertyValue(Object? raw, {required String path, required double fallback}) {
    if (raw == null) return fallback;
    final property = _requiredMap(raw, path: path);
    if ((property['a'] as num?)?.toInt() == 1) {
      throw DotdartUnsupportedFeatureException('$path is animated.');
    }
    final value = property['k'];
    if (value is num) return value.toDouble();
    if (value is List<dynamic> && value.isNotEmpty && value.first is num) {
      return (value.first as num).toDouble();
    }
    throw DotdartInvalidLottieException('Expected a static value at $path.k.');
  }

  static List<double> _numberList(Object? raw, {required String path}) {
    if (raw is! List<dynamic>) {
      throw DotdartInvalidLottieException('Expected a list of numbers at $path.');
    }
    final result = <double>[];
    for (final value in raw) {
      if (value is! num) {
        throw DotdartInvalidLottieException('Expected a list of numbers at $path.');
      }
      result.add(value.toDouble());
    }
    return result;
  }

  static LottieGroup? _parseShapeGroup(Map<String, dynamic> raw, List<String> warnings, {required String path}) {
    final ty = raw['ty'] as String?;
    if (ty != 'gr') {
      warnings.add('Skipping non-group shape (ty: "$ty") — only groups (ty: "gr") are supported at the top level.');
      return null;
    }

    final nm = raw['nm'] as String? ?? '';
    final it = _optionalList(raw['it'], path: '$path.it');

    final items = <LottieShape>[];
    LottieRepeater? repeater;
    var hasTrimPath = false;
    for (var index = 0; index < it.length; index++) {
      final itemPath = '$path.it[$index]';
      final data = _requiredMap(it[index], path: itemPath);
      if (data['ty'] == 'rp') {
        final types = it.map((value) => _requiredMap(value, path: path)['ty']).toList();
        if (types case ['rc', 'gf' || 'fl', 'rp'] || ['rc', 'gf' || 'fl', 'rp', 'tr']) {
          repeater = _parseRepeater(data, path: itemPath);
          continue;
        }
        throw DotdartUnsupportedFeatureException('$itemPath needs a repeater after one rectangle and its fill.');
      }
      final item = _parseShapeItem(data, warnings, path: itemPath);
      if (item != null) {
        if (item is LottieTrimPath && hasTrimPath) {
          throw DotdartUnsupportedFeatureException('$path contains more than one trim-path modifier.');
        }
        if (item is LottieTrimPath) hasTrimPath = true;
        items.add(item);
      }
    }
    // An inherited gradient belongs to the parent coordinate system. Flattening
    // would incorrectly move its endpoints along with the nested geometry.
    if (items.any((item) => item is LottieGroup) &&
        items.whereType<LottieFill>().any((fill) => fill.palette?.geometry != null)) {
      throw DotdartUnsupportedFeatureException(
        '$path mixes a gradient fill with nested groups. Move the fill into the group containing its geometry.',
      );
    }
    if (hasTrimPath) {
      for (final item in items) {
        if (item is LottiePath && item.hasAnimatedGeometry) {
          throw DotdartUnsupportedFeatureException('$path combines animated path geometry with a trim path.');
        }
        final direction = switch (item) {
          LottiePath() => item.direction,
          LottieRect() => item.direction,
          LottieEllipse() => item.direction,
          _ => 1,
        };
        if (direction == 3) {
          throw DotdartUnsupportedFeatureException('$path combines a trim path with reversed shape direction.');
        }
      }
    }

    return LottieGroup(name: nm, items: items, repeater: repeater);
  }

  static LottieRepeater _parseRepeater(Map<String, dynamic> raw, {required String path}) {
    final transform = _requiredMap(raw['tr'], path: '$path.tr');
    double value(Map<String, dynamic> owner, String key, double fallback, {int axis = 0}) {
      if (owner[key] == null) return fallback;
      final property = _requiredMap(owner[key], path: '$path.$key');
      if (property['a'] == 1 || property['s'] == true || property['x'] is String) {
        throw DotdartUnsupportedFeatureException('$path requires static repeater properties.');
      }
      return _staticValue(property, axis);
    }

    final copies = value(raw, 'c', 1);
    if (copies != copies.truncateToDouble() ||
        copies < 1 ||
        copies > 64 ||
        (raw['m'] ?? 1) != 1 ||
        value(raw, 'o', 0) != 0 ||
        value(transform, 'r', 0) != 0 ||
        value(transform, 's', 100) != 100 ||
        value(transform, 's', 100, axis: 1) != 100 ||
        value(transform, 'sk', 0) != 0) {
      throw DotdartUnsupportedFeatureException(
        '$path supports 1–64 translated copies, zero offset, and composite mode 1.',
      );
    }
    return (
      copies: copies.toInt(),
      dx: value(transform, 'p', 0),
      dy: value(transform, 'p', 0, axis: 1),
      startOpacity: value(transform, 'so', 100) / 100,
      endOpacity: value(transform, 'eo', 100) / 100,
    );
  }

  static List<LottieGroup> _flattenGroups(
    LottieGroup group, {
    List<LottieGroupTransform> ancestors = const [],
    LottieFill? inheritedFill,
    LottieStroke? inheritedStroke,
  }) {
    final transforms = [...ancestors, ...group.items.whereType<LottieGroupTransform>()];
    final fill = group.items.whereType<LottieFill>().lastOrNull ?? inheritedFill;
    final stroke = group.items.whereType<LottieStroke>().lastOrNull ?? inheritedStroke;
    if (!group.items.any((item) => item is LottieGroup)) {
      return [
        LottieGroup(
          name: group.name,
          ancestorTransforms: ancestors,
          repeater: group.repeater,
          items: [
            ...group.items,
            if (!group.items.any((item) => item is LottieFill) && fill != null) fill,
            if (!group.items.any((item) => item is LottieStroke) && stroke != null) stroke,
          ],
        ),
      ];
    }
    if (group.items.any((item) => item is LottieTrimPath)) {
      throw const DotdartUnsupportedFeatureException('Trim paths spanning nested groups are not supported.');
    }
    final result = <LottieGroup>[];
    var shapes = <LottieShape>[];
    for (final item in group.items) {
      if (item is LottieGroup) {
        if (shapes.isNotEmpty) {
          result.add(LottieGroup(name: group.name, ancestorTransforms: transforms, items: [...shapes, ?fill, ?stroke]));
          shapes = [];
        }
        result.addAll(_flattenGroups(item, ancestors: transforms, inheritedFill: fill, inheritedStroke: stroke));
      } else if (item is! LottieFill && item is! LottieStroke && item is! LottieGroupTransform) {
        shapes.add(item);
      }
    }
    if (shapes.isNotEmpty) {
      result.add(LottieGroup(name: group.name, ancestorTransforms: transforms, items: [...shapes, ?fill, ?stroke]));
    }
    return result;
  }

  static void _validateAnimatedNestedPaints(
    LottieGroup root,
    List<LottieGroup> flattenedGroups, {
    required String path,
  }) {
    if (!_requiresAnimatedNestedFlattening(root) || root.rotatingChildWithSharedFill != null) return;

    for (final paint in _nestedPaints(root)) {
      final occurrences = flattenedGroups.expand((group) => group.items).where((item) => identical(item, paint)).length;
      if (occurrences == 1) continue;
      throw DotdartUnsupportedFeatureException(
        '$path combines animated nested-group transforms with a paint stack that cannot be preserved exactly. '
        'Move the animation to a layer transform or flatten the affected groups before exporting.',
      );
    }

    _validateAnimatedNestedStrokeScale(root, path: path);
  }

  static void _validateAnimatedPrimitives(LottieGroup root, List<LottieGroup> groups, {required String path}) {
    late final needsHierarchy =
        !_hasExactFlattenedPaintOwnership(root, groups) || _requiresHierarchyForNestedStrokeScale(root);
    for (final group in groups) {
      final ellipse = group.items.whereType<LottieEllipse>().any((shape) => shape.hasAnimatedSize);
      final rectangles = group.items.whereType<LottieRect>();
      if (!ellipse && !rectangles.any((rect) => rect.hasAnimatedGeometry)) continue;
      final geometry = group.items.where((item) => item is LottiePath || item is LottieEllipse || item is LottieRect);
      final rectangular = geometry.every((item) => item is LottieRect && item.direction == 1);
      if ((geometry.length == 1 || rectangular) && group.items.whereType<LottieTrimPath>().isEmpty && !needsHierarchy) {
        continue;
      }
      final kind = ellipse ? 'ellipse' : 'rectangle';
      final property = ellipse || rectangles.any((rect) => rect.hasAnimatedSize) ? 'size' : 'position';
      throw DotdartUnsupportedFeatureException(
        '$path uses animated $kind $property with unsupported compound geometry, nested paints, or a trim path. '
        'Place the $kind and its paint in a separate shape layer.',
      );
    }
  }

  static void _validateTrimmedNestedPaints(
    LottieGroup root,
    List<LottieGroup> flattenedGroups, {
    required String path,
  }) {
    if (!_containsNestedTrimPath(root)) return;
    if (_hasExactFlattenedPaintOwnership(root, flattenedGroups) && !_requiresHierarchyForNestedStrokeScale(root)) {
      return;
    }
    throw DotdartUnsupportedFeatureException(
      '$path combines trim paths with a nested paint stack that cannot be preserved exactly. '
      'Flatten the affected groups before exporting.',
    );
  }

  static void _validateNestedGroupOpacity(
    LottieGroup root,
    List<LottieGroup> flattenedGroups, {
    required String path,
  }) {
    if (!_containsPartialGroupOpacity(root)) return;
    final requiresHierarchy =
        !_hasExactFlattenedPaintOwnership(root, flattenedGroups) || _requiresHierarchyForNestedStrokeScale(root);
    if (!requiresHierarchy && !_hasUnsafeNestedPartialGroupOpacity(root, flattenedGroups)) return;
    throw DotdartUnsupportedFeatureException(
      '$path uses partial group opacity across multiple draws or a nested paint stack that requires atomic compositing. '
      'Flatten or precompose the affected group before exporting.',
    );
  }

  static bool _hasExactFlattenedPaintOwnership(LottieGroup root, List<LottieGroup> flattenedGroups) {
    for (final paint in _nestedPaints(root)) {
      final occurrences = flattenedGroups.expand((group) => group.items).where((item) => identical(item, paint)).length;
      if (occurrences != 1) return false;
    }
    return true;
  }

  static bool _containsNestedTrimPath(LottieGroup group) {
    for (final item in group.items) {
      if (item is LottieTrimPath) return true;
      if (item is LottieGroup && _containsNestedTrimPath(item)) return true;
    }
    return false;
  }

  static bool _containsPartialGroupOpacity(LottieGroup group) {
    for (final item in group.items) {
      if (item is LottieGroupTransform && item.opacity != 0 && item.opacity != 100) return true;
      if (item is LottieGroup && _containsPartialGroupOpacity(item)) return true;
    }
    return false;
  }

  static bool _hasUnsafeNestedPartialGroupOpacity(
    LottieGroup group,
    List<LottieGroup> flattenedGroups, {
    int depth = 0,
  }) {
    if (depth > 0) {
      for (final transform in group.items.whereType<LottieGroupTransform>()) {
        if (transform.opacity == 0 || transform.opacity == 100) continue;
        var paintOperationCount = 0;
        for (final flattenedGroup in flattenedGroups) {
          final containsTransform =
              flattenedGroup.ancestorTransforms.any((item) => identical(item, transform)) ||
              flattenedGroup.items.whereType<LottieGroupTransform>().any((item) => identical(item, transform));
          if (!containsTransform) continue;
          paintOperationCount += _flatGroupPaintOperationCount(flattenedGroup);
        }
        if (paintOperationCount > 1) return true;
      }
    }
    for (final item in group.items) {
      if (item is LottieGroup && _hasUnsafeNestedPartialGroupOpacity(item, flattenedGroups, depth: depth + 1)) {
        return true;
      }
    }
    return false;
  }

  static int _flatGroupPaintOperationCount(LottieGroup group) {
    final shapes = group.items
        .where((item) => item is LottiePath || item is LottieRect || item is LottieEllipse)
        .toList();
    if (shapes.isEmpty) return 0;
    final fill = group.items.whereType<LottieFill>().lastOrNull;
    final strokeCount = group.items.whereType<LottieStroke>().where((stroke) => stroke.canDraw).length;
    final hasFill = fill != null && fill.opacity > 0;
    if (group.items.any((item) => item is LottieTrimPath)) {
      return (hasFill ? 1 : 0) + strokeCount;
    }
    final result = hasFill ? 1 : 0;
    if (strokeCount == 0) return result;
    final compoundStroke = !hasFill && shapes.length > 1 && shapes.every((shape) => shape is LottiePath);
    return result + strokeCount * (compoundStroke ? 1 : shapes.length);
  }

  static bool _requiresAnimatedNestedFlattening(LottieGroup group) {
    for (var itemIndex = 0; itemIndex < group.items.length; itemIndex++) {
      final item = group.items[itemIndex];
      if (item is LottieGroup && _requiresAnimatedNestedFlattening(item)) return true;
      if (!_isVisiblePaint(item)) continue;
      for (var precedingIndex = 0; precedingIndex < itemIndex; precedingIndex++) {
        final preceding = group.items[precedingIndex];
        if (preceding is LottieGroup && _containsAnimatedGroupTransform(preceding)) return true;
      }
    }
    return false;
  }

  static Iterable<LottieShape> _nestedPaints(LottieGroup group) sync* {
    for (final item in group.items) {
      if (_isVisiblePaint(item)) yield item;
      if (item is LottieGroup) yield* _nestedPaints(item);
    }
  }

  static bool _isVisiblePaint(LottieShape shape) {
    return switch (shape) {
      LottieFill(:final opacity) => opacity > 0,
      LottieStroke() => shape.canDraw,
      _ => false,
    };
  }

  static bool _containsAnimatedGroupTransform(LottieGroup group) {
    for (final item in group.items) {
      if (item is LottieGroupTransform &&
          (_hasChangingScalar(item.animatedPositionX) ||
              _hasChangingScalar(item.animatedPositionY) ||
              item.animatedRotation != null ||
              item.animatedScaleX != null ||
              item.animatedScaleY != null)) {
        return true;
      }
      if (item is LottieGroup && _containsAnimatedGroupTransform(item)) return true;
    }
    return false;
  }

  static bool _hasChangingScalar(LottieAnimatedScalar? scalar) {
    if (scalar == null || !scalar.animated || scalar.keyframes.isEmpty) return false;
    final initial = scalar.keyframes.first.start;
    return scalar.keyframes.any(
      (keyframe) =>
          keyframe.motionSamples.isNotEmpty ||
          keyframe.start != initial ||
          keyframe.end != null && keyframe.end != initial,
    );
  }

  static void _validateAnimatedNestedStrokeScale(LottieGroup group, {required String path}) {
    for (var itemIndex = 0; itemIndex < group.items.length; itemIndex++) {
      final item = group.items[itemIndex];
      if (item is LottieGroup) {
        _validateAnimatedNestedStrokeScale(item, path: path);
      }
      if (item is! LottieStroke || !item.canDraw) continue;
      for (var precedingIndex = 0; precedingIndex < itemIndex; precedingIndex++) {
        final preceding = group.items[precedingIndex];
        if (preceding is! LottieGroup || !_containsAnimatedGroupTransform(preceding)) continue;
        if (!_containsNonIdentityGroupScale(preceding)) continue;
        throw DotdartUnsupportedFeatureException(
          '$path applies a parent stroke across animated, scaled nested geometry. '
          'Move the animation to a layer transform or flatten the affected group before exporting.',
        );
      }
    }
  }

  static bool _requiresHierarchyForNestedStrokeScale(LottieGroup group) {
    for (var itemIndex = 0; itemIndex < group.items.length; itemIndex++) {
      final item = group.items[itemIndex];
      if (item is LottieGroup && _requiresHierarchyForNestedStrokeScale(item)) return true;
      if (item is! LottieStroke || !item.canDraw) continue;
      for (var precedingIndex = 0; precedingIndex < itemIndex; precedingIndex++) {
        final preceding = group.items[precedingIndex];
        if (preceding is LottieGroup && _containsNonIdentityGroupScale(preceding)) return true;
      }
    }
    return false;
  }

  static bool _containsNonIdentityGroupScale(LottieGroup group) {
    for (final item in group.items) {
      if (item is LottieGroupTransform && item.hasScale) return true;
      if (item is LottieGroup && _containsNonIdentityGroupScale(item)) return true;
    }
    return false;
  }

  static LottieShape? _parseShapeItem(
    Map<String, dynamic> raw,
    List<String> warnings, {
    required String path,
  }) {
    final ty = raw['ty'] as String?;
    if (ty == null) return null;

    switch (ty) {
      case 'gr':
        return _parseShapeGroup(raw, warnings, path: path);
      case 'sh':
        return _parsePath(raw, path: path);
      case 'rc':
        return _parseRect(raw, path: path);
      case 'el':
        return _parseEllipse(raw);
      case 'fl':
        if ((raw['c'] as Map<String, dynamic>?)?['a'] == 1) return _LottieFillParser.parse(raw, path: path);
        return _parseFill(raw, path: path);
      case 'gf':
        return _LottieFillParser.parse(raw, path: path);
      case 'st':
        return _parseStroke(raw, path: path);
      case 'tm':
        return _parseTrimPath(raw, path: path);
      case 'tr':
        return _parseGroupTransform(raw, path: path);
      default:
        warnings.add('Skipping unsupported shape type "$ty".');
        return null;
    }
  }

  static LottiePath _parsePath(Map<String, dynamic> raw, {required String path}) {
    final property = _requiredMap(raw['ks'], path: '$path.ks');
    final direction = (raw['d'] as num?)?.toInt() ?? 1;
    if (property['a'] != 1) {
      return _parsePathGeometry(property['k'], path: '$path.ks.k', direction: direction);
    }
    final entries = _optionalList(property['k'], path: '$path.ks.k');
    if (entries.isEmpty) {
      throw DotdartInvalidLottieException('Expected path keyframes at $path.ks.k.');
    }
    final frames = <Map<String, dynamic>>[];
    final starts = <LottiePath>[];
    final ends = <LottiePath?>[];
    final times = <double>[];
    for (var index = 0; index < entries.length; index++) {
      final location = '$path.ks.k[$index]';
      final frame = _requiredMap(entries[index], path: location);
      frames.add(frame);
      final time = _finitePathNumber(frame['t'], path: '$location.t');
      if (times.isNotEmpty && time <= times.last) {
        throw DotdartInvalidLottieException('Expected strictly increasing path keyframe times at $location.t.');
      }
      times.add(time);
      final start = frame['s'];
      if (start == null && index == entries.length - 1 && starts.isNotEmpty) {
        final previous = frames[index - 1];
        final end = ends.last ?? (previous['h'] == 1 ? starts.last : null);
        if (end == null) {
          throw DotdartInvalidLottieException(
            'Expected a terminal path pose at $location.s or the previous keyframe.e.',
          );
        }
        starts.add(end);
      } else {
        starts.add(_parsePathPose(start, path: '$location.s', direction: direction));
      }
      ends.add(frame['e'] == null ? null : _parsePathPose(frame['e'], path: '$location.e', direction: direction));
      for (final pose in [starts.last, ?ends.last]) {
        if (pose.vertices.length != starts.first.vertices.length || pose.closed != starts.first.closed) {
          throw DotdartUnsupportedFeatureException(
            '$location changes the path vertex count or whether the path is closed. '
            'Export path keyframes with matching geometry.',
          );
        }
      }
    }
    final keyframes = <LottiePathKeyframe>[];
    for (var index = 0; index < frames.length; index++) {
      final frame = frames[index];
      final next = index + 1 < frames.length ? frames[index + 1] : null;
      final outgoing = _optionalMap(frame['o'], path: '$path.ks.k[$index].o');
      final incoming = _optionalMap(frame['i'] ?? next?['i'], path: '$path.ks.k[$index].i');
      keyframes.add(
        LottiePathKeyframe(
          start: starts[index],
          end: index + 1 < starts.length ? starts[index + 1] : starts[index],
          timing: LottieScalarKeyframe(
            time: times[index],
            start: 0,
            end: 1,
            hold: frame['h'] == 1,
            outX: _pathEasing(outgoing, 'x', path: '$path.ks.k[$index].o', horizontal: true),
            outY: _pathEasing(outgoing, 'y', path: '$path.ks.k[$index].o'),
            inX: _pathEasing(incoming, 'x', path: '$path.ks.k[$index].i', horizontal: true),
            inY: _pathEasing(incoming, 'y', path: '$path.ks.k[$index].i'),
          ),
        ),
      );
    }
    final first = starts.first;
    return LottiePath(
      vertices: first.vertices,
      inTangents: first.inTangents,
      outTangents: first.outTangents,
      closed: first.closed,
      direction: direction,
      keyframes: List.unmodifiable(keyframes),
    );
  }

  static double? _pathEasing(Map<String, dynamic> raw, String key, {required String path, bool horizontal = false}) {
    final value = raw[key];
    if (value == null) return null;
    final number = _finitePathNumber(value is List && value.isNotEmpty ? value.first : value, path: '$path.$key');
    if (horizontal && (number < 0 || number > 1)) {
      throw DotdartInvalidLottieException('Expected an easing X coordinate between zero and one at $path.$key.');
    }
    return number;
  }

  static LottiePath _parsePathPose(Object? raw, {required String path, required int direction}) {
    if (raw is! List || raw.length != 1) {
      throw DotdartInvalidLottieException('Expected one path pose at $path.');
    }
    return _parsePathGeometry(raw.single, path: '$path[0]', direction: direction);
  }

  static LottiePath _parsePathGeometry(Object? raw, {required String path, required int direction}) {
    final shape = _requiredMap(raw, path: path);
    final vertices = _pathPoints(shape['v'], path: '$path.v');
    final incoming = _pathPoints(shape['i'], path: '$path.i');
    final outgoing = _pathPoints(shape['o'], path: '$path.o');
    if (vertices.isEmpty || incoming.length != vertices.length || outgoing.length != vertices.length) {
      throw DotdartInvalidLottieException('Expected matching non-empty vertex and tangent lists at $path.');
    }
    final closed = shape['c'];
    if (closed != null && closed is! bool) {
      throw DotdartInvalidLottieException('Expected a boolean at $path.c.');
    }
    return LottiePath(
      vertices: vertices,
      inTangents: incoming,
      outTangents: outgoing,
      closed: closed as bool? ?? false,
      direction: direction,
    );
  }

  static List<List<double>> _pathPoints(Object? raw, {required String path}) {
    final points = _optionalList(raw, path: path);
    return List.unmodifiable([
      for (var index = 0; index < points.length; index++) _pathPoint(points[index], path: '$path[$index]'),
    ]);
  }

  static List<double> _pathPoint(Object? raw, {required String path}) {
    if (raw is! List || raw.length != 2) {
      throw DotdartInvalidLottieException('Expected a two-coordinate path point at $path.');
    }
    return List.unmodifiable([
      _finitePathNumber(raw[0], path: '$path[0]'),
      _finitePathNumber(raw[1], path: '$path[1]'),
    ]);
  }

  static double _finitePathNumber(Object? raw, {required String path}) {
    if (raw is num && raw.isFinite) return raw.toDouble();
    throw DotdartInvalidLottieException('Expected a finite number at $path.');
  }

  static LottieRect _parseRect(Map<String, dynamic> raw, {required String path}) {
    final p = _optionalMap(raw['p'], path: '$path.p');
    final s = raw['s'] as Map<String, dynamic>? ?? {};
    final d = (raw['d'] as num?)?.toInt() ?? 1;

    final animatedOrSplit = p['a'] == 1 || p['s'] == true || p['s'] == 1;
    final x = animatedOrSplit ? _parsePositionAxis(p, 0, path: '$path.p') : null;
    final y = animatedOrSplit ? _parsePositionAxis(p, 1, path: '$path.p') : null;
    double initialPosition(LottieAnimatedScalar? axis, int index) {
      if (axis == null) return _staticValue(p, index);
      if (!axis.animated) return axis.staticValue;
      if (axis.keyframes.isEmpty) throw DotdartInvalidLottieException('Expected position keyframes at $path.p.');
      return axis.keyframes.first.start;
    }

    final width = s['a'] == 1 ? _parseAnimatedScalarFromArray(s, 0) : null;
    final height = s['a'] == 1 ? _parseAnimatedScalarFromArray(s, 1) : null;
    return LottieRect(
      positionX: initialPosition(x, 0),
      positionY: initialPosition(y, 1),
      animatedPositionX: _hasChangingScalar(x) ? x : null,
      animatedPositionY: _hasChangingScalar(y) ? y : null,
      width: width?.keyframes.first.start ?? _staticValue(s, 0),
      height: height?.keyframes.first.start ?? _staticValue(s, 1),
      animatedWidth: _hasChangingScalar(width) ? width : null,
      animatedHeight: _hasChangingScalar(height) ? height : null,
      cornerRadius: _staticPropertyValue(raw['r'], path: '$path.r', fallback: 0),
      direction: d,
    );
  }

  static LottieEllipse _parseEllipse(Map<String, dynamic> raw) {
    final p = raw['p'] as Map<String, dynamic>? ?? {};
    final s = raw['s'] as Map<String, dynamic>? ?? {};
    final d = (raw['d'] as num?)?.toInt() ?? 1;

    final width = s['a'] == 1 ? _parseAnimatedScalarFromArray(s, 0) : null;
    final height = s['a'] == 1 ? _parseAnimatedScalarFromArray(s, 1) : null;
    return LottieEllipse(
      positionX: _staticValue(p, 0),
      positionY: _staticValue(p, 1),
      width: width?.keyframes.first.start ?? _staticValue(s, 0),
      height: height?.keyframes.first.start ?? _staticValue(s, 1),
      animatedWidth: _hasChangingScalar(width) ? width : null,
      animatedHeight: _hasChangingScalar(height) ? height : null,
      direction: d,
    );
  }

  static LottieFill _parseFill(Map<String, dynamic> raw, {required String path}) {
    final c = raw['c'] as Map<String, dynamic>? ?? {};
    final r = (raw['r'] as num?)?.toInt() ?? 1;

    final color = _staticColor(c);
    return LottieFill(
      colorR: color[0],
      colorG: color[1],
      colorB: color[2],
      colorA: color[3],
      opacity: _staticPropertyValue(raw['o'], path: '$path.o', fallback: 100),
      fillRule: r,
    );
  }

  static LottieAnimatedScalar _strokeScalar(Object? raw, {required String path, required double fallback}) {
    if (raw is! Map<String, dynamic> || raw['a'] != 1) {
      return LottieAnimatedScalar(
        animated: false,
        staticValue: _staticPropertyValue(raw, path: path, fallback: fallback),
      );
    }
    final value = _parseAnimatedScalar(raw);
    if (value.keyframes.isEmpty) throw DotdartInvalidLottieException('Expected stroke keyframes at $path.k.');
    return value;
  }

  static LottieStroke _parseStroke(Map<String, dynamic> raw, {required String path}) {
    final c = raw['c'] as Map<String, dynamic>? ?? {};
    final width = _strokeScalar(raw['w'], path: '$path.w', fallback: 0);
    final opacity = _strokeScalar(raw['o'], path: '$path.o', fallback: 100);
    final lc = (raw['lc'] as num?)?.toInt() ?? 1;
    final lj = (raw['lj'] as num?)?.toInt() ?? 1;

    final lengths = <double>[];
    LottieAnimatedScalar? offset;
    final dashes = _optionalList(raw['d'], path: '$path.d');
    for (var index = 0; index < dashes.length; index++) {
      final dashPath = '$path.d[$index]';
      final dash = _requiredMap(dashes[index], path: dashPath);
      final value = _requiredMap(dash['v'], path: '$dashPath.v');
      if (dash['n'] == 'o') {
        if (offset != null) {
          throw DotdartInvalidLottieException('Expected a single dash offset at $dashPath.');
        }
        offset = _parseAnimatedScalar(value);
        if (!offset.staticValue.isFinite ||
            offset.keyframes.any((frame) => !frame.start.isFinite || frame.end?.isFinite == false)) {
          throw DotdartInvalidLottieException('Expected a finite dash offset at $dashPath.');
        }
        continue;
      }
      final expected = lengths.length.isEven ? 'd' : 'g';
      if (dash['n'] != expected) {
        throw DotdartUnsupportedFeatureException('$dashPath must alternate dash and gap lengths.');
      }
      if (value['a'] == 1) {
        throw DotdartUnsupportedFeatureException('$dashPath uses an animated dash or gap length.');
      }
      final length = _parseAnimatedScalar(value).staticValue;
      if (!length.isFinite || length <= 0) {
        throw DotdartUnsupportedFeatureException('$dashPath must have a finite, positive dash or gap length.');
      }
      lengths.add(length);
    }
    if (lengths.length == 1) lengths.add(lengths.single);
    if (lengths.length.isOdd || !lengths.fold<double>(0, (sum, length) => sum + length).isFinite) {
      throw DotdartUnsupportedFeatureException('$path.d must contain complete dash and gap pairs with finite length.');
    }

    final palette = c['a'] == 1 ? _LottieFillParser.parsePalette(raw, path: path) : null;
    final color = palette?.initialColor ?? _staticColor(c);
    return LottieStroke(
      palette: palette,
      colorR: color[0],
      colorG: color[1],
      colorB: color[2],
      colorA: color[3],
      opacity: opacity.keyframes.firstOrNull?.start ?? opacity.staticValue,
      width: width.keyframes.firstOrNull?.start ?? width.staticValue,
      animatedWidth: _hasChangingScalar(width) ? width : null,
      animatedOpacity: _hasChangingScalar(opacity) ? opacity : null,
      lineCap: lc,
      lineJoin: lj,
      dashLengths: List.unmodifiable(lengths),
      dashOffset: offset,
    );
  }

  static LottieTrimPath _parseTrimPath(Map<String, dynamic> raw, {required String path}) {
    final modeValue = (raw['m'] as num?)?.toInt() ?? 1;
    final mode = LottieTrimPathMode.fromValue(modeValue);
    if (mode == null) {
      throw DotdartUnsupportedFeatureException('$path uses unsupported trim-path mode $modeValue.');
    }

    return LottieTrimPath(
      start: _parseAnimatedScalar(_requiredMap(raw['s'], path: '$path.s')),
      end: _parseAnimatedScalar(_requiredMap(raw['e'], path: '$path.e')),
      offset: _parseAnimatedScalar(_requiredMap(raw['o'], path: '$path.o')),
      mode: mode,
    );
  }

  static LottieGroupTransform _parseGroupTransform(Map<String, dynamic> raw, {required String path}) {
    final position = raw['p'] as Map<String, dynamic>?;
    final positionX = _parsePositionAxis(position, 0, path: '$path.p');
    final positionY = _parsePositionAxis(position, 1, path: '$path.p');
    for (final key in ['a', 'o']) {
      if ((raw[key] as Map<String, dynamic>?)?['a'] == 1) {
        throw DotdartUnsupportedFeatureException('Animated group "$key" is not supported; use a layer transform.');
      }
    }
    final scale = raw['s'] as Map<String, dynamic>?;
    final rotationProperty = raw['r'] as Map<String, dynamic>?;
    final scaleX = scale?['a'] == 1 ? _parseAnimatedScalarFromArray(scale, 0) : null;
    final scaleY = scale?['a'] == 1 ? _parseAnimatedScalarFromArray(scale, 1) : null;
    final rotation = rotationProperty?['a'] == 1 ? _parseAnimatedScalar(rotationProperty) : null;
    return LottieGroupTransform(
      positionX: positionX.animated ? 0 : positionX.staticValue,
      animatedPositionX: positionX.animated ? positionX : null,
      animatedPositionY: positionY.animated ? positionY : null,
      positionY: positionY.animated ? 0 : positionY.staticValue,
      anchorX: _staticValue(raw['a'] as Map<String, dynamic>?, 0),
      anchorY: _staticValue(raw['a'] as Map<String, dynamic>?, 1),
      scaleX: scaleX?.keyframes.first.start ?? (scale == null ? 100 : _staticValue(scale, 0)),
      scaleY: scaleY?.keyframes.first.start ?? (scale == null ? 100 : _staticValue(scale, 1)),
      rotation: rotation?.keyframes.first.start ?? _staticValue(rotationProperty, 0),
      animatedScaleX: _hasChangingScalar(scaleX) ? scaleX : null,
      animatedScaleY: _hasChangingScalar(scaleY) ? scaleY : null,
      animatedRotation: _hasChangingScalar(rotation) ? rotation : null,
      opacity: raw['o'] == null ? 100 : _staticValue(raw['o'] as Map<String, dynamic>?, 0),
    );
  }

  // ── Helpers ──

  /// Parses an animated or static scalar property.
  static LottieAnimatedScalar _parseAnimatedScalar(Map<String, dynamic>? raw) {
    if (raw == null) return const LottieAnimatedScalar(animated: false, staticValue: 100);

    final a = (raw['a'] as num?)?.toInt() ?? 0;
    if (a == 0) {
      final k = raw['k'] as dynamic;
      final value = k is List ? (k[0] as num).toDouble() : (k as num).toDouble();
      return LottieAnimatedScalar(animated: false, staticValue: value);
    }

    final k = raw['k'] as List<dynamic>? ?? [];
    final keyframes = <LottieScalarKeyframe>[];
    for (var index = 0; index < k.length; index++) {
      final keyframe = k[index] as Map<String, dynamic>;
      final nextKeyframe = index + 1 < k.length ? k[index + 1] as Map<String, dynamic> : null;
      keyframes.add(_parseScalarKeyframe(keyframe, nextKeyframe));
    }
    return LottieAnimatedScalar(animated: true, keyframes: keyframes);
  }

  /// Parses an animated or static scalar from an array property (e.g. position X from [x, y, z]).
  static LottieAnimatedScalar _parseAnimatedScalarFromArray(
    Map<String, dynamic>? raw,
    int index, {
    String? positionPath,
  }) {
    if (raw == null) return const LottieAnimatedScalar(animated: false, staticValue: 0);

    final a = (raw['a'] as num?)?.toInt() ?? 0;
    if (a == 0) {
      final k = raw['k'] as dynamic;
      final arr = k is List ? k : (k as List<dynamic>);
      final value = (arr[index] as num).toDouble();
      return LottieAnimatedScalar(animated: false, staticValue: value);
    }

    final k = raw['k'] as List<dynamic>? ?? [];
    final keyframes = <LottieScalarKeyframe>[];
    for (var keyframeIndex = 0; keyframeIndex < k.length; keyframeIndex++) {
      final kfMap = k[keyframeIndex] as Map<String, dynamic>;
      final nextKeyframe = keyframeIndex + 1 < k.length ? k[keyframeIndex + 1] as Map<String, dynamic> : null;
      final s = kfMap['s'] as List<dynamic>? ?? [];
      final e = kfMap['e'] as List<dynamic>?;
      final o = kfMap['o'] as Map<String, dynamic>?;
      final i = _incomingEasingFor(keyframe: kfMap, nextKeyframe: nextKeyframe);
      final h = (kfMap['h'] as num?)?.toInt() ?? 0;

      final spatial =
          positionPath != null && h != 1 && nextKeyframe != null && (kfMap['to'] != null || kfMap['ti'] != null);
      final easingAxis = spatial ? 0 : index;
      final samples = spatial
          ? _motionSamples(
              start: s,
              end: e ?? nextKeyframe['s'],
              outgoing: kfMap['to'],
              incoming: kfMap['ti'],
              axis: index,
              path: '$positionPath.k[$keyframeIndex]',
            )
          : const <double>[];
      keyframes.add(
        LottieScalarKeyframe(
          motionSamples: samples,
          time: (kfMap['t'] as num).toDouble(),
          start: (s[index] as num).toDouble(),
          end: e != null ? (e[index] as num).toDouble() : null,
          outX: _extractEasingValue(o, 'x', easingAxis),
          outY: _extractEasingValue(o, 'y', easingAxis),
          inX: _extractEasingValue(i, 'x', easingAxis),
          inY: _extractEasingValue(i, 'y', easingAxis),
          hold: h == 1,
        ),
      );
    }
    return LottieAnimatedScalar(animated: true, keyframes: keyframes);
  }

  // Convert temporal progress into distance along the cubic at build time.
  // Equally spaced samples let the painter interpolate with two array reads.
  static List<double> _motionSamples({
    required Object? start,
    required Object? end,
    required Object? outgoing,
    required Object? incoming,
    required int axis,
    required String path,
  }) {
    math.Point<double> point(Object? value, String field) {
      if (value case [final num x, final num y, ...] when x.isFinite && y.isFinite) {
        return math.Point(x.toDouble(), y.toDouble());
      }
      throw DotdartInvalidLottieException('Expected two finite coordinates at $path.$field.');
    }

    final a = point(start, 's');
    final b = a + point(outgoing, 'to');
    final d = point(end, 'e');
    final c = d + point(incoming, 'ti');
    double coordinate(math.Point<double> p) => axis == 0 ? p.x : p.y;
    if (coordinate(a) == coordinate(b) && coordinate(a) == coordinate(c) && coordinate(a) == coordinate(d)) {
      return const [];
    }
    if (a == b && c == d) return const [];

    const subdivisions = 150;
    final points = [a];
    final distances = [0.0];
    for (var step = 1; step <= subdivisions; step++) {
      final t = step / subdivisions;
      final u = 1 - t;
      final p = a * (u * u * u) + b * (3 * u * u * t) + c * (3 * u * t * t) + d * (t * t * t);
      distances.add(distances.last + p.distanceTo(points.last));
      points.add(p);
    }

    final length = distances.last;
    final intervals = length.ceil().clamp(2, subdivisions);
    final samples = [coordinate(a)];
    var segment = 1;
    for (var step = 1; step < intervals; step++) {
      final target = length * step / intervals;
      while (segment < subdivisions && distances[segment] < target) {
        segment++;
      }
      final from = coordinate(points[segment - 1]);
      final to = coordinate(points[segment]);
      final fraction = (target - distances[segment - 1]) / (distances[segment] - distances[segment - 1]);
      samples.add(from + (to - from) * fraction);
    }
    return List.unmodifiable([...samples, coordinate(d)]);
  }

  static LottieAnimatedScalar _parsePositionAxis(
    Map<String, dynamic>? raw,
    int index, {
    required String path,
  }) {
    if (raw == null) return const LottieAnimatedScalar(animated: false, staticValue: 0);
    if (raw['s'] == true || raw['s'] == 1) {
      final axis = index == 0 ? 'x' : 'y';
      return _parseAnimatedScalar(_requiredMap(raw[axis], path: '$path.$axis'));
    }
    return _parseAnimatedScalarFromArray(raw, index, positionPath: path);
  }

  static LottieScalarKeyframe _parseScalarKeyframe(Map<String, dynamic> raw, Map<String, dynamic>? nextRaw) {
    final s = raw['s'] as List<dynamic>? ?? [];
    final e = raw['e'] as List<dynamic>?;
    final o = raw['o'] as Map<String, dynamic>?;
    final i = _incomingEasingFor(keyframe: raw, nextKeyframe: nextRaw);
    final h = (raw['h'] as num?)?.toInt() ?? 0;

    return LottieScalarKeyframe(
      time: (raw['t'] as num).toDouble(),
      start: (s[0] as num).toDouble(),
      end: e != null ? (e[0] as num).toDouble() : null,
      outX: _extractEasingValue(o, 'x', 0),
      outY: _extractEasingValue(o, 'y', 0),
      inX: _extractEasingValue(i, 'x', 0),
      inY: _extractEasingValue(i, 'y', 0),
      hold: h == 1,
    );
  }

  static Map<String, dynamic>? _incomingEasingFor({
    required Map<String, dynamic> keyframe,
    required Map<String, dynamic>? nextKeyframe,
  }) {
    return keyframe['i'] as Map<String, dynamic>? ?? nextKeyframe?['i'] as Map<String, dynamic>?;
  }

  /// Extracts a static value from a property like `{"a": 0, "k": [value]}`.
  static double _staticValue(Map<String, dynamic>? raw, int index) {
    if (raw == null) return 0;
    final k = raw['k'] as dynamic;
    if (k is List) {
      if (index < k.length) return (k[index] as num).toDouble();
      return 0;
    }
    return (k as num).toDouble();
  }

  /// Extracts a static color from a property like `{"a": 0, "k": [r, g, b, a]}`.
  static List<double> _staticColor(Map<String, dynamic>? raw) {
    if (raw == null) return [0, 0, 0, 1];
    final k = raw['k'] as List<dynamic>? ?? [];
    return [
      if (k.isNotEmpty) (k[0] as num).toDouble() else 0,
      if (k.length > 1) (k[1] as num).toDouble() else 0,
      if (k.length > 2) (k[2] as num).toDouble() else 0,
      if (k.length > 3) (k[3] as num).toDouble() else 1,
    ];
  }

  /// Extracts a single value from a static array property.
  static double _parseStaticArrayValue(Map<String, dynamic>? raw, int index) {
    if (raw == null) return 0;
    final k = raw['k'] as List<dynamic>? ?? [];
    if (index < k.length) return (k[index] as num).toDouble();
    return 0;
  }

  /// Extracts an easing handle value from a Lottie `o` or `i` map.
  ///
  /// The value can be either a single number (`{"x": 0.2}`) or an array
  /// (`{"x": [0.2, 0.3, 0.2]}`) for multi-dimensional properties.
  static double? _extractEasingValue(Map<String, dynamic>? raw, String key, int index) {
    if (raw == null) return null;
    final val = raw[key] as dynamic;
    if (val is List) {
      if (val.length == 1) return (val.single as num).toDouble();
      if (index < val.length) return (val[index] as num).toDouble();
      return null;
    }
    return (val as num?)?.toDouble();
  }

  static double _requiredPositiveDouble(Map<String, dynamic> raw, String key) {
    final value = raw[key];
    if (value is! num || value <= 0) {
      throw DotdartInvalidLottieException('Expected Lottie "$key" to be a positive number.');
    }

    return value.toDouble();
  }

  static int _requiredPositiveInt(Map<String, dynamic> raw, String key) {
    final value = raw[key];
    if (value is! num || value <= 0) {
      throw DotdartInvalidLottieException('Expected Lottie "$key" to be a positive number.');
    }

    return value.toInt();
  }

  static int? _optionalInt(Object? value, {required String path}) {
    if (value == null) return null;
    if (value is! num || value != value.toInt()) {
      throw DotdartInvalidLottieException('Expected an integer at $path.');
    }
    return value.toInt();
  }

  static Map<String, dynamic> _requiredMap(Object? value, {required String path}) {
    if (value is Map<String, dynamic>) return value;
    throw DotdartInvalidLottieException('Expected an object at $path.');
  }

  static Map<String, dynamic> _optionalMap(Object? value, {required String path}) {
    if (value == null) return const {};
    return _requiredMap(value, path: path);
  }

  static List<dynamic> _optionalList(Object? value, {required String path}) {
    if (value == null) return const [];
    if (value is List<dynamic>) return value;
    throw DotdartInvalidLottieException('Expected a list at $path.');
  }
}

/// Result of parsing a Lottie JSON string.
class LottieParseResult {
  const LottieParseResult({required this.animation, this.warnings = const []});

  /// The parsed animation.
  final LottieAnimation animation;

  /// Non-fatal warnings (e.g. skipped unsupported layers).
  final List<String> warnings;
}
