// Regenerates windows/runner/resources/app_icon.ico from the JHENORA logo.
//
// Run from flutter_app/:  dart run tool/generate_windows_icon.dart
import 'dart:io';

import 'package:image/image.dart' as img;

void main() {
  final source = img.decodePng(File('assets/images/ic_logo_full.png').readAsBytesSync());
  if (source == null) {
    stderr.writeln('Could not read assets/images/ic_logo_full.png');
    exit(1);
  }
  final sizes = [16, 24, 32, 48, 64, 128, 256];
  final frames = [
    for (final s in sizes) img.copyResize(source, width: s, height: s, interpolation: img.Interpolation.average),
  ];
  final ico = img.IcoEncoder().encodeImages(frames);
  File('windows/runner/resources/app_icon.ico').writeAsBytesSync(ico);
  stdout.writeln('Wrote windows/runner/resources/app_icon.ico (${sizes.join(', ')} px)');
}
