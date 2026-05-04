import 'package:flutter/material.dart';

import 'screens/home_screen.dart';
import 'services/thumbnail_generator.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await ThumbnailGenerator.init();
  runApp(const ImagePdfApp());
}

class ImagePdfApp extends StatelessWidget {
  const ImagePdfApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Image to PDF',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: Colors.teal,
          brightness: Brightness.light,
        ),
        useMaterial3: true,
      ),
      home: const HomeScreen(),
    );
  }
}
