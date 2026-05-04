import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_pdf_rf/models/leaf_folder.dart';
import 'package:image_pdf_rf/models/preview_item.dart';
import 'package:image_pdf_rf/services/pdf_converter.dart';

void main() {
  test('PDF size is close to source JPEGs', () async {
    final items = [
      PreviewItem(
        folderName: 'B',
        folderPath: '/tmp/imgtest2/A/B',
        images: [
          PreviewImage(path: '/tmp/imgtest2/A/B/img1.jpg'),
          PreviewImage(path: '/tmp/imgtest2/A/B/img2.jpg'),
          PreviewImage(path: '/tmp/imgtest2/A/B/img3.jpg'),
        ],
      ),
      PreviewItem(
        folderName: 'C',
        folderPath: '/tmp/imgtest2/A/C',
        images: [
          PreviewImage(path: '/tmp/imgtest2/A/C/photo1.jpg'),
          PreviewImage(path: '/tmp/imgtest2/A/C/photo2.jpg'),
          PreviewImage(path: '/tmp/imgtest2/A/C/photo3.jpg'),
        ],
      ),
    ];

    final pdfs = await PdfConverter.convertAll(items, '/tmp/imgtest2/A');
    expect(pdfs.length, 2);

    // PDF should be roughly the same size as source JPEGs (not 10x larger)
    final bPdfSize = File(pdfs[0]).lengthSync();
    final cPdfSize = File(pdfs[1]).lengthSync();
    
    // Source: 3 * ~33KB = ~100KB. PDF should be under 200KB (2x max).
    expect(bPdfSize, lessThan(200 * 1024));
    expect(cPdfSize, lessThan(200 * 1024));

    print('B.pdf: $bPdfSize bytes');
    print('C.pdf: $cPdfSize bytes');
  });
}
