import 'dart:io';
import 'dart:typed_data';

import 'package:image/image.dart' as img;

/// Generates JPEG thumbnails from image files using the pure-Dart `image` package.
class ThumbnailGenerator {
  /// Generates a square thumbnail of [size]×[size] pixels from [imagePath].
  /// Returns JPEG-encoded bytes suitable for `Image.memory()`, or `null` on failure.
  static Future<Uint8List?> generate(String imagePath, {int size = 80}) async {
    try {
      final file = File(imagePath);
      final bytes = await file.readAsBytes();

      final decoded = img.decodeImage(bytes);
      if (decoded == null) return null;

      // Resize to fit within [size]×[size] while maintaining aspect ratio.
      final resized = img.copyResize(
        decoded,
        width: decoded.width > decoded.height ? size : null,
        height: decoded.height >= decoded.width ? size : null,
      );

      // Encode as JPEG for compact memory usage.
      final jpeg = img.encodeJpg(resized, quality: 75);
      return Uint8List.fromList(jpeg);
    } catch (e) {
      return null;
    }
  }
}
