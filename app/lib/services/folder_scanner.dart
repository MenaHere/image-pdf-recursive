import 'dart:io';
import 'package:path/path.dart' as p;

import '../models/leaf_folder.dart';

/// Extensions recognized as image files.
/// The `image` package supports many more formats; we list the common ones
/// plus a few extras (webp, psd, exr, pnm, etc.).
const _imageExtensions = {
  '.jpg',
  '.jpeg',
  '.png',
  '.gif',
  '.bmp',
  '.tiff',
  '.tif',
  '.tga',
  '.ico',
  '.webp',
  '.psd',
  '.exr',
  '.pbm',
  '.pgm',
  '.ppm',
  '.pnm',
};

/// Recursively scans [rootDir] and returns every leaf folder that contains
/// at least one image.
///
/// A "leaf folder" is defined as any directory that:
/// 1. Contains one or more image files, AND
/// 2. Either has no subdirectories, OR we still include it even if it has
///    subdirectories (because those subdirectories will be returned as their
///    own leaf folders too).
class FolderScanner {
  /// Returns a list of [LeafFolder] objects sorted by path depth (shallow
  /// first) so that the UI shows a predictable order.
  static Future<List<LeafFolder>> scan(String rootDir) async {
    final root = Directory(rootDir);
    if (!await root.exists()) {
      throw ArgumentError('Directory does not exist: $rootDir');
    }

    final results = <LeafFolder>[];
    await _scanRecursive(root, results);

    // Sort by path string for deterministic order.
    results.sort((a, b) => a.path.compareTo(b.path));
    return results;
  }

  static Future<void> _scanRecursive(
    Directory dir,
    List<LeafFolder> accumulator,
  ) async {
    final List<FileSystemEntity> entities;
    try {
      entities = await dir.list().toList();
    } on FileSystemException {
      // Permission denied or other issue — skip this directory.
      return;
    }

    final subDirs = <Directory>[];
    final imageFiles = <String>[];

    for (final entity in entities) {
      if (entity is Directory) {
        subDirs.add(entity);
      } else if (entity is File) {
        final ext = p.extension(entity.path).toLowerCase();
        if (_imageExtensions.contains(ext)) {
          imageFiles.add(entity.path);
        }
      }
    }

    // Natural sort image file names so img2 comes before img10.
    imageFiles.sort(_naturalCompare);

    // If this directory has images, it's a leaf folder.
    if (imageFiles.isNotEmpty) {
      accumulator.add(
        LeafFolder(path: dir.path, imagePaths: imageFiles),
      );
    }

    // Recurse into subdirectories regardless.
    for (final sub in subDirs) {
      await _scanRecursive(sub, accumulator);
    }
  }

  /// Natural sort comparator: treats consecutive digits as numbers.
  static int _naturalCompare(String a, String b) {
    final reg = RegExp(r'(\d+|\D+)');
    final aTokens = reg.allMatches(a).map((m) => m.group(0)!);
    final bTokens = reg.allMatches(b).map((m) => m.group(0)!);

    final aIter = aTokens.iterator;
    final bIter = bTokens.iterator;

    while (aIter.moveNext() && bIter.moveNext()) {
      final aTok = aIter.current;
      final bTok = bIter.current;

      final aNum = int.tryParse(aTok);
      final bNum = int.tryParse(bTok);

      int cmp;
      if (aNum != null && bNum != null) {
        cmp = aNum.compareTo(bNum);
      } else {
        cmp = aTok.toLowerCase().compareTo(bTok.toLowerCase());
      }
      if (cmp != 0) return cmp;
    }

    // One string ran out of tokens.
    return a.length.compareTo(b.length);
  }
}
