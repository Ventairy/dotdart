# dotdart

[![CI](https://github.com/Ventairy/dotdart/actions/workflows/ci.yml/badge.svg)](https://github.com/Ventairy/dotdart/actions/workflows/ci.yml)
[![GitHub release](https://img.shields.io/github/v/release/Ventairy/dotdart)](https://github.com/Ventairy/dotdart/releases)
[![MIT license](https://img.shields.io/badge/license-MIT-blue.svg)](https://github.com/Ventairy/dotdart/blob/main/LICENSE)

Type-safe Flutter asset access, generated as optimized Dart code.

dotdart compiles supported SVG, Lottie, images, and GIFs into strongly named
Flutter widgets such as `$Icons.cross()`, `$Lotties.pulse()`, and
`$Images.cataqui()`. Asset mistakes fail during generation instead of becoming
runtime surprises.

## Lottie performance

For the 978 KB job-card carousel in this repository's example, the generated
widget sustained 60.2 FPS while the
[`lottie` 3.5.1](https://pub.dev/packages/lottie/versions/3.5.1) player sustained
27.2 FPS:

| Renderer       | Frames in 10 seconds | Average UI time | Average raster time | Missed UI frames |
| -------------- | -------------------: | --------------: | ------------------: | ---------------: |
| dotdart output |                  602 |        0.434 ms |             4.62 ms |            0/602 |
| `lottie` 3.5.1 |                  272 |        32.04 ms |             3.33 ms |          271/272 |

That is about 74 times less UI-thread work and 7 times less combined UI and
raster time for this animation. The comparison used the same canvas and asset
for two 10-second profile-mode runs on the same macOS host. It demonstrates the
relative rendering cost of these implementations, not guaranteed frame rates on
every device; profile representative animations on target hardware before
shipping performance-critical experiences.

## Platform support

Generated widgets support Flutter on Android, iOS, Web, macOS, Windows, and
Linux, including Web's JavaScript and Wasm compilation targets.

dotdart itself runs on the development machine through `build_runner`. Keep it
in `dev_dependencies`; applications import the generated libraries rather than
dotdart at runtime.

## Why dotdart?

- **Typed access:** rename or remove an asset and Dart analysis finds every stale
  call site.
- **No SVG or Lottie runtime renderer:** supported vectors and animations become
  ordinary `CustomPainter` code.
- **Low-resource image defaults:** generated image and GIF widgets include
  decode sizing, intrinsic metadata, a build-time-decoded thumbhash placeholder,
  and per-asset cache controls.
- **Build-time validation:** malformed configuration, unsupported content,
  duplicate inputs, naming collisions, and unsafe output paths fail early.
- **Self-contained output:** generated libraries depend on Flutter, not dotdart.

## Install

Add dotdart and build_runner as development dependencies:

```bash
flutter pub add --dev dotdart build_runner
```

Lottie generation works with the same setup locally and in CI. Langlottie
includes the compiler, so the first build works offline after package
installation. Generated widgets require only the Flutter SDK.

Check [supported Lottie features](doc/asset-support.md#lottie) before
exporting. Unsupported layers and shapes stop generation.

## Quick start

Configure the inputs and output in your package's `pubspec.yaml`:

```yaml
dotdart:
  output: lib/gen/
  svg:
    - assets/icons/
  lottie:
    - assets/lotties/
  image:
    - assets/images/

flutter:
  assets:
    - assets/images/
```

Images and GIFs remain Flutter assets because their generated widgets use
`Image.asset`. SVG and Lottie inputs are compiled into Dart and do not need to
be listed under `flutter.assets`. Supported SVG linear and centered radial
gradients, arc paths, and embedded PNG patterns also remain self-contained. See the
[SVG support limits](doc/asset-support.md#svg) before exporting artwork.

Generate the libraries:

```bash
dart run build_runner build
```

Import and use the namespace generated from each source folder:

```dart
import 'package:my_app/gen/icons.g.dart';
import 'package:my_app/gen/images.g.dart';
import 'package:my_app/gen/lotties.g.dart';
import 'package:flutter/widgets.dart';

final closeIcon = $Icons.close(width: 24);
final nestedGroups = $Icons.nestedGroups(
  width: 80,
  backgroundColor: const Color(0xFF2196F3),
  outlineColor: const Color(0xFF000000),
  innerTextColor: const Color(0xFFFFFFFF),
);
final pulse = $Lotties.pulse(
  width: 96,
  delay: const Duration(milliseconds: 300),
  duration: const Duration(seconds: 2),
  playback: LottiePlayback.loop,
);
final jobCards = $Lotties.jobCards(
  width: 320,
  clip: false,
  overrides: const JobCardsOverrides(
    jobTitleText: 'Event server',
    payTextColor: const Color(0xFF4CAF50),
  ),
);
final image = $Images.profile(width: 160);

await $ImagesCache.precacheProfile(context, width: 160);
// Render $Images.profile(width: 160), then release that decoded entry later.
final removed = await $ImagesCache.removeProfile(context, width: 160);
```

Cache dimensions are logical pixels. Use the same width and height when
precaching, rendering, and removing an image or GIF. When both dimensions are
omitted, the cache methods use the generated widget's default display size.
Removal preserves an image that is still being displayed while releasing its
reusable cache entry.

When using generated images or GIFs from another package, pass that package's
name to rendering and cache calls:

```dart
await $ImagesCache.precacheProfile(context, width: 160, package: 'my_assets');
final image = $Images.profile(width: 160, package: 'my_assets');
final removed = await $ImagesCache.removeProfile(context, width: 160, package: 'my_assets');
```

The package must declare the images or GIFs under `flutter: assets:`. Omit
`package` for assets generated in the app itself.

To keep decoded images separate from Flutter's shared cache, pass the same
`ImageCache` to rendering, precaching, and removal:

```dart
final imageCache = ImageCache()..maximumSizeBytes = 4 * 1024 * 1024;
await $ImagesCache.precacheProfile(context, width: 160, imageCache: imageCache);
final image = $Images.profile(width: 160, imageCache: imageCache);
final removed = await $ImagesCache.removeProfile(context, width: 160, imageCache: imageCache);
```

Keep that cache with its owner, clear it on memory pressure, and release it when
the owner is disposed. Omit `imageCache` to use Flutter's shared cache.
Precaching also accepts `onError` to handle a failed load and allow a later retry.

Look up an asset using its original filename when the name is known at runtime:

```dart
final icon = $Icons.findByName('close.svg', width: 24) ??
    const SizedBox.shrink();
```

`findByName` matches the exact filename, including its extension and case,
within that namespace. Unknown names and directory paths return `null`.
It accepts `key`, `width`, and `height`, preserving the selected asset's
existing sizing rules and defaults. Use the named accessor for asset-specific
options such as colors, animation progress, or image fitting.
For image and GIF namespaces, `findByName` also accepts `package` and `imageCache`.

Supported Lottie text and colors become fields on the generated `overrides`
object.
Repeated names receive numbered suffixes, such as `jobTitleText2`, so each layer
remains independent. Unnamed layers use predictable `text1`, `color1`, and later
fallbacks.

Generated Lotties clip painting to their source canvas by default. Pass
`clip: false` when artwork should remain visible outside that boundary.

Use `delay` to wait once before automatic playback starts. Use `duration` to
override the total playback time and make the animation faster or slower while
preserving the relative timing of its keyframes. When `duration` is omitted,
the animation uses the duration stored in the Lottie file.

Generated Lotties play once by default and keep their final frame visible. Pass
`playback: LottiePlayback.loop` to repeat an animation continuously. The
generated namespace library re-exports `LottiePlayback`, so no additional
import is needed.

Automatic playback pauses when either the platform's Reduce Motion preference
or disabled-animation setting is active. `respectDisableAnimations: false`
opts out of both preferences.

Lottie animations can change solid fill and stroke colors over time, including
on strokes with trim paths. Strokes can also animate width and opacity.
Multiple strokes can share the same trimmed path. For animations with a
fixed background behind moving strokes, dotdart can draw the background
once and reuse it. Fills and strokes default to full opacity when the export
omits opacity. Linear and centered radial gradient fills support fixed endpoints
and stop positions.

Layers, shape groups, and rectangles can follow curved paths between keyframes.
Shape groups can animate position, scale, and rotation. Rectangles can move
and resize at the same time while keeping their corner radius, including
multiple rectangles that share one fill. A rectangle repeater can
space copies at a fixed interval and fade them from first to last.
A rotating path group can share a fill with fixed paths, so a cutout can stay in place while its outline turns.

Supported Lottie paths can animate their vertices and Bézier handles when
all keyframes have the same vertex count and open or closed status. Generated
painters reuse path storage and interpolate directly, without parsing JSON or
creating coordinate lists during playback. Animated paths combined with trim
paths are not supported.

Lottie ellipses with a fixed center and their own fill or stroke can animate
width and height independently. Matching size keyframes compile to a single
diameter calculation and a native Flutter circle.

Lottie dashed strokes support positive, fixed dash and gap lengths and a fixed or animated offset.

Supported trim paths preserve animated start, end, and offset values in the
default drawing direction, including parallel and sequential handling when one
shape group contains multiple paths.

SVG transforms include `translate()`, `scale()`, `rotate()`, `matrix()`,
`skewX()`, and `skewY()` on groups, drawable shapes, and shapes inside clip
paths. Matrix and skew calculations happen at build time, and generated
painters reuse cached matrix data.

Supported SVG colors remain direct optional parameters on their generated
accessors. A drawable `id` names its colors; otherwise dotdart uses the nearest
ancestor group `id`. For example, `id="outline"` produces `outlineColor`.
Multiple colors in that scope become `outlineColor1`, `outlineColor2`, and so
on in fill-before-stroke source order. Equal colors under different IDs stay
independently customizable. Anonymous colors use `color1`, `color2`, and later
fallbacks.

## Generated output

| Input                        | Generated API          | Runtime implementation          |
| ---------------------------- | ---------------------- | ------------------------------- |
| `assets/icons/close.svg`     | `$Icons.close(...)`    | Dependency-free `CustomPainter` |
| `assets/lotties/pulse.json`  | `$Lotties.pulse(...)`  | Lifecycle-aware `CustomPainter` |
| `assets/images/profile.webp` | `$Images.profile(...)` | Optimized `Image.asset`         |

Pass an existing Flutter animation to `$Lotties.pulse(progress: animation)`
to scrub in either direction without rebuilding the widget on each tick.
For a fixed frame, replace numeric progress such as `progress: 0.5` with
`progress: const AlwaysStoppedAnimation<double>(0.5)`. Omit `progress` to
play automatically. See [playback and timing](doc/asset-support.md#lottie).

Namespaces containing images or GIFs also generate a companion cache class,
such as `$ImagesCache`. Mixed folders generate cache methods only for their
image and GIF assets.

Assets are grouped by their parent folder. Mixed asset types in
`assets/status/` share one `lib/gen/status.g.dart` library and one
`$Status` namespace.

Generated widget classes are private. Consume assets through their public
namespace methods and do not edit generated files by hand.

When the package contains Lottie inputs, dotdart also writes `dotdart.g.dart`
beside the namespace libraries for shared generated types such as
`LottiePlayback`.

## Documentation

- [Configuration reference](https://github.com/Ventairy/dotdart/blob/main/doc/configuration.md)
- [Supported SVG, Lottie, image, and GIF features](https://github.com/Ventairy/dotdart/blob/main/doc/asset-support.md)
- [Performance model](https://github.com/Ventairy/dotdart/blob/main/doc/performance.md)
- [Troubleshooting](https://github.com/Ventairy/dotdart/blob/main/doc/troubleshooting.md)
- [Runnable example](https://github.com/Ventairy/dotdart/tree/main/example)

## Requirements

- Dart `>=3.14.0 <4.0.0`
- Flutter `>=3.50.0` for generation and generated widgets
- `build_runner >=2.15.0` for the post-process builder flow
- For Lottie generation, a macOS, Windows or glibc Linux build host
  [supported by Langlottie](https://github.com/Ventairy/langlottie/tree/main/packages/dart/langlottie#requirements)

## Status

dotdart is pre-1.0. Breaking changes can occur in minor releases and will be
documented with migration guidance in the changelog.
