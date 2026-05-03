import 'dart:typed_data';

/// Represents a single image within a preview folder.
class PreviewImage {
  /// Absolute path to the image file.
  final String path;

  /// Lazily-loaded thumbnail bytes (JPEG-encoded).
  Uint8List? thumbnail;

  /// Whether this image is included in the conversion.
  bool included;

  PreviewImage({
    required this.path,
    this.thumbnail,
    this.included = true,
  });
}

/// Represents a leaf folder in the preview screen.
class PreviewItem {
  /// Name of the folder (last path segment).
  final String folderName;

  /// Absolute path to the folder.
  final String folderPath;

  /// Images inside this folder.
  final List<PreviewImage> images;

  /// Whether the entire folder is included.
  bool included;

  /// Whether the folder section is expanded in the UI.
  bool expanded;

  PreviewItem({
    required this.folderName,
    required this.folderPath,
    required this.images,
    this.included = true,
    this.expanded = true,
  });

  /// Number of images currently included.
  int get includedCount => images.where((i) => i.included).length;

  /// Total number of images.
  int get totalCount => images.length;

  /// Returns only the included image paths.
  List<String> get includedPaths =>
      images.where((i) => i.included).map((i) => i.path).toList();
}
