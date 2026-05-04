import 'dart:io';
import 'dart:typed_data';

import 'package:image/image.dart' as img;

import '../models/image_group.dart';

/// Concatenates multiple images horizontally or vertically.
class ImageConcatenator {
  /// Concatenates the images at [paths] in the given [direction].
  /// Returns JPEG-encoded bytes of the combined image, or `null` on failure.
  static Future<Uint8List?> concatenate(
    List<String> paths,
    ConcatDirection direction,
  ) async {
    if (paths.length < 2) return null;

    // Decode all images.
    final images = <img.Image>[];
    for (final path in paths) {
      final file = File(path);
      final bytes = await file.readAsBytes();
      final decoded = img.decodeImage(bytes);
      if (decoded == null) return null;
      images.add(decoded);
    }

    final first = images.first;
    final n = images.length;

    final scaled = <img.Image>[];
    int totalWidth = 0;
    int totalHeight = 0;
    int maxScaledWidth = 0;

    if (direction == ConcatDirection.horizontal) {
      // Default horizontal: scale all images to the first image's height,
      // then concatenate left-to-right.
      final targetHeight = first.height;
      for (final image in images) {
        final ratio = targetHeight / image.height;
        final newWidth = (image.width * ratio).round();
        final resized = img.copyResize(
          image,
          width: newWidth,
          height: targetHeight,
        );
        scaled.add(resized);
        totalWidth += newWidth;
      }
      totalHeight = targetHeight;
    } else {
      // Vertical: scale all images to height = first.height / n,
      // then concatenate top-to-bottom.
      final targetHeight = (first.height / n).round();
      for (final image in images) {
        final ratio = targetHeight / image.height;
        final newWidth = (image.width * ratio).round();
        final resized = img.copyResize(
          image,
          width: newWidth,
          height: targetHeight,
        );
        scaled.add(resized);
        if (newWidth > maxScaledWidth) maxScaledWidth = newWidth;
      }
      totalWidth = maxScaledWidth;
      totalHeight = targetHeight * n;
    }

    // Create canvas and composite images.
    final canvas = img.Image(width: totalWidth, height: totalHeight);
    int offsetX = 0;
    int offsetY = 0;
    for (final image in scaled) {
      img.compositeImage(canvas, image, dstX: offsetX, dstY: offsetY);
      if (direction == ConcatDirection.horizontal) {
        offsetX += image.width;
      } else {
        offsetY += image.height;
      }
    }

    return Uint8List.fromList(img.encodeJpg(canvas, quality: 90));
  }

  /// Generates a small thumbnail from already-concatenated [bytes].
  static Future<Uint8List?> thumbnail(Uint8List bytes, {int size = 72}) async {
    try {
      final decoded = img.decodeImage(bytes);
      if (decoded == null) return null;
      final resized = img.copyResize(
        decoded,
        width: decoded.width > decoded.height ? size : null,
        height: decoded.height >= decoded.width ? size : null,
      );
      return Uint8List.fromList(img.encodeJpg(resized, quality: 75));
    } catch (_) {
      return null;
    }
  }
}
