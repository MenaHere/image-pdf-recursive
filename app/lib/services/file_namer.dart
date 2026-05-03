import 'dart:io';
import 'package:path/path.dart' as p;

/// Resolves a unique file name inside [targetDir].
/// If `baseName.pdf` already exists, tries `baseName (1).pdf`, etc.
class FileNamer {
  static String resolve(String baseName, String targetDir) {
    final ext = '.pdf';
    var candidate = '$baseName$ext';
    var counter = 1;

    while (File(p.join(targetDir, candidate)).existsSync()) {
      candidate = '$baseName ($counter)$ext';
      counter++;
    }

    return candidate;
  }
}
