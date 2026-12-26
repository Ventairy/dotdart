import 'package:dart_style/dart_style.dart';
import 'package:langlottie/langlottie.dart' show LottieSupport;

/// Assembles declarations shared by dotdart-generated namespace libraries.
class GeneratedSupportAssembler {
  GeneratedSupportAssembler();

  /// Produces the complete, formatted `dotdart.g.dart` source.
  String assemble() {
    final buffer = StringBuffer()
      ..writeln('// GENERATED CODE - DO NOT MODIFY BY HAND')
      ..writeln('// *****************************************************')
      ..writeln('//  dotdart')
      ..writeln('// *****************************************************')
      ..writeln()
      ..writeln('// coverage:ignore-file')
      ..writeln()
      ..writeln(LottieSupport.playback);

    return DartFormatter(
      languageVersion: DartFormatter.latestLanguageVersion,
    ).format(buffer.toString());
  }
}
