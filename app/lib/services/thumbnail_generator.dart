import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:image/image.dart' as img;

import 'settings_service.dart';

/// Generates JPEG thumbnails from image files using the pure-Dart `image` package.
///
/// Thumbnail generation is throttled to a configurable number of concurrent
/// operations (default 4) to avoid decoding too many large images simultaneously.
class ThumbnailGenerator {
  static final _cache = <String, Uint8List?>{};
  static final _pending = <String, Future<Uint8List?>>{};
  static final _semaphore = _Semaphore(maxConcurrent: 4);

  /// Call once at app startup to load the saved concurrency limit.
  static Future<void> init() async {
    final value = await SettingsService.getMaxConcurrent();
    _semaphore.maxConcurrent = value;
  }

  /// Updates the concurrency limit at runtime.
  static void setMaxConcurrent(int value) {
    _semaphore.maxConcurrent = value;
  }

  /// Generates a square-ish thumbnail of roughly [size]×[size] pixels from
  /// [imagePath]. Returns JPEG-encoded bytes suitable for `Image.memory()`,
  /// or `null` on failure.
  static Future<Uint8List?> generate(String imagePath, {int size = 72}) async {
    if (_cache.containsKey(imagePath)) return _cache[imagePath];
    if (_pending.containsKey(imagePath)) return _pending[imagePath];

    final future = _semaphore.run(() => _generateInternal(imagePath, size: size));
    _pending[imagePath] = future;

    final result = await future;
    _cache[imagePath] = result;
    _pending.remove(imagePath);
    return result;
  }

  static Future<Uint8List?> _generateInternal(String imagePath,
      {int size = 72}) async {
    try {
      final file = File(imagePath);
      final bytes = await file.readAsBytes();

      // Try a lightweight header-only decode first to see if the image
      // is already small enough to skip resizing entirely.
      final decoder = img.findDecoderForData(bytes);
      final info = decoder?.startDecode(bytes);
      if (info != null &&
          info.width <= size * 2 &&
          info.height <= size * 2) {
        // Image is already tiny — just re-encode as JPEG for uniform output.
        final decoded = decoder!.decode(bytes);
        if (decoded != null) {
          return Uint8List.fromList(img.encodeJpg(decoded, quality: 75));
        }
      }

      // Full decode + resize.
      final decoded = img.decodeImage(bytes);
      if (decoded == null) return null;

      final resized = img.copyResize(
        decoded,
        width: decoded.width > decoded.height ? size : null,
        height: decoded.height >= decoded.width ? size : null,
      );
      return Uint8List.fromList(img.encodeJpg(resized, quality: 75));
    } catch (e) {
      return null;
    }
  }
}

/// Simple async semaphore that limits the number of concurrent operations.
class _Semaphore {
  int maxConcurrent;
  int _running = 0;
  final _queue = <Future<void> Function()>[];

  _Semaphore({this.maxConcurrent = 4});

  Future<T> run<T>(Future<T> Function() task) {
    final completer = Completer<T>();

    Future<void> wrapper() async {
      try {
        final result = await task();
        completer.complete(result);
      } catch (e, st) {
        completer.completeError(e, st);
      } finally {
        _running--;
        _drain();
      }
    }

    _queue.add(wrapper);
    _drain();
    return completer.future;
  }

  void _drain() {
    while (_queue.isNotEmpty && _running < maxConcurrent) {
      _running++;
      final task = _queue.removeAt(0);
      // ignore: unawaited_futures
      task();
    }
  }
}
