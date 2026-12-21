import 'lottie_animated_scalar.dart';
import 'lottie_fill_palette.dart';
import 'lottie_path_keyframe.dart';
import 'lottie_shape_enums.dart';

/// A shape item inside a Lottie shape group.
///
/// Each variant maps to a Lottie shape type (`ty`):
/// - `sh` → [LottiePath]
/// - `rc` → [LottieRect]
/// - `el` → [LottieEllipse]
/// - `fl` → [LottieFill]
/// - `st` → [LottieStroke]
/// - `tm` → [LottieTrimPath]
/// - `tr` → [LottieGroupTransform]
/// - `gr` → [LottieGroup]
sealed class LottieShape {
  const LottieShape();
}

/// A bezier path shape (`ty: "sh"`).
class LottiePath extends LottieShape {
  const LottiePath({
    required this.vertices,
    required this.inTangents,
    required this.outTangents,
    required this.closed,
    this.direction = 1,
    this.keyframes = const [],
  });

  /// Vertex positions, each as `[x, y]`.
  final List<List<double>> vertices;

  /// Incoming tangent handles, each as `[x, y]`.
  final List<List<double>> inTangents;

  /// Outgoing tangent handles, each as `[x, y]`.
  final List<List<double>> outTangents;

  /// Whether the path is closed (`c: true`).
  final bool closed;

  /// Drawing direction: 1 = normal, 3 = reversed.
  final int direction;

  /// Normalized geometry keyframes, or an empty list for a static path.
  final List<LottiePathKeyframe> keyframes;

  /// Whether the timeline can change the visible geometry.
  bool get hasAnimatedGeometry =>
      keyframes.length > 1 &&
      keyframes.any(
        (frame) => !hasSameGeometry(frame.start) || (!frame.timing.hold && !hasSameGeometry(frame.end)),
      );

  /// Whether another pose has exactly the same vertices and relative handles.
  bool hasSameGeometry(LottiePath other) {
    if (closed != other.closed || vertices.length != other.vertices.length) return false;
    for (var index = 0; index < vertices.length; index++) {
      for (var axis = 0; axis < 2; axis++) {
        if (vertices[index][axis] != other.vertices[index][axis] ||
            inTangents[index][axis] != other.inTangents[index][axis] ||
            outTangents[index][axis] != other.outTangents[index][axis]) {
          return false;
        }
      }
    }
    return true;
  }
}

/// A rounded rectangle shape (`ty: "rc"`).
class LottieRect extends LottieShape {
  const LottieRect({
    required this.positionX,
    required this.positionY,
    required this.width,
    required this.height,
    required this.cornerRadius,
    this.animatedPositionX,
    this.animatedPositionY,
    this.animatedWidth,
    this.animatedHeight,
    this.direction = 1,
  });

  /// Initial center X.
  final double positionX;

  /// Initial center Y.
  final double positionY;

  /// Center X keyframes when the rectangle moves horizontally.
  final LottieAnimatedScalar? animatedPositionX;

  /// Center Y keyframes when the rectangle moves vertically.
  final LottieAnimatedScalar? animatedPositionY;

  /// Total width.
  final double width;

  /// Total height.
  final double height;

  final LottieAnimatedScalar? animatedWidth;
  final LottieAnimatedScalar? animatedHeight;
  bool get hasAnimatedSize => animatedWidth != null || animatedHeight != null;

  /// Whether the bounds can change independently of the layer or group.
  bool get hasAnimatedGeometry => hasAnimatedSize || animatedPositionX != null || animatedPositionY != null;

  /// Corner radius.
  final double cornerRadius;

  /// Drawing direction: 1 = clockwise, 3 = counter-clockwise.
  final int direction;
}

/// An ellipse shape (`ty: "el"`).
class LottieEllipse extends LottieShape {
  const LottieEllipse({
    required this.positionX,
    required this.positionY,
    required this.width,
    required this.height,
    this.animatedWidth,
    this.animatedHeight,
    this.direction = 1,
  });

  /// Center X.
  final double positionX;

  /// Center Y.
  final double positionY;

  /// Total width.
  final double width;

  /// Total height.
  final double height;

  final LottieAnimatedScalar? animatedWidth;
  final LottieAnimatedScalar? animatedHeight;
  bool get hasAnimatedSize => animatedWidth != null || animatedHeight != null;

  /// Drawing direction: 1 = clockwise, 3 = counter-clockwise.
  final int direction;
}

/// A solid fill (`ty: "fl"`).
class LottieFill extends LottieShape {
  const LottieFill({
    required this.colorR,
    required this.colorG,
    required this.colorB,
    required this.colorA,
    required this.opacity,
    this.fillRule = 1,
    this.palette,
  });

  /// Red component (0.0–1.0).
  final double colorR;

  /// Green component (0.0–1.0).
  final double colorG;

  /// Blue component (0.0–1.0).
  final double colorB;

  /// Alpha component (0.0–1.0).
  final double colorA;

  /// Opacity (0–100).
  final double opacity;

  /// Fill rule: 1 = non-zero, 2 = even-odd.
  final int fillRule;

  final LottieFillPalette? palette;
}

/// A stroke (`ty: "st"`).
class LottieStroke extends LottieShape {
  const LottieStroke({
    required this.colorR,
    required this.colorG,
    required this.colorB,
    required this.colorA,
    required this.opacity,
    required this.width,
    this.animatedWidth,
    this.animatedOpacity,
    this.lineCap = 1,
    this.lineJoin = 1,
    this.dashLengths = const [],
    this.dashOffset,
    this.palette,
  });

  /// Red component (0.0–1.0).
  final double colorR;

  /// Green component (0.0–1.0).
  final double colorG;

  /// Blue component (0.0–1.0).
  final double colorB;

  /// Alpha component (0.0–1.0).
  final double colorA;

  /// Opacity (0–100).
  final double opacity;

  /// Color keyframes for an animated solid stroke.
  final LottieFillPalette? palette;

  /// Width keyframes when the width changes over time.
  final LottieAnimatedScalar? animatedWidth;

  /// Opacity keyframes in percent when the opacity changes over time.
  final LottieAnimatedScalar? animatedOpacity;

  /// Whether this stroke can contribute pixels at any point.
  bool get canDraw => (opacity > 0 || animatedOpacity != null) && (width > 0 || animatedWidth != null);

  /// Initial stroke width.
  final double width;

  /// Line cap: 1 = butt, 2 = round, 3 = square.
  final int lineCap;

  /// Line join: 1 = miter, 2 = round, 3 = bevel.
  final int lineJoin;

  /// Alternating dash and gap lengths in local coordinates.
  final List<double> dashLengths;

  /// Distance into the dash pattern at the start of each contour.
  final LottieAnimatedScalar? dashOffset;
}

/// A trim-path modifier (`ty: "tm"`).
class LottieTrimPath extends LottieShape {
  const LottieTrimPath({required this.start, required this.end, required this.offset, required this.mode});

  /// Visible segment start as a percentage from 0 to 100.
  final LottieAnimatedScalar start;

  /// Visible segment end as a percentage from 0 to 100.
  final LottieAnimatedScalar end;

  /// Cyclic path offset in degrees, where 360 is one complete path length.
  final LottieAnimatedScalar offset;

  /// How this modifier treats multiple shapes in its group.
  final LottieTrimPathMode mode;
}

/// A group transform (`ty: "tr"`) inside a shape group.
class LottieGroupTransform extends LottieShape {
  const LottieGroupTransform({
    this.positionX = 0,
    this.animatedPositionX,
    this.animatedPositionY,
    this.positionY = 0,
    this.anchorX = 0,
    this.anchorY = 0,
    this.animatedScaleX,
    this.animatedScaleY,
    this.animatedRotation,
    this.scaleX = 100,
    this.scaleY = 100,
    this.rotation = 0,
    this.opacity = 100,
  });

  /// Animated horizontal translation, when present.
  final LottieAnimatedScalar? animatedPositionX;

  /// Animated vertical translation, when present.
  final LottieAnimatedScalar? animatedPositionY;

  final LottieAnimatedScalar? animatedScaleX;
  final LottieAnimatedScalar? animatedScaleY;
  final LottieAnimatedScalar? animatedRotation;

  bool get hasScale => animatedScaleX != null || animatedScaleY != null || scaleX != 100 || scaleY != 100;

  final double positionX;
  final double positionY;
  final double anchorX;
  final double anchorY;
  final double scaleX;
  final double scaleY;
  final double rotation;
  final double opacity;
}

/// A shape group (`ty: "gr"`) containing nested items.
class LottieGroup extends LottieShape {
  const LottieGroup({required this.name, required this.items, this.ancestorTransforms = const [], this.repeater});

  final LottieRepeater? repeater;

  /// Group name (Lottie `nm`).
  final String name;

  /// Outer group transforms, applied in source order.
  final List<LottieGroupTransform> ancestorTransforms;

  /// Child shapes, fills, strokes, and transforms.
  final List<LottieShape> items;

  /// A single rotating child whose static paths share the final fill with
  /// static paths directly in this group.
  LottieGroup? get rotatingChildWithSharedFill {
    if (items.isEmpty || items.last is! LottieFill || items.whereType<LottieFill>().length != 1) return null;
    if (!items.any((item) => item is LottiePath) ||
        items.any(
          (item) => !(item is LottiePath && !item.hasAnimatedGeometry || item is LottieGroup || item is LottieFill),
        )) {
      return null;
    }
    final child = items.whereType<LottieGroup>().singleOrNull;
    if (child == null ||
        child.repeater != null ||
        child.items.whereType<LottiePath>().isEmpty ||
        child.items.any((item) => !(item is LottiePath && !item.hasAnimatedGeometry || item is LottieGroupTransform))) {
      return null;
    }
    final transform = child.items.whereType<LottieGroupTransform>().singleOrNull;
    if (transform == null ||
        transform.animatedRotation == null ||
        transform.opacity != 100 ||
        transform.animatedPositionX != null ||
        transform.animatedPositionY != null ||
        transform.animatedScaleX != null ||
        transform.animatedScaleY != null) {
      return null;
    }
    return child;
  }
}

/// Build-time values for a translated stack of filled rectangles.
typedef LottieRepeater = ({int copies, double dx, double dy, double startOpacity, double endOpacity});
