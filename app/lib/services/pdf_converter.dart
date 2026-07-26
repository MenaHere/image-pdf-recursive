import 'dart:io';
import 'dart:typed_data';

import 'package:image/image.dart' as img;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:path/path.dart' as p;

import '../models/image_group.dart';
import '../models/preview_item.dart';
import 'file_namer.dart';
import 'image_concatenator.dart';

/// Converts a list of [PreviewItem]s into PDFs placed inside
/// `<rootDir>/pdfs/`.
///
/// Processes images sequentially — only one image is in memory at a time.
/// JPEG sources are embedded directly without re-encoding.
/// Non-JPEG sources are re-encoded as JPEG at quality 85 for smaller PDFs.
///
/// The [onProgress] callback is invoked after each image/page is processed
/// with `(currentPage, totalPages, currentFileName)`.
class PdfConverter {
  static Future<List<String>> convertAll(
    List<PreviewItem> items,
    String rootDir, {
    void Function(int currentPage, int totalPages, String fileName)? onProgress,
  }) async {
    final outputDir = Directory(p.join(rootDir, 'pdfs'));
    if (!await outputDir.exists()) {
      await outputDir.create(recursive: true);
    }

    // Count total pages for progress.
    final totalPages = items.fold<int>(
      0,
      (sum, item) =>
          sum +
          item.images.where((i) => i.included).fold<int>(
                0,
                (s, img) => s + (img.isGroup ? 1 : img.effectivePaths.length),
              ),
    );

    var currentPage = 0;
    final generatedPaths = <String>[];

    for (final item in items) {
      final included = item.images.where((i) => i.included).toList();
      if (included.isEmpty) continue;

      final pdfFileName = FileNamer.resolve(item.folderName, outputDir.path);
      final pdfPath = p.join(outputDir.path, pdfFileName);
      final pdf = pw.Document();

      for (final preview in included) {
        currentPage++;
        onProgress?.call(currentPage, totalPages, p.basename(pdfPath));

        if (preview.isGroup) {
          await _addGroupPage(pdf, preview.group!);
        } else {
          await _addSingleImagePage(pdf, preview.path);
        }
      }

      if (pdf.document.pdfPageList.pages.isNotEmpty) {
        final file = File(pdfPath);
        await file.writeAsBytes(await pdf.save());
        generatedPaths.add(pdfPath);
      }
    }

    return generatedPaths;
  }

  static Future<void> _addSingleImagePage(pw.Document pdf, String path) async {
    final ext = p.extension(path).toLowerCase();
    final file = File(path);
    final bytes = await file.readAsBytes();

    late final PdfImage pdfImage;

    if (ext == '.jpg' || ext == '.jpeg') {
      // Embed original JPEG bytes directly — no decode, no bloat.
      pdfImage = PdfImage.jpeg(pdf.document, image: bytes);
    } else {
      // Non-JPEG: decode, then re-encode as JPEG for smaller PDF.
      final decoded = img.decodeImage(bytes);
      if (decoded == null) return;
      final rgb = decoded.numChannels == 3
          ? decoded
          : decoded.convert(numChannels: 3);
      final jpgBytes = img.encodeJpg(rgb, quality: 85);
      pdfImage = PdfImage.jpeg(pdf.document, image: Uint8List.fromList(jpgBytes));
    }

    pdf.addPage(
      pw.Page(
        pageFormat: PdfPageFormat(
          pdfImage.width.toDouble(),
          pdfImage.height.toDouble(),
        ),
        build: (_) => pw.Image(pw.ImageProxy(pdfImage)),
      ),
    );
  }

  static Future<void> _addGroupPage(pw.Document pdf, ImageGroup group) async {
    final canvas = await ImageConcatenator.concatenate(
      group.imagePaths,
      group.direction,
    );
    if (canvas == null) return;

    // Encode as JPEG for the PDF (much smaller than raw RGBA).
    final rgb = canvas.numChannels == 3
        ? canvas
        : canvas.convert(numChannels: 3);
    final jpgBytes = img.encodeJpg(rgb, quality: 90);
    final pdfImage = PdfImage.jpeg(
      pdf.document,
      image: Uint8List.fromList(jpgBytes),
    );

    pdf.addPage(
      pw.Page(
        pageFormat: PdfPageFormat(
          pdfImage.width.toDouble(),
          pdfImage.height.toDouble(),
        ),
        build: (_) => pw.Image(pw.ImageProxy(pdfImage)),
      ),
    );
  }
}
