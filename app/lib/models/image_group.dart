import 'dart:typed_data';

/// Direction for concatenating images into a group.
enum ConcatDirection { horizontal, vertical }

/// Represents a group of images that will be concatenated into a single image.
class ImageGroup {
  /// Image paths in the order they were selected by the user.
  final List<String> imagePaths;

  /// Concatenation direction.
  final ConcatDirection direction;

  /// Cached concatenated image bytes (JPEG-encoded).
  /// Generated after user confirms the grouping.
  Uint8List? concatenatedBytes;

  ImageGroup({
    required this.imagePaths,
    required this.direction,
    this.concatenatedBytes,
  });

  String get label => '${imagePaths.length} images · ${direction.name}';
}
