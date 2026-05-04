import 'dart:typed_data';

import 'image_group.dart';

/// Represents a single image or a grouped image within a preview folder.
class PreviewImage {
  /// Absolute path to the image file.
  /// For groups, this is the path of the first image (used as an ID).
  final String path;

  /// If not null, this preview item represents a group of concatenated images.
  final ImageGroup? group;

  /// Lazily-loaded thumbnail bytes (JPEG-encoded).
  Uint8List? thumbnail;

  /// Whether this image (or group) is included in the conversion.
  bool included;

  PreviewImage({
    required this.path,
    this.group,
    this.thumbnail,
    this.included = true,
  });

  /// Returns the effective list of image paths this preview item represents.
  List<String> get effectivePaths => group?.imagePaths ?? [path];

  /// True if this item represents a concatenated group.
  bool get isGroup => group != null;

  /// Display label for the item.
  String get label => group?.label ?? path;
}

/// Represents a leaf folder in the preview screen.
class PreviewItem {
  /// Name of the folder (last path segment).
  final String folderName;

  /// Absolute path to the folder.
  final String folderPath;

  /// Images (and groups) inside this folder.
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

  /// Number of effective images currently included.
  int get includedCount => images.where((i) => i.included).fold(
        0,
        (sum, img) => sum + img.effectivePaths.length,
      );

  /// Total number of effective images (counting group members).
  int get totalCount => images.fold(
        0,
        (sum, img) => sum + img.effectivePaths.length,
      );

  /// Returns only the included image paths (expanding groups).
  List<String> get includedPaths => images
      .where((i) => i.included)
      .expand((i) => i.effectivePaths)
      .toList();
}
