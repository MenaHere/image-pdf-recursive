import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:image_pdf_rf/models/image_group.dart';
import 'package:image_pdf_rf/models/preview_item.dart';
import 'package:image_pdf_rf/services/pdf_converter.dart';
import 'package:image_pdf_rf/services/thumbnail_generator.dart';
import 'package:path/path.dart' as p;

void main() {
  late Directory tempDir;

  setUp(() {
    tempDir = Directory.systemTemp.createTempSync('png_alpha_test_');
  });

  tearDown(() {
    // Clear ThumbnailGenerator cache for files we created.
    if (tempDir.existsSync()) {
      for (final entry in tempDir.listSync()) {
        if (entry is File) {
          ThumbnailGenerator.evict([entry.path]);
        }
      }
      tempDir.deleteSync(recursive: true);
    }
  });

  /// Creates a small RGBA (4-channel) PNG image with known pixel colors and
  /// writes it to the temp directory. Returns the absolute file path.
  String createRgbaPng(String fileName,
      {int width = 50, int height = 50}) {
    // Create a 4-channel (RGBA) image so encodePng preserves the alpha.
    final image = img.Image(width: width, height: height, numChannels: 4);

    // Fill with green, 50% alpha
    for (int y = 0; y < height; y++) {
      for (int x = 0; x < width; x++) {
        image.setPixelRgba(x, y, 0, 200, 0, 128);
      }
    }
    // Center pixel: solid red to verify color fidelity
    image.setPixelRgba(width ~/ 2, height ~/ 2, 255, 0, 0, 255);

    final pngBytes = img.encodePng(image);
    final file = File(p.join(tempDir.path, fileName));
    file.writeAsBytesSync(pngBytes);
    return file.path;
  }

  /// Creates a 3-channel (RGB) PNG image (no alpha).
  String createRgbPng(String fileName,
      {int width = 50, int height = 50}) {
    final image = img.Image(width: width, height: height, numChannels: 3);
    for (int y = 0; y < height; y++) {
      for (int x = 0; x < width; x++) {
        image.setPixelRgba(x, y, 0, 0, 255, 255); // blue
      }
    }
    final pngBytes = img.encodePng(image);
    final file = File(p.join(tempDir.path, fileName));
    file.writeAsBytesSync(pngBytes);
    return file.path;
  }

  /// Creates a 1-channel grayscale PNG image (real-world: manga scans, etc.).
  String createGrayscalePng(String fileName,
      {int width = 50, int height = 50}) {
    final image = img.Image(width: width, height: height, numChannels: 1);
    for (int y = 0; y < height; y++) {
      for (int x = 0; x < width; x++) {
        // Gradient from dark to light
        image.setPixelRgba(x, y, (x * 255 ~/ width).clamp(0, 255), 0, 0, 0);
      }
    }
    final pngBytes = img.encodePng(image);
    final file = File(p.join(tempDir.path, fileName));
    file.writeAsBytesSync(pngBytes);
    return file.path;
  }

  group('PNG alpha channel → RGB conversion fix', () {
    group('ThumbnailGenerator', () {
      test('handles RGBA PNG in fast path (small image)', () async {
        // Images <= 320px on longest edge hit the fast path.
        final path = createRgbaPng('small_alpha.png',
            width: 16, height: 16);
        final thumb = await ThumbnailGenerator.generate(path);

        expect(thumb, isNotNull,
            reason: 'Thumbnail should not be null for a valid RGBA PNG');
        expect(thumb!.length, greaterThan(0),
            reason: 'Thumbnail bytes should not be empty');

        // Valid JPEG header: FF D8 FF
        expect(thumb[0], 0xFF, reason: 'JPEG SOI marker byte 0');
        expect(thumb[1], 0xD8, reason: 'JPEG SOI marker byte 1');
        expect(thumb[2], 0xFF, reason: 'JPEG SOI marker byte 2');
      });

      test('handles RGBA PNG in normal path (large image)', () async {
        // Images > 320px on longest edge hit the resize path.
        final path = createRgbaPng('large_alpha.png',
            width: 400, height: 300);
        final thumb = await ThumbnailGenerator.generate(path);

        expect(thumb, isNotNull,
            reason: 'Thumbnail should not be null for a valid RGBA PNG');
        expect(thumb!.length, greaterThan(0),
            reason: 'Thumbnail bytes should not be empty');
        expect(thumb[0], 0xFF, reason: 'JPEG SOI marker byte 0');
        expect(thumb[1], 0xD8, reason: 'JPEG SOI marker byte 1');
        expect(thumb[2], 0xFF, reason: 'JPEG SOI marker byte 2');
      });

      test('handles RGB PNG (no alpha) correctly', () async {
        // Regression: ensure non-alpha images still work.
        final path = createRgbPng('rgb_only.png');
        final thumb = await ThumbnailGenerator.generate(path);

        expect(thumb, isNotNull);
        expect(thumb!.length, greaterThan(0));
        expect(thumb[0], 0xFF);
        expect(thumb[1], 0xD8);
        expect(thumb[2], 0xFF);
      });

      test('handles grayscale PNG (1-channel)', () async {
        final path = createGrayscalePng('gray.png',
            width: 400, height: 300);
        final thumb = await ThumbnailGenerator.generate(path);

        expect(thumb, isNotNull,
            reason: 'Thumbnail should not be null for grayscale PNG');
        expect(thumb!.length, greaterThan(0),
            reason: 'Thumbnail bytes should not be empty');
        expect(thumb[0], 0xFF, reason: 'JPEG SOI marker byte 0');
        expect(thumb[1], 0xD8, reason: 'JPEG SOI marker byte 1');
        expect(thumb[2], 0xFF, reason: 'JPEG SOI marker byte 2');
      });
    });

    group('PdfConverter', () {
      test('converts RGBA PNG images to PDF', () async {
        final path1 = createRgbaPng('img1.png');
        final path2 = createRgbaPng('img2.png');

        // Sanity: files exist on disk.
        expect(File(path1).existsSync(), isTrue);
        expect(File(path2).existsSync(), isTrue);

        final items = [
          PreviewItem(
            folderName: 'rgba_test',
            folderPath: tempDir.path,
            images: [
              PreviewImage(path: path1),
              PreviewImage(path: path2),
            ],
          ),
        ];

        final pdfs = await PdfConverter.convertAll(items, tempDir.path);

        expect(pdfs.length, 1,
            reason: 'One PDF should be produced for one PreviewItem');
        final pdfPath = pdfs.first;
        expect(File(pdfPath).existsSync(), isTrue,
            reason: 'PDF file should exist on disk');
        expect(File(pdfPath).lengthSync(), greaterThan(0),
            reason: 'PDF file should not be empty');

        // Verify PDF header.
        final pdfBytes = File(pdfPath).readAsBytesSync();
        expect(pdfBytes[0], 0x25, reason: 'PDF starts with %');
        expect(pdfBytes[1], 0x50, reason: 'PDF starts with P');
        expect(pdfBytes[2], 0x44, reason: 'PDF starts with D');
        expect(pdfBytes[3], 0x46, reason: 'PDF starts with F');
      });

      test('converts RGB PNG images (no alpha) to PDF', () async {
        // Regression: non-alpha images should still work.
        final path = createRgbPng('no_alpha.png');
        final items = [
          PreviewItem(
            folderName: 'rgb_test',
            folderPath: tempDir.path,
            images: [PreviewImage(path: path)],
          ),
        ];

        final pdfs = await PdfConverter.convertAll(items, tempDir.path);
        expect(pdfs.length, 1);
        expect(File(pdfs.first).lengthSync(), greaterThan(0));
      });

      test('converts grayscale PNG images (1-channel) to PDF', () async {
        final path = createGrayscalePng('gray.png',
            width: 400, height: 300);
        final items = [
          PreviewItem(
            folderName: 'gray_test',
            folderPath: tempDir.path,
            images: [PreviewImage(path: path)],
          ),
        ];

        final pdfs = await PdfConverter.convertAll(items, tempDir.path);
        expect(pdfs.length, 1,
            reason: 'One PDF should be produced for grayscale PNG');
        expect(File(pdfs.first).lengthSync(), greaterThan(0),
            reason: 'PDF should not be empty');
      });

      test('converts grouped RGBA images (ImageGroup path)', () async {
        // Create two RGBA images for grouping.
        final path1 = createRgbaPng('group_a.png');
        final path2 = createRgbaPng('group_b.png');

        final items = [
          PreviewItem(
            folderName: 'group_test',
            folderPath: tempDir.path,
            images: [
              PreviewImage(
                path: 'group_header',
                group: ImageGroup(
                  imagePaths: [path1, path2],
                  direction: ConcatDirection.horizontal,
                ),
              ),
            ],
          ),
        ];

        final pdfs = await PdfConverter.convertAll(items, tempDir.path);
        expect(pdfs.length, 1,
            reason: 'One PDF should be produced for grouped images');
        expect(File(pdfs.first).lengthSync(), greaterThan(0),
            reason: 'PDF with group page should not be empty');
      });

      test('handles JPEG images alongside RGBA PNG', () async {
        // Create a small JPEG reference image.
        final rgb = img.Image(width: 20, height: 20, numChannels: 3);
        for (int y = 0; y < 20; y++) {
          for (int x = 0; x < 20; x++) {
            rgb.setPixelRgba(x, y, 100, 150, 200, 255);
          }
        }
        final jpgBytes = img.encodeJpg(rgb, quality: 85);
        final jpgFile = File(p.join(tempDir.path, 'reference.jpg'));
        jpgFile.writeAsBytesSync(jpgBytes);

        final rgbaFile = createRgbaPng('mixed_rgba.png');

        final items = [
          PreviewItem(
            folderName: 'mixed_test',
            folderPath: tempDir.path,
            images: [
              PreviewImage(path: jpgFile.path),
              PreviewImage(path: rgbaFile),
            ],
          ),
        ];

        final pdfs = await PdfConverter.convertAll(items, tempDir.path);
        expect(pdfs.length, 1);
        expect(File(pdfs.first).lengthSync(), greaterThan(0),
            reason: 'Mix of JPEG + RGBA PNG should produce valid PDF');
      });
    });
  });
}
