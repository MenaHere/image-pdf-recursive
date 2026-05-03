import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:image_pdf_rf/main.dart';

void main() {
  testWidgets('App launches with home screen', (WidgetTester tester) async {
    await tester.pumpWidget(const ImagePdfApp());

    expect(find.text('Image to PDF'), findsOneWidget);
    expect(find.text('Select Folder'), findsOneWidget);
  });
}
