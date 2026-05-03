import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_pdf_rf/models/leaf_folder.dart';
import 'package:image_pdf_rf/models/preview_item.dart';
import 'package:image_pdf_rf/services/thumbnail_generator.dart';
import 'package:image_pdf_rf/services/folder_scanner.dart';
import 'package:image_pdf_rf/services/pdf_converter.dart';

void main() {
  final testRoot = '/tmp/imgtest/A';

  group('ThumbnailGenerator', () {
    test('generates thumbnail for PNG', () async {
      final thumb = await ThumbnailGenerator.generate('$testRoot/B/B1.png', size: 72);
      expect(thumb, isNotNull);
      expect(thumb!.length, greaterThan(0));
    });

    test('generates thumbnail for JPG', () async {
      final thumb = await ThumbnailGenerator.generate('$testRoot/C/C1.jpg', size: 72);
      expect(thumb, isNotNull);
      expect(thumb!.length, greaterThan(0));
    });

    test('generates thumbnail for WebP', () async {
      final thumb = await ThumbnailGenerator.generate('$testRoot/C/example1/D1.webp', size: 72);
      expect(thumb, isNotNull);
      expect(thumb!.length, greaterThan(0));
    });
  });

  group('PreviewItem filtering', () {
    test('excludes individual images', () async {
      final folders = await FolderScanner.scan(testRoot);
      final items = folders.map((f) => PreviewItem(
        folderName: f.name,
        folderPath: f.path,
        images: f.imagePaths.map((p) => PreviewImage(path: p)).toList(),
      )).toList();

      // Exclude first image in B
      items.first.images.first.included = false;
      expect(items.first.includedCount, 9);
      expect(items.first.includedPaths.length, 9);
    });

    test('excludes entire folder', () async {
      final folders = await FolderScanner.scan(testRoot);
      final items = folders.map((f) => PreviewItem(
        folderName: f.name,
        folderPath: f.path,
        images: f.imagePaths.map((p) => PreviewImage(path: p)).toList(),
      )).toList();

      items.first.included = false;
      for (final img in items.first.images) {
        img.included = false;
      }
      expect(items.first.includedCount, 0);
      expect(items.first.includedPaths.isEmpty, isTrue);
    });
  });

  group('End-to-end with filtering', () {
    setUp(() {
      final pdfsDir = Directory('/tmp/imgtest/A/pdfs');
      if (pdfsDir.existsSync()) pdfsDir.deleteSync(recursive: true);
    });

    test('converts only selected images', () async {
      final folders = await FolderScanner.scan(testRoot);
      
      // Simulate user excluding B folder and 5 images from C
      final items = folders.map((f) => PreviewItem(
        folderName: f.name,
        folderPath: f.path,
        images: f.imagePaths.map((p) => PreviewImage(path: p)).toList(),
      )).toList();

      // Exclude B entirely
      items[0].included = false;
      for (final img in items[0].images) {
        img.included = false;
      }

      // Exclude first 5 images from C
      for (var i = 0; i < 5; i++) {
        items[1].images[i].included = false;
      }

      // Build filtered leaf folders
      final filtered = <LeafFolder>[];
      for (final item in items) {
        final paths = item.includedPaths;
        if (paths.isNotEmpty) {
          filtered.add(LeafFolder(path: item.folderPath, imagePaths: paths));
        }
      }

      expect(filtered.length, 2); // C and example1
      expect(filtered[0].imagePaths.length, 5); // C has 5 remaining
      expect(filtered[1].imagePaths.length, 11); // example1 all included

      final pdfs = await PdfConverter.convertAll(filtered, '/tmp/imgtest/A');
      expect(pdfs.length, 2);

      final names = pdfs.map((p) => p.split('/').last).toList();
      expect(names, contains('C.pdf'));
      expect(names, contains('example1.pdf'));
      expect(names, isNot(contains('B.pdf')));
    });
  });
}
