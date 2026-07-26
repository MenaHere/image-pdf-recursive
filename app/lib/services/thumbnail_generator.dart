import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:image/image.dart' as img;

import 'settings_service.dart';

/// Generates JPEG thumbnails from image files.
///
/// Thumbnail generation is throttled to a configurable number of concurrent
/// operations to avoid decoding too many large images simultaneously.
class ThumbnailGenerator {
  static final _cache = <String, Uint8List?>{};
  static final _pending = <String, Future<Uint8List?>>{};
  static final _semaphore = _Semaphore(maxConcurrent: 4);

  /// Thumbnail source size in pixels. Larger = sharper thumbnails but more RAM.
  static const thumbnailSize = 160;

  /// Call once at app startup to load the saved concurrency limit.
  static Future<void> init() async {
    final value = await SettingsService.getMaxConcurrent();
    _semaphore.maxConcurrent = value;
  }

  /// Updates the concurrency limit at runtime.
  static void setMaxConcurrent(int value) {
    _semaphore.maxConcurrent = value;
  }

  /// Removes cached thumbnails for the given paths so they can be GC'd.
  static void evict(Iterable<String> paths) {
    for (final path in paths) {
      _cache.remove(path);
    }
  }

  /// Generates a thumbnail of roughly [thumbnailSize] pixels on the longest
  /// edge from [imagePath]. Returns JPEG-encoded bytes, or `null` on failure.
  static Future<Uint8List?> generate(String imagePath) async {
    if (_cache.containsKey(imagePath)) return _cache[imagePath];
    if (_pending.containsKey(imagePath)) return _pending[imagePath];

    final future = _semaphore.run(() => _generateInternal(imagePath));
    _pending[imagePath] = future;

    final result = await future;
    _cache[imagePath] = result;
    _pending.remove(imagePath);
    return result;
  }

  static Future<Uint8List?> _generateInternal(String imagePath) async {
    try {
      final file = File(imagePath);
      final bytes = await file.readAsBytes();

      // Try a lightweight header-only decode first.
      final decoder = img.findDecoderForData(bytes);
      final info = decoder?.startDecode(bytes);
      if (info != null &&
          info.width <= thumbnailSize * 2 &&
          info.height <= thumbnailSize * 2) {
        final decoded = decoder!.decode(bytes);
        if (decoded != null) {
          final rgb = decoded.numChannels == 3
              ? decoded
              : decoded.convert(numChannels: 3);
          return Uint8List.fromList(img.encodeJpg(rgb, quality: 85));
        }
      }

      final decoded = img.decodeImage(bytes);
      if (decoded == null) return null;

      final resized = img.copyResize(
        decoded,
        width: decoded.width > decoded.height ? thumbnailSize : null,
        height: decoded.height >= decoded.width ? thumbnailSize : null,
      );
      final rgb = resized.numChannels == 3
          ? resized
          : resized.convert(numChannels: 3);
      return Uint8List.fromList(img.encodeJpg(rgb, quality: 85));
    } catch (e) {
      return null;
    }
  }
}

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
