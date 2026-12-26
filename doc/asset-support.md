# Asset support

dotdart favors deterministic, efficient generated code over broad format
coverage. Unsupported features fail or produce an explicit build warning.

## SVG

Supported:

- `path`, `rect`, `circle`, `ellipse`, `line`, `polyline`, and
  `polygon`
- groups and inherited presentation attributes
- fill, stroke, opacity, fill rule, line cap, and line join
- `translate()`, `scale()`, `rotate()`, `matrix()`, `skewX()`, and `skewY()`
  transforms on groups, drawable shapes, and shapes inside clip paths
- `viewBox` offsets
- `defs`, `clipPath`, and `clip-path="url(#id)"`
- linear gradient fills with `gradientUnits="userSpaceOnUse"`, numeric
  coordinates, and the default `spreadMethod="pad"`
- centered radial gradient fills with `gradientUnits="userSpaceOnUse"`,
  explicit numeric `cx`, `cy`, and `r`, and the default `spreadMethod="pad"`;
  `gradientTransform` supports the same transforms as drawable shapes
- elliptical arc path commands (`A` and `a`)
- embedded PNG image patterns with matching `patternUnits` and
  `patternContentUnits`; a pattern can contain one image or a local `use`
  reference to an image, with positive scale and translation
- masks containing one fully opaque white path in user coordinates
- some exported drop shadows (see below)
- an optional UTF-8 byte order mark and standard leading XML declaration

Not supported:

- gradients in bounding-box coordinates, radial gradients with an off-center
  focal point or nonzero focal radius, transformed linear gradients,
  gradient or pattern strokes, arbitrary filters, or text
- general masks, vector patterns, external images, or directly drawn images
- gradients, patterns, or masks combined with drop shadows
- CSS `style` blocks
- `use` outside supported image patterns, and `symbol`
- CSS transforms and transforms on the root `svg` element

Matrix and skew calculations happen at build time. Generated painters reuse
cached matrix data. Transform numbers must be finite; skew angles at odd
multiples of 90 degrees are undefined and rejected.

Generated SVG accessors expose supported source colors as direct optional
parameters. A drawable's `id` is used first; an unnamed drawable uses its
nearest ancestor group `id`. The root `svg` ID does not own colors. IDs are
sanitized to lower camel case with `Color` appended once, so `inner_text`
becomes `innerTextColor`. A scope with multiple distinct colors receives
source-order suffixes such as `outlineColor1` and `outlineColor2`, with fills
collected before strokes. Equal RGBA values deduplicate only within one scope,
so identical colors under different IDs remain independently customizable.
Anonymous colors deduplicate separately and use `color1`, `color2`, and later
fallbacks.

SVG IDs must be non-empty, contain no whitespace, be valid standalone XML IDs,
and be unique across the document. If different valid IDs sanitize to the same
Dart name, the later parameter receives a deterministic numeric suffix. The
generated Dartdoc records the original SVG ID.

### SVG gradients and embedded PNG patterns

Supported gradients and arcs become cached Flutter drawing data. Gradient stop
colors keep their source values; only solid fills and strokes expose widget
color parameters.

Radial gradients can use nonuniform scale, rotation, and skew to produce
elliptical fills. Their transform is calculated during generation. Shaders and
paints are reused between frames and widget instances. A zero radius or single
stop becomes a solid paint. If provided, `fx` and `fy` must equal `cx` and `cy`,
and `fr` must be zero. Percentage coordinates are not supported.

For image patterns, use an embedded base64 PNG and `preserveAspectRatio="none"`
on the image. Both coordinate systems must match: `userSpaceOnUse` for numeric
SVG coordinates, or `objectBoundingBox` for fractions of the filled shape's
bounds. The latter requires both unit attributes unless their SVG defaults
already match. Paths used with `objectBoundingBox` patterns support cubic and
quadratic curves; use `userSpaceOnUse` for paths with `A`/`a` arc commands.
Pattern transforms, nested references, and animated PNGs are
not supported. Embedded PNGs are limited to 16 megapixels.

PNG bytes are included in the generated Dart library. Flutter decodes them only
when the widget is displayed, sized for its dimensions and device pixel ratio,
and shares decoded entries through its image cache. Multiple patterns load
sequentially. While resizing, the current PNG stays visible until its replacement
is ready, and obsolete pending sizes are skipped. A single pattern is limited
to 4096 visible tiles.

A supported mask uses `maskUnits="userSpaceOnUse"`, explicit positive dimensions,
and one opaque white path. The masked content must be one filled shape without
a stroke, optionally inside groups. White mask areas reveal that shape; areas
outside the path or mask region stay transparent. Partial transparency,
colored mask paths, multiple shapes, and CSS mask styling other than
`mask-type:luminance` are not supported.

### SVG drop shadows

dotdart supports some SVG exports with a single shadow outside a shape or group.
It preserves the shadow's position, softness, color, and transparency. Support
depends on how your design tool saves the shadow, so two SVGs that look the same
may not both be supported.

Inner shadows, stacked shadows on the same artwork, and shadows combined with
group clipping or group transparency are not supported. If dotdart rejects a
shadow, simplify or remove the effect in your design tool and export again.
You can also export the artwork as a PNG or WebP to keep its appearance.

To change the shadow's color or transparency, edit the source asset and
regenerate it. Shape colors can still be changed through the generated widget's
color parameters.

Shadows take more work to draw. Check performance on your target devices when
displaying many large icons with shadows.

## Lottie

Supported:

- shape layers with groups, paths, rectangles, ellipses, fills, and strokes
- animated stroke width and opacity, including stacked solid strokes on a shared trim path
- dashed strokes with positive, fixed dash and gap lengths and a fixed or
  animated offset
- animated solid fill and stroke colors with shared easing across color channels.
  Omitted fill and stroke opacity defaults to 100%.
- linear or centered radial gradient fills with
  fixed endpoints and stop positions. Stop colors and transparency can change
  together using shared easing. Put the gradient fill in the same group as its
  shapes. Gradient fills keep their exported colors.
- reusable precomposition layers, with sizes on their layers or assets
- a final fill shared by fixed paths and one rotating child group of fixed paths, including even-odd cutouts
- nested shape groups with inherited fills and strokes and animated position, scale, and rotation
- animated width and height for individually painted ellipses with fixed centers
- animated position, width, and height for individually painted rectangles or
  clockwise rectangles sharing a fill. Rounded rectangles keep a fixed corner
  radius. A rectangle can move and resize at the same time.
- adjacent alpha and inverted-alpha mattes, where one layer's opacity reveals
  or hides the next layer
- one repeater after a rectangle and its fill, including gradient fills. Use
  1–64 copies, fixed translation and opacity endpoints, zero offset, and
  composite mode 1. The containing group can animate its transform.
  Other shape-group repeaters stop generation. Remove the repeater or export
  its copies as separate shapes if the animation needs an unsupported setup.
- curved position paths on layers, shape groups, and rectangles, with easing applied to distance along the curve
- parented layer transforms, including null controller layers
- static text layers, including point text and paragraph boxes
- static, non-inverted, fully opaque additive masks with zero expansion
- transforms, opacity, hold keyframes, and cubic Bézier easing
- animated path vertices and Bézier handles with matching vertex counts and
  open or closed status across keyframes
- one static or animated trim-path modifier per shape group, including start,
  end, offset, wraparound, default shape direction, and parallel or sequential
  multiple-shape modes
- timeline playback with one-time or continuous-loop modes, one-time playback
  delay, duration override, progress control, sizing, text replacement, and
  color overrides
- app lifecycle pause and resume behavior

Generated Lottie accessors clip painting to the source canvas by default,
matching normal Lottie-player behavior. Pass `clip: false` to allow layers to
paint beyond that boundary.

For a single shape layer with animated stroke width or opacity, dotdart can
reuse a fixed background at the widget’s display size. The strokes continue
to use the original keyframes. Matching sizes and background colors share
one image. The last widget to use it releases it when removed. Each generated
library limits these images to 1,048,576 pixels in total and 262,144 pixels
per image. Oversized and unclipped animations keep drawing the original vectors.
When enlarging the artwork, set the widget’s width or height to the intended
display size so the background stays sharp.

Automatic playback uses `LottiePlayback.once` by default and keeps the final
frame visible. Pass `playback: LottiePlayback.loop` to repeat continuously.
Playback pauses for either Reduce Motion or disabled animations unless
`respectDisableAnimations` is false. An external `Animation<double>` takes control
immediately. Its owner handles reduced motion and disposal. The generated
widget repaints on each tick and clamps the value to the range from 0 to 1.

```dart
final pulse = $Lotties.pulse(width: 48, progress: animation);
final halfway = $Lotties.pulse(
  width: 48,
  progress: const AlwaysStoppedAnimation<double>(0.5),
);
```

A non-null `progress` cancels any pending startup delay. Set it back to
`null` to continue from the last painted frame without waiting for the delay.
If playback is paused, it continues when motion is allowed again. A one-time
animation at the final frame stays there. A loop continues through its next cycle.

Generated text and color fields live on the asset's generated `overrides`
object and use the Lottie layer name when one is available. Named text fields
end in `Text`, unless the name already does. For example, layers named `Job
Title` and `Miami Artwork` produce `jobTitleText`, `jobTitleTextColor`, and
`miamiArtworkColor1`. Repeated text layer names receive numbered fields such as
`jobTitleText2` and `jobTitleText2Color`, so every layer remains independently
editable. Unnamed layers use `text1`, `color1`, and later fields.

Text is painted with Flutter's `TextPainter`. Register the font family named in
the Lottie file in the consuming app when exact font metrics matter; Flutter's
normal font fallback is used otherwise.

Not supported:

- solid, image, audio, camera, or animated text layers
- expressions, effects, precomposition time remapping, animated, translucent,
  expanded, inverted, or non-additive masks, luminance mattes, non-adjacent
  matte references, chains of masked matte sources, gradient strokes, or 3D layers
- moving gradient endpoints or stops, off-center radial gradients, and animated
  fill opacity. Use a layer opacity animation for a fade.
- animated anchors on layers or groups, and animated group opacity.
  Use position keyframes for movement and layer opacity for fades.
- animated ellipse sizes combined with trim paths, shared compound shapes, or nested paints that require separate drawing operations
- moving or resizing rectangles combined with trim paths, mixed compound shapes,
  or layers that require nested paint compositing. Give each moving rectangle
  its own shape layer and paint.
- trim paths spanning nested groups
- paint stacks that cross an animated nested-group transform when flattening would
  duplicate or discard a fill or stroke (except the shared rotating-path fill above), and parent strokes across animated,
  scaled nested geometry; flatten the affected groups before exporting
- partial group opacity across multiple draws or nested paint stacks that require
  atomic compositing; flatten or precompose the affected group before exporting
- animated or zero-length dashes and gaps
- multiple trim-path modifiers in one shape group
- path keyframes that change the vertex count or open or closed status
- trim paths combined with animated path geometry or reversed shape direction

Unsupported Lottie layers, shapes and modifiers fail generation. The error
identifies the asset and the affected property. If an older build warned
about a skipped layer, remove it or export it as supported shapes before
regenerating. For example, replace a solid layer with a filled rectangle.

## Images and GIFs

Supported formats are PNG, JPEG, WebP, and GIF. Generated metadata includes
intrinsic dimensions, aspect ratio, animation status, dominant color, and a
thumbhash placeholder.

Each namespace containing an image or GIF also has a generated cache class.
Warm one decoded image before it is shown, then remove that same entry when it
is no longer needed:

```dart
await $ImagesCache.precacheProfile(context, width: 160);

final image = $Images.profile(width: 160);

final removed = await $ImagesCache.removeProfile(context, width: 160);
```

Widths and heights are logical pixels. Use the same values for precaching,
rendering, and removal so Flutter addresses the same decoded cache entry. If
only one dimension is supplied, dotdart derives the other from the image's
intrinsic aspect ratio. If neither is supplied, the generated widget's default
display size is used. Removal releases the reusable cache entry without
discarding an image that is still being displayed.

For images and GIFs generated in a dependency package, pass its name as
`package` to the generated image widget and to both cache methods. For example,
`$Images.profile(package: 'my_assets')` uses an image from `my_assets`. The
package must declare the asset under `flutter: assets:`. App-owned assets can
omit `package`.

AVIF and HEIC are intentionally unsupported because their availability and
decode behavior are not consistent across the low-end devices dotdart targets.

## Sizing

SVG and Lottie widgets preserve their native aspect ratio by default. When both
`width` and `height` are provided, the larger requested dimension is used as
the reference. Pass `maintainAspectRatio: false` only when intentional
distortion is acceptable.
