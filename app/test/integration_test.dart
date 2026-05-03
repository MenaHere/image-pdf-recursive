import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_pdf_rf/services/folder_scanner.dart';
import 'package:image_pdf_rf/services/pdf_converter.dart';
import 'package:path/path.dart' as p;

void main() {
  final testRoot = '/tmp/imgtest/A';

  test('end-to-end: scan and convert', () async {
    // Clean slate
    final pdfsDir = Directory(p.join(testRoot, 'pdfs'));
    if (pdfsDir.existsSync()) pdfsDir.deleteSync(recursive: true);

    // Scan
    final folders = await FolderScanner.scan(testRoot);
    expect(folders.length, 3);

    // Convert
    final pdfs = await PdfConverter.convertAll(folders, testRoot);
    expect(pdfs.length, 3);

    // Verify outputs
    final names = pdfs.map((p) => p.split('/').last).toList();
    expect(names, contains('B.pdf'));
    expect(names, contains('C.pdf'));
    expect(names, contains('example1.pdf'));

    // Verify PDFs have correct page counts
    for (final pdf in pdfs) {
      final file = File(pdf);
      expect(file.existsSync(), isTrue);
      expect(file.lengthSync(), greaterThan(1000));
    }

    // Verify B.pdf has 10 pages
    final bContent = File('${pdfsDir.path}/B.pdf').readAsBytesSync();
    final bText = String.fromCharCodes(bContent);
    expect(bText.contains('/Count 10'), isTrue);

    // Verify example1.pdf has 11 pages
    final eContent = File('${pdfsDir.path}/example1.pdf').readAsBytesSync();
    final eText = String.fromCharCodes(eContent);
    expect(eText.contains('/Count 11'), isTrue);
  });
}
