import 'dart:io';
import 'dart:typed_data';

import 'package:image/image.dart' as img;

import '../models/image_group.dart';

/// Concatenates multiple images horizontally or vertically.
///
/// Uses a two-pass approach to keep peak memory low:
/// 1. Lightweight header decode to gather dimensions.
/// 2. One-at-a-time full decode → resize → composite, letting each
///    source image be garbage-collected before the next is loaded.
class ImageConcatenator {
  static Future<Uint8List?> concatenate(
    List<String> paths,
    ConcatDirection direction,
  ) async {
    if (paths.length < 2) return null;

    // ── Pass 1: gather dimensions without keeping full images in memory ──
    final infos = <_ImageInfo>[];
    for (final path in paths) {
      final dim = await _readDimensions(path);
      if (dim == null) return null;
      infos.add(dim);
    }

    final n = paths.length;
    final first = infos.first;

    // Compute scaled dimensions and canvas size.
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

    // ── Pass 2: decode, resize, and composite one image at a time ──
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
      // `decoded` and `resized` go out of scope here and can be GC'd.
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

  /// Lightweight dimension reader. Tries a header-only decode first;
  /// falls back to full decode only when necessary.
  static Future<_ImageInfo?> _readDimensions(String path) async {
    try {
      final file = File(path);
      final bytes = await file.readAsBytes();

      final decoder = img.findDecoderForData(bytes);
      final info = decoder?.startDecode(bytes);
      if (info != null) {
        return _ImageInfo(width: info.width, height: info.height);
      }

      // Fallback for formats where startDecode isn't available.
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
