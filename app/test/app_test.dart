import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:image_pdf_rf/models/image_group.dart';
import 'package:image_pdf_rf/models/preview_item.dart';
import 'package:image_pdf_rf/models/sort_option.dart';
import 'package:image_pdf_rf/services/folder_scanner.dart';
import 'package:image_pdf_rf/services/file_namer.dart';
import 'package:image_pdf_rf/services/pdf_converter.dart';
import 'package:image_pdf_rf/services/thumbnail_generator.dart';
import 'package:image_pdf_rf/services/image_concatenator.dart';
import 'package:path/path.dart' as p;

void main() {
  final testRoot = '/tmp/imgtest/A';

  group('FolderScanner', () {
    test('finds all leaf folders with images', () async {
      final folders = await FolderScanner.scan(testRoot);
      expect(folders.length, 3);

      final names = folders.map((f) => f.name).toList();
      expect(names, contains('B'));
      expect(names, contains('C'));
      expect(names, contains('example1'));
    });

    test('B folder has 10 images sorted naturally', () async {
      final folders = await FolderScanner.scan(testRoot);
      final b = folders.firstWhere((f) => f.name == 'B');
      expect(b.imagePaths.length, 10);
      expect(p.basename(b.imagePaths.first), 'B1.png');
      expect(p.basename(b.imagePaths.last), 'B10.png');
    });

    test('sorts by name ascending by default', () async {
      final folders = await FolderScanner.scan(testRoot);
      final names = folders.map((f) => f.name).toList();
      expect(names, ['B', 'C', 'example1']);
    });

    test('sorts by name descending', () async {
      final folders = await FolderScanner.scan(
        testRoot,
        sort: const SortConfig(by: SortBy.name, order: SortOrder.descending),
      );
      final names = folders.map((f) => f.name).toList();
      expect(names, ['example1', 'C', 'B']);
    });
  });

  group('FileNamer', () {
    test('returns base name when no conflict', () {
      final name = FileNamer.resolve('test', '/tmp');
      expect(name, 'test.pdf');
    });
  });

  group('Image decoding', () {
    test('decodes PNG', () async {
      final bytes = await File('$testRoot/B/B1.png').readAsBytes();
      final decoded = img.decodeImage(bytes);
      expect(decoded, isNotNull);
      expect(decoded!.width, 200);
    });

    test('decodes JPG', () async {
      final bytes = await File('$testRoot/C/C1.jpg').readAsBytes();
      final decoded = img.decodeImage(bytes);
      expect(decoded, isNotNull);
      expect(decoded!.width, 300);
    });

    test('decodes WebP', () async {
      final bytes = await File('$testRoot/C/example1/D1.webp').readAsBytes();
      final decoded = img.decodeImage(bytes);
      expect(decoded, isNotNull);
      expect(decoded!.width, 400);
    });
  });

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

  group('ImageConcatenator', () {
    test('concatenates horizontally', () async {
      final paths = [
        '$testRoot/B/B1.png',
        '$testRoot/B/B2.png',
      ];
      final result = await ImageConcatenator.concatenate(
        paths,
        ConcatDirection.horizontal,
      );
      expect(result, isNotNull);
      expect(result!.length, greaterThan(0));

      // Verify dimensions: same height as first image, combined width.
      final decoded = img.decodeImage(result);
      expect(decoded, isNotNull);
      expect(decoded!.height, 100); // B images are 200x100
    });

    test('concatenates vertically', () async {
      final paths = [
        '$testRoot/B/B1.png',
        '$testRoot/B/B2.png',
      ];
      final result = await ImageConcatenator.concatenate(
        paths,
        ConcatDirection.vertical,
      );
      expect(result, isNotNull);
      expect(result!.length, greaterThan(0));

      // Verify dimensions: height = first.height / 2 = 50 per image.
      final decoded = img.decodeImage(result);
      expect(decoded, isNotNull);
      expect(decoded!.height, 100); // 50 + 50 = 100
    });

    test('generates thumbnail from concatenated bytes', () async {
      final paths = ['$testRoot/B/B1.png', '$testRoot/B/B2.png'];
      final concatenated = await ImageConcatenator.concatenate(
        paths,
        ConcatDirection.horizontal,
      );
      final thumb = await ImageConcatenator.thumbnail(concatenated!, size: 72);
      expect(thumb, isNotNull);
      expect(thumb!.length, greaterThan(0));
    });
  });

  group('PreviewItem', () {
    test('excludes individual images', () {
      final item = PreviewItem(
        folderName: 'Test',
        folderPath: '/tmp/test',
        images: [
          PreviewImage(path: '/tmp/a.png'),
          PreviewImage(path: '/tmp/b.png'),
        ],
      );
      item.images.first.included = false;
      expect(item.includedCount, 1);
      expect(item.includedPaths, ['/tmp/b.png']);
    });

    test('group expands to multiple paths', () {
      final group = ImageGroup(
        imagePaths: ['/tmp/a.png', '/tmp/b.png'],
        direction: ConcatDirection.horizontal,
      );
      final item = PreviewItem(
        folderName: 'Test',
        folderPath: '/tmp/test',
        images: [
          PreviewImage(path: '/tmp/a.png', group: group),
        ],
      );
      expect(item.totalCount, 2);
      expect(item.includedCount, 2);
      expect(item.includedPaths, ['/tmp/a.png', '/tmp/b.png']);
    });
  });

  group('PdfConverter', () {
    setUp(() {
      final pdfsDir = Directory('/tmp/imgtest/A/pdfs');
      if (pdfsDir.existsSync()) pdfsDir.deleteSync(recursive: true);
    });

    test('converts preview items to PDFs', () async {
      final folders = await FolderScanner.scan(testRoot);
      final items = folders
          .map((f) => PreviewItem(
                folderName: f.name,
                folderPath: f.path,
                images: f.imagePaths
                    .map((p) => PreviewImage(path: p))
                    .toList(),
              ))
          .toList();

      final pdfs = await PdfConverter.convertAll(items, '/tmp/imgtest/A');

      expect(pdfs.length, 3);
      for (final pdf in pdfs) {
        expect(File(pdf).existsSync(), isTrue);
        expect(File(pdf).lengthSync(), greaterThan(0));
      }

      final names = pdfs.map((p) => p.split('/').last).toList();
      expect(names, contains('B.pdf'));
      expect(names, contains('C.pdf'));
      expect(names, contains('example1.pdf'));
    });

    test('handles duplicate names', () async {
      final outDir = Directory('/tmp/imgtest/A/pdfs');
      if (!outDir.existsSync()) outDir.createSync(recursive: true);
      File('${outDir.path}/B.pdf').writeAsStringSync('placeholder');

      final folders = await FolderScanner.scan(testRoot);
      final items = folders
          .map((f) => PreviewItem(
                folderName: f.name,
                folderPath: f.path,
                images: f.imagePaths
                    .map((p) => PreviewImage(path: p))
                    .toList(),
              ))
          .toList();

      final pdfs = await PdfConverter.convertAll(items, '/tmp/imgtest/A');
      final names = pdfs.map((p) => p.split('/').last).toList();
      expect(names, contains('B (1).pdf'));
    });

    test('converts with grouped images', () async {
      final folders = await FolderScanner.scan(testRoot);
      final items = folders
          .map((f) => PreviewItem(
                folderName: f.name,
                folderPath: f.path,
                images: f.imagePaths
                    .map((p) => PreviewImage(path: p))
                    .toList(),
              ))
          .toList();

      // Group first 3 images in B folder.
      final bItem = items.firstWhere((i) => i.folderName == 'B');
      final groupPaths = bItem.images.take(3).map((i) => i.path).toList();
      final concatenated = await ImageConcatenator.concatenate(
        groupPaths,
        ConcatDirection.horizontal,
      );

      bItem.images.removeRange(0, 3);
      bItem.images.insert(
        0,
        PreviewImage(
          path: groupPaths.first,
          group: ImageGroup(
            imagePaths: groupPaths,
            direction: ConcatDirection.horizontal,
            concatenatedBytes: concatenated,
          ),
        ),
      );

      final pdfs = await PdfConverter.convertAll(items, '/tmp/imgtest/A');
      expect(pdfs.length, 3);

      // B.pdf should have 8 pages: 1 group page + 7 single pages.
      final bPdf = pdfs.firstWhere((p) => p.endsWith('B.pdf'));
      final content = File(bPdf).readAsBytesSync();
      final text = String.fromCharCodes(content);
      expect(text.contains('/Count 8'), isTrue);
    });
  });
}
