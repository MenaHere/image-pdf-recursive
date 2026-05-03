import 'dart:io';
import 'package:path/path.dart' as p;

import '../models/leaf_folder.dart';
import '../models/sort_option.dart';

/// Extensions recognized as image files.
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
class FolderScanner {
  static Future<List<LeafFolder>> scan(
    String rootDir, {
    SortConfig sort = const SortConfig(),
  }) async {
    final root = Directory(rootDir);
    if (!await root.exists()) {
      throw ArgumentError('Directory does not exist: $rootDir');
    }

    final results = <LeafFolder>[];
    await _scanRecursive(root, results);

    // Sort leaf folders themselves according to config.
    _sortLeafFolders(results, sort);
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

    if (imageFiles.isNotEmpty) {
      accumulator.add(
        LeafFolder(path: dir.path, imagePaths: imageFiles),
      );
    }

    for (final sub in subDirs) {
      await _scanRecursive(sub, accumulator);
    }
  }

  static void _sortLeafFolders(List<LeafFolder> folders, SortConfig sort) {
    final multiplier = sort.order == SortOrder.ascending ? 1 : -1;

    switch (sort.by) {
      case SortBy.name:
        folders.sort((a, b) =>
            multiplier * _naturalCompare(a.name, b.name));
      case SortBy.time:
        folders.sort((a, b) {
          final aTime = _folderModTime(a);
          final bTime = _folderModTime(b);
          return multiplier * aTime.compareTo(bTime);
        });
    }
  }

  static DateTime _folderModTime(LeafFolder folder) {
    try {
      return Directory(folder.path).statSync().modified;
    } catch (_) {
      return DateTime(1970);
    }
  }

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

    return a.length.compareTo(b.length);
  }
}
