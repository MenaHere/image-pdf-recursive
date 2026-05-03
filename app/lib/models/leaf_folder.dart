import 'dart:io';

/// Represents a leaf folder discovered during scanning.
/// A leaf folder is a directory that contains images and is either:
/// - a directory with no subdirectories, or
/// - a directory that contains images (even if it has subdirectories,
///   it still produces its own PDF).
class LeafFolder {
  /// Absolute path to the folder.
  final String path;

  /// Sorted list of absolute paths to image files inside this folder.
  final List<String> imagePaths;

  LeafFolder({required this.path, required this.imagePaths});

  /// The folder name (last segment of the path).
  String get name => path.split(Platform.pathSeparator).last;

  @override
  String toString() => 'LeafFolder(name: $name, images: ${imagePaths.length})';
}
