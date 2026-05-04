import 'dart:io';

import 'package:image/image.dart' as img;

import '../models/image_group.dart';

/// Concatenates multiple images horizontally or vertically.
///
/// Returns a single [img.Image] (not bytes) so the caller can decide
/// how to encode it. Images are processed one at a time to keep
/// peak memory low.
class ImageConcatenator {
  /// Concatenates the images at [paths] in the given [direction].
  /// Returns the combined image, or `null` on failure.
  static Future<img.Image?> concatenate(
    List<String> paths,
    ConcatDirection direction,
  ) async {
    if (paths.length < 2) return null;

    // Pass 1: gather dimensions without keeping full images.
    final infos = <_ImageInfo>[];
    for (final path in paths) {
      final dim = await _readDimensions(path);
      if (dim == null) return null;
      infos.add(dim);
    }

    final n = paths.length;
    final first = infos.first;

    late final List<_ScaledDim> scaledDims;
    late final int canvasWidth;
    late final int canvasHeight;

    if (direction == ConcatDirection.horizontal) {
      final targetHeight = first.height;
      scaledDims = infos.map((info) {
        final ratio = targetHeight / info.height;
        return _ScaledDim(
          width: (info.width * ratio).round(),
          height: targetHeight,
        );
      }).toList();
      canvasWidth = scaledDims.fold(0, (sum, d) => sum + d.width);
      canvasHeight = targetHeight;
    } else {
      final targetHeight = (first.height / n).round();
      scaledDims = infos.map((info) {
        final ratio = targetHeight / info.height;
        return _ScaledDim(
          width: (info.width * ratio).round(),
          height: targetHeight,
        );
      }).toList();
      canvasWidth = scaledDims.map((d) => d.width).reduce(
            (a, b) => a > b ? a : b,
          );
      canvasHeight = targetHeight * n;
    }

    // Pass 2: decode, resize, composite one image at a time.
    final canvas = img.Image(width: canvasWidth, height: canvasHeight);
    int offsetX = 0;
    int offsetY = 0;

    for (var i = 0; i < paths.length; i++) {
      final decoded = await _decodeImage(paths[i]);
      if (decoded == null) continue;

      final resized = img.copyResize(
        decoded,
        width: scaledDims[i].width,
        height: scaledDims[i].height,
      );

      img.compositeImage(canvas, resized, dstX: offsetX, dstY: offsetY);

      if (direction == ConcatDirection.horizontal) {
        offsetX += resized.width;
      } else {
        offsetY += resized.height;
      }
      // decoded and resized go out of scope → GC can collect.
    }

    return canvas;
  }

  static Future<_ImageInfo?> _readDimensions(String path) async {
    try {
      final file = File(path);
      final bytes = await file.readAsBytes();

      final decoder = img.findDecoderForData(bytes);
      final info = decoder?.startDecode(bytes);
      if (info != null) {
        return _ImageInfo(width: info.width, height: info.height);
      }

      final decoded = img.decodeImage(bytes);
      if (decoded == null) return null;
      return _ImageInfo(width: decoded.width, height: decoded.height);
    } catch (_) {
      return null;
    }
  }

  static Future<img.Image?> _decodeImage(String path) async {
    try {
      final file = File(path);
      final bytes = await file.readAsBytes();
      return img.decodeImage(bytes);
    } catch (_) {
      return null;
    }
  }
}

class _ImageInfo {
  final int width;
  final int height;
  _ImageInfo({required this.width, required this.height});
}

class _ScaledDim {
  final int width;
  final int height;
  _ScaledDim({required this.width, required this.height});
}
