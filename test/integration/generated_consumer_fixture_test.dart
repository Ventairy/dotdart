import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;

void main() {
  test('when resolving an SDK command on Windows, it should use the batch launcher', () {
    expect(
      GeneratedConsumerFixture._sdkExecutablePath(flutterRoot: 'C:/flutter', command: 'flutter', isWindows: true),
      'C:/flutter/bin/flutter.bat',
    );
  });

  test(
    'when a consumer generates every supported asset type, it should analyze and render the real generated output',
    () async {
      final fixture = GeneratedConsumerFixture(packageRoot: Directory.current);

      expect(await fixture.verify(), isTrue);
    },
    timeout: const Timeout(Duration(minutes: 10)),
  );
}

class GeneratedConsumerFixture {
  const GeneratedConsumerFixture({required this.packageRoot});

  final Directory packageRoot;

  static String _sdkExecutablePath({required String flutterRoot, required String command, required bool isWindows}) {
    final extension = isWindows ? '.bat' : '';
    return '$flutterRoot/bin/$command$extension';
  }

  Future<bool> verify() async {
    final fixtureDirectory = Directory('${packageRoot.path}/build/generated_consumer_fixture');
    if (fixtureDirectory.existsSync()) fixtureDirectory.deleteSync(recursive: true);
    fixtureDirectory.createSync(recursive: true);
    _copyDirectory(Directory('${packageRoot.path}/test/fixtures/generated_consumer'), fixtureDirectory);
    _writePubspec(fixtureDirectory);
    _writeRasterAssets(fixtureDirectory);
    _writeLottieAssets(fixtureDirectory);

    final flutterRoot = Platform.environment['FLUTTER_ROOT'];
    if (flutterRoot == null) {
      throw StateError('FLUTTER_ROOT is required for the generated consumer fixture.');
    }
    final flutter = _sdkExecutablePath(flutterRoot: flutterRoot, command: 'flutter', isWindows: Platform.isWindows);
    final dart = _sdkExecutablePath(flutterRoot: flutterRoot, command: 'dart', isWindows: Platform.isWindows);
    await _run(executable: flutter, arguments: const ['pub', 'get'], workingDirectory: fixtureDirectory.path);
    await _run(
      executable: dart,
      arguments: const ['run', 'build_runner', 'build'],
      workingDirectory: fixtureDirectory.path,
    );
    final firstGeneratedSources = _generatedSourceSnapshot(fixtureDirectory);
    // Build dependencies are on the fixture's package map, so analysis alone
    // would let an accidental runtime dependency on a generator slip through.
    final externalPackage = RegExp("""^(import|export) ['"]package:(?!flutter/)[^'"]+""", multiLine: true);
    for (final entry in firstGeneratedSources.entries) {
      expect(externalPackage.firstMatch(entry.value)?.group(0), isNull, reason: entry.key);
    }

    await _run(executable: dart, arguments: const ['analyze', 'lib', 'test'], workingDirectory: fixtureDirectory.path);
    await _run(executable: flutter, arguments: const ['test'], workingDirectory: fixtureDirectory.path);
    await _run(
      executable: dart,
      arguments: const ['run', 'build_runner', 'build'],
      workingDirectory: fixtureDirectory.path,
    );
    final secondGeneratedSources = _generatedSourceSnapshot(fixtureDirectory);
    if (firstGeneratedSources.toString() != secondGeneratedSources.toString()) {
      throw StateError('Generated consumer fixture changed after a second build_runner run.');
    }
    await _verifyPackageConsumer(flutter: flutter, fixtureDirectory: fixtureDirectory);
    return true;
  }

  Future<void> _verifyPackageConsumer({required String flutter, required Directory fixtureDirectory}) async {
    final appDirectory = Directory('${packageRoot.path}/build/dotdart_package_consumer_fixture');
    if (appDirectory.existsSync()) appDirectory.deleteSync(recursive: true);
    appDirectory.createSync(recursive: true);
    File('${appDirectory.path}/pubspec.yaml').writeAsStringSync('''
name: dotdart_package_consumer_fixture
publish_to: none

environment:
  sdk: ">=3.14.0 <4.0.0"
  flutter: ">=3.50.0"

dependencies:
  dotdart_generated_consumer_fixture:
    path: ../generated_consumer_fixture
  flutter:
    sdk: flutter
  material_ui: ^1.9.0

dev_dependencies:
  flutter_test:
    sdk: flutter
''');
    final testDirectory = Directory('${appDirectory.path}/test')..createSync(recursive: true);
    File('${testDirectory.path}/package_image_test.dart').writeAsStringSync(r'''
import 'package:dotdart_generated_consumer_fixture/gen/images.g.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('when rendering a package image, it should load from the dependency', (tester) async {
    await tester.pumpWidget(
      MaterialApp(home: $Images.landscape(width: 80, package: 'dotdart_generated_consumer_fixture')),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
  });

  testWidgets('when caching a package image, it should remove the matching entry', (tester) async {
    late BuildContext context;
    await tester.pumpWidget(MaterialApp(home: Builder(builder: (value) => SizedBox(key: ValueKey(context = value)))));
    await tester.pumpAndSettle();
    await tester.runAsync(
      () => $ImagesCache.precacheLandscape(context, width: 80, package: 'dotdart_generated_consumer_fixture'),
    );
    await tester.pump();

    expect(
      await $ImagesCache.removeLandscape(context, width: 80, package: 'dotdart_generated_consumer_fixture'),
      isTrue,
    );
  });
}
''');
    await _run(executable: flutter, arguments: const ['pub', 'get'], workingDirectory: appDirectory.path);
    await _run(executable: flutter, arguments: const ['test'], workingDirectory: appDirectory.path);
  }

  void _copyDirectory(Directory source, Directory destination) {
    for (final entity in source.listSync(recursive: true, followLinks: false)) {
      final relativePath = entity.path.substring(source.path.length + 1);
      final destinationPath = '${destination.path}/$relativePath';
      if (entity is Directory) {
        Directory(destinationPath).createSync(recursive: true);
        continue;
      }
      if (entity is File) {
        File(destinationPath)
          ..parent.createSync(recursive: true)
          ..writeAsBytesSync(entity.readAsBytesSync());
      }
    }
  }

  void _writePubspec(Directory fixtureDirectory) {
    final template = File('${fixtureDirectory.path}/pubspec.yaml.template');
    final pubspec = template.readAsStringSync().replaceAll('DOTDART_PACKAGE_PATH', packageRoot.absolute.path);
    File('${fixtureDirectory.path}/pubspec.yaml').writeAsStringSync(pubspec);
    template.deleteSync();
    for (final test in Directory('${fixtureDirectory.path}/test').listSync().whereType<File>()) {
      if (test.path.endsWith('.dart.template')) test.renameSync(test.path.replaceFirst(RegExp(r'\.template$'), ''));
    }
  }

  void _writeRasterAssets(Directory fixtureDirectory) {
    final iconDirectory = Directory('${fixtureDirectory.path}/assets/icons')..createSync(recursive: true);
    File(
      '${iconDirectory.path}/photo.png',
    ).writeAsBytesSync(img.encodePng(img.Image(width: 24, height: 24)..clear(img.ColorRgb8(255, 74, 75))));
    final assetDirectory = Directory('${fixtureDirectory.path}/assets/images')..createSync(recursive: true);
    File(
      '${assetDirectory.path}/landscape.png',
    ).writeAsBytesSync(img.encodePng(img.Image(width: 80, height: 40)..clear(img.ColorRgb8(255, 74, 75))));
    File(
      '${assetDirectory.path}/portrait.png',
    ).writeAsBytesSync(img.encodePng(img.Image(width: 40, height: 80)..clear(img.ColorRgb8(74, 75, 255))));
    final firstFrame = img.Image(width: 16, height: 16)..clear(img.ColorRgb8(255, 74, 75));
    final secondFrame = img.Image(width: 16, height: 16)..clear(img.ColorRgb8(74, 255, 75));
    final gifEncoder = img.GifEncoder()
      ..addFrame(firstFrame, duration: 10)
      ..addFrame(secondFrame, duration: 10);
    File('${assetDirectory.path}/animated.gif').writeAsBytesSync(gifEncoder.finish()!);
  }

  void _writeLottieAssets(Directory fixtureDirectory) {
    File('${packageRoot.path}/example/assets/lotties/alpha_matte.json').copySync(
      '${fixtureDirectory.path}/assets/lotties/alpha_matte.json',
    );
    File('${packageRoot.path}/example/assets/lotties/cataqui_job_cards_carousel.json').copySync(
      '${fixtureDirectory.path}/assets/lotties/cataqui_job_cards_carousel.json',
    );
  }

  Map<String, String> _generatedSourceSnapshot(Directory fixtureDirectory) {
    final generatedDirectory = Directory('${fixtureDirectory.path}/lib/gen');
    final files =
        generatedDirectory
            .listSync(recursive: true, followLinks: false)
            .whereType<File>()
            .where((file) => file.path.endsWith('.g.dart'))
            .toList()
          ..sort((a, b) => a.path.compareTo(b.path));
    return {for (final file in files) file.path.substring(generatedDirectory.path.length + 1): file.readAsStringSync()};
  }

  Future<void> _run({
    required String executable,
    required List<String> arguments,
    required String workingDirectory,
  }) async {
    final commandStopwatch = Stopwatch()..start();
    stdout.writeln('Generated consumer: ${arguments.join(' ')}');
    final result = await Process.run(executable, arguments, workingDirectory: workingDirectory);
    stdout.writeln('Generated consumer completed in ${commandStopwatch.elapsed.inSeconds}s: ${arguments.join(' ')}');
    if (result.exitCode == 0) return;
    throw StateError(
      '$executable ${arguments.join(' ')} failed with ${result.exitCode}.\n'
      '${result.stdout}\n${result.stderr}',
    );
  }
}
