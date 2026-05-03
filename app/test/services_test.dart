import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:image_pdf_rf/models/sort_option.dart';
import 'package:image_pdf_rf/services/folder_scanner.dart';
import 'package:image_pdf_rf/services/file_namer.dart';
import 'package:image_pdf_rf/services/pdf_converter.dart';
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

    test('sorts by time ascending', () async {
      final folders = await FolderScanner.scan(
        testRoot,
        sort: const SortConfig(by: SortBy.time, order: SortOrder.ascending),
      );
      expect(folders.length, 3);
    });

    test('sorts by time descending', () async {
      final folders = await FolderScanner.scan(
        testRoot,
        sort: const SortConfig(by: SortBy.time, order: SortOrder.descending),
      );
      expect(folders.length, 3);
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

  group('PdfConverter', () {
    setUp(() {
      final pdfsDir = Directory('/tmp/imgtest/A/pdfs');
      if (pdfsDir.existsSync()) pdfsDir.deleteSync(recursive: true);
    });

    test('converts leaf folders to PDFs', () async {
      final folders = await FolderScanner.scan(testRoot);
      final pdfs = await PdfConverter.convertAll(folders, '/tmp/imgtest/A');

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
      final pdfs = await PdfConverter.convertAll(folders, '/tmp/imgtest/A');

      final names = pdfs.map((p) => p.split('/').last).toList();
      expect(names, contains('B (1).pdf'));
    });
  });
}
