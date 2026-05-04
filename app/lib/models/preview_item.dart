import 'image_group.dart';

/// Represents a single image row or a group header row in the preview list.
class PreviewImage {
  /// Absolute path to the image file.
  /// For group headers, this is a synthetic ID.
  final String path;

  /// If not null, this row IS a group header (not a single image).
  final ImageGroup? group;

  /// Whether this row's detail is expanded:
  /// - For a group header: whether member list is visible.
  /// - For a single image: whether thumbnail preview is visible.
  bool expanded;

  /// Whether this image (or group) is included in the conversion.
  bool included;

  PreviewImage({
    required this.path,
    this.group,
    this.expanded = false,
    this.included = true,
  });

  /// Returns the list of source image paths this item represents.
  List<String> get effectivePaths => group?.imagePaths ?? [path];

  /// True if this row is a group header.
  bool get isGroup => group != null;

  /// Display label.
  String get label => group?.label ?? path;
}

/// Represents a leaf folder in the preview screen.
class PreviewItem {
  final String folderName;
  final String folderPath;
  final List<PreviewImage> images;
  bool included;
  bool expanded;

  PreviewItem({
    required this.folderName,
    required this.folderPath,
    required this.images,
    this.included = true,
    this.expanded = false,
  });

  int get includedCount => images.where((i) => i.included).fold(
        0,
        (sum, img) => sum + img.effectivePaths.length,
      );

  int get totalCount => images.fold(
        0,
        (sum, img) => sum + img.effectivePaths.length,
      );

  List<String> get includedPaths => images
      .where((i) => i.included)
      .expand((i) => i.effectivePaths)
      .toList();
}
