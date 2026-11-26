import 'dart:isolate';
import 'dart:typed_data';

import 'package:image/image.dart' as img;

import '../core/constants.dart';

/// Image preparation before upload, ported from `SupabaseStorage.java`. Pure Dart, so it works
/// the same on Android and Windows, and runs off the UI isolate.
abstract final class ImageProcessing {
  /// Side length of the square PNG stored for department logos.
  static const logoSize = 512;

  /// Max per-channel difference for a pixel to count as the logo's background colour.
  static const logoBgTolerance = 24;

  /// Rotates upright from EXIF, scales the longest side down to [kMaxImageDimension] and
  /// re-encodes as JPEG at [kImageQuality]. Returns null if the bytes aren't a readable image.
  static Future<Uint8List?> compressPhoto(Uint8List bytes) => Isolate.run(() => compressPhotoSync(bytes));

  static Uint8List? compressPhotoSync(Uint8List bytes) {
    var image = img.decodeImage(bytes);
    if (image == null) return null;
    image = img.bakeOrientation(image);
    final longest = image.width > image.height ? image.width : image.height;
    if (longest > kMaxImageDimension) {
      image = image.width >= image.height
          ? img.copyResize(image, width: kMaxImageDimension, interpolation: img.Interpolation.average)
          : img.copyResize(image, height: kMaxImageDimension, interpolation: img.Interpolation.average);
    }
    return Uint8List.fromList(img.encodeJpg(image, quality: kImageQuality));
  }

  /// Trims a logo's blank margins, centres it on a square canvas padded with its own
  /// background (transparent stays transparent), and encodes a [logoSize]px PNG.
  static Future<Uint8List?> processLogo(Uint8List bytes) => Isolate.run(() => processLogoSync(bytes));

  static Uint8List? processLogoSync(Uint8List bytes) {
    var source = img.decodeImage(bytes);
    if (source == null) return null;
    source = img.bakeOrientation(source);
    if (source.numChannels < 4) source = source.convert(numChannels: 4);
    final square = squareLogo(source, logoSize);
    return Uint8List.fromList(img.encodePng(square));
  }

  /// Trims [source]'s uniform border and draws what is left, scaled so its longer side spans
  /// the [size] x [size] canvas.
  static img.Image squareLogo(img.Image source, int size) {
    final corner = source.getPixel(0, 0);
    final trimmed = _trimUniformBorder(source);
    final transparentBg = _isTransparent(corner);
    final canvas = img.Image(width: size, height: size, numChannels: 4);
    img.fill(canvas,
        color: transparentBg
            ? img.ColorRgba8(0, 0, 0, 0)
            : img.ColorRgba8(corner.r.toInt(), corner.g.toInt(), corner.b.toInt(), 255));

    final side = trimmed.width > trimmed.height ? trimmed.width : trimmed.height;
    final scale = size / side;
    final w = (trimmed.width * scale).round().clamp(1, size);
    final h = (trimmed.height * scale).round().clamp(1, size);
    final resized = img.copyResize(trimmed, width: w, height: h, interpolation: img.Interpolation.cubic);
    img.compositeImage(canvas, resized, dstX: (size - w) ~/ 2, dstY: (size - h) ~/ 2);
    return canvas;
  }

  static img.Image _trimUniformBorder(img.Image image) {
    final w = image.width, h = image.height;
    final bg = image.getPixel(0, 0);
    bool row(int y) {
      for (var x = 0; x < w; x++) {
        if (!_matchesBackground(image.getPixel(x, y), bg)) return false;
      }
      return true;
    }

    bool col(int x, int top, int bottom) {
      for (var y = top; y <= bottom; y++) {
        if (!_matchesBackground(image.getPixel(x, y), bg)) return false;
      }
      return true;
    }

    var top = 0;
    while (top < h && row(top)) {
      top++;
    }
    if (top == h) return image; // blank image
    var bottom = h - 1;
    while (bottom > top && row(bottom)) {
      bottom--;
    }
    var left = 0;
    while (left < w && col(left, top, bottom)) {
      left++;
    }
    var right = w - 1;
    while (right > left && col(right, top, bottom)) {
      right--;
    }
    if (left == 0 && top == 0 && right == w - 1 && bottom == h - 1) return image;
    return img.copyCrop(image, x: left, y: top, width: right - left + 1, height: bottom - top + 1);
  }

  static bool _isTransparent(img.Pixel p) => p.a < 16;

  static bool _matchesBackground(img.Pixel p, img.Pixel bg) {
    if (_isTransparent(bg)) return _isTransparent(p);
    if (p.a < 200) return false;
    return (p.r - bg.r).abs() <= logoBgTolerance &&
        (p.g - bg.g).abs() <= logoBgTolerance &&
        (p.b - bg.b).abs() <= logoBgTolerance;
  }
}
