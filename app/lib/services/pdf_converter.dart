import 'dart:io';

import 'package:image/image.dart' as img;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:path/path.dart' as p;

import '../models/preview_item.dart';
import 'file_namer.dart';

/// Converts a list of [PreviewItem]s into PDFs placed inside
/// `<rootDir>/pdfs/`.
///
/// The [onProgress] callback is invoked after each image is processed
/// with `(currentFolderIndex, totalFolders, currentImage, totalImages)`.
class PdfConverter {
  static Future<List<String>> convertAll(
    List<PreviewItem> items,
    String rootDir, {
    void Function(int folderIndex, int folderTotal, int imageIndex, int imageTotal)?
        onProgress,
  }) async {
    final outputDir = Directory(p.join(rootDir, 'pdfs'));
    if (!await outputDir.exists()) {
      await outputDir.create(recursive: true);
    }

    final generatedPaths = <String>[];

    for (var fIdx = 0; fIdx < items.length; fIdx++) {
      final item = items[fIdx];
      final pdfFileName = FileNamer.resolve(item.folderName, outputDir.path);
      final pdfPath = p.join(outputDir.path, pdfFileName);

      final pdf = pw.Document();
      final includedImages = item.images.where((i) => i.included).toList();

      for (var iIdx = 0; iIdx < includedImages.length; iIdx++) {
        final preview = includedImages[iIdx];
        onProgress?.call(fIdx + 1, items.length, iIdx + 1, includedImages.length);

        final imageResult = await _loadPreviewImage(preview);
        if (imageResult == null) {
          continue;
        }

        final pdfImage = pw.ImageImage(imageResult.image);

        pdf.addPage(
          pw.Page(
            pageFormat: PdfPageFormat(
              imageResult.width.toDouble(),
              imageResult.height.toDouble(),
            ),
            build: (pw.Context context) {
              return pw.Center(
                child: pw.Image(pdfImage, fit: pw.BoxFit.contain),
              );
            },
          ),
        );
      }

      if (pdf.document.pdfPageList.pages.isNotEmpty) {
        final file = File(pdfPath);
        await file.writeAsBytes(await pdf.save());
        generatedPaths.add(pdfPath);
      }
    }

    return generatedPaths;
  }

  /// Loads a [PreviewImage], handling both single images and groups.
  static Future<({img.Image image, int width, int height})?> _loadPreviewImage(
    PreviewImage preview,
  ) async {
    try {
      img.Image? decoded;

      if (preview.group != null && preview.group!.concatenatedBytes != null) {
        // Use pre-concatenated group image.
        decoded = img.decodeImage(preview.group!.concatenatedBytes!);
      } else {
        // Single image: read from disk.
        final file = File(preview.path);
        final bytes = await file.readAsBytes();
        decoded = img.decodeImage(bytes);
      }

      if (decoded == null) return null;

      return (
        image: decoded,
        width: decoded.width,
        height: decoded.height,
      );
    } catch (e) {
      return null;
    }
  }
}
