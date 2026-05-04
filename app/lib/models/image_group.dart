/// Direction for concatenating images into a group.
enum ConcatDirection { horizontal, vertical }

/// Represents a group of images that will be concatenated into a single image.
/// This is pure metadata — no image data is stored in memory.
/// Concatenation happens only during PDF output.
class ImageGroup {
  /// Image paths in the order they were selected by the user.
  final List<String> imagePaths;

  /// Concatenation direction.
  final ConcatDirection direction;

  /// Whether the group's member list is expanded in the UI.
  bool expanded;

  ImageGroup({
    required this.imagePaths,
    required this.direction,
    this.expanded = false,
  });

  String get label => '${imagePaths.length} images · ${direction.name}';
}
