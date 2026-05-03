import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;

import '../models/leaf_folder.dart';
import '../services/folder_scanner.dart';
import '../services/pdf_converter.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  String? _selectedPath;
  bool _isScanning = false;
  bool _isConverting = false;
  List<LeafFolder> _leafFolders = [];
  List<String> _generatedPdfs = [];
  String _status = '';
  String? _error;

  Future<void> _pickFolder() async {
    setState(() {
      _error = null;
      _leafFolders = [];
      _generatedPdfs = [];
      _status = '';
    });

    final result = await FilePicker.getDirectoryPath();
    if (result == null) return;

    setState(() {
      _selectedPath = result;
      _isScanning = true;
      _status = 'Scanning folders…';
    });

    try {
      final folders = await FolderScanner.scan(result);
      setState(() {
        _leafFolders = folders;
        _isScanning = false;
        _status = 'Found ${folders.length} folder(s) with images.';
      });
    } catch (e) {
      setState(() {
        _isScanning = false;
        _error = 'Scan failed: $e';
      });
    }
  }

  Future<void> _convert() async {
    if (_selectedPath == null || _leafFolders.isEmpty) return;

    setState(() {
      _isConverting = true;
      _generatedPdfs = [];
      _error = null;
      _status = 'Starting conversion…';
    });

    try {
      final pdfs = await PdfConverter.convertAll(
        _leafFolders,
        _selectedPath!,
        onProgress: (fIdx, fTotal, iIdx, iTotal) {
          setState(() {
            _status = 'Folder $fIdx / $fTotal  •  Image $iIdx / $iTotal';
          });
        },
      );

      setState(() {
        _generatedPdfs = pdfs;
        _isConverting = false;
        _status = 'Done! Created ${pdfs.length} PDF(s).';
      });
    } catch (e) {
      setState(() {
        _isConverting = false;
        _error = 'Conversion failed: $e';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Image to PDF'),
        backgroundColor: theme.colorScheme.inversePrimary,
      ),
      body: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Folder picker
            ElevatedButton.icon(
              onPressed: _isScanning || _isConverting ? null : _pickFolder,
              icon: const Icon(Icons.folder_open),
              label: const Text('Select Folder'),
              style: ElevatedButton.styleFrom(
                padding: const EdgeInsets.symmetric(vertical: 16),
              ),
            ),
            const SizedBox(height: 16),

            // Selected path
            if (_selectedPath != null)
              Text(
                'Selected: $_selectedPath',
                style: theme.textTheme.bodyMedium,
              ),

            const SizedBox(height: 16),

            // Status / progress
            if (_isScanning || _isConverting)
              Column(
                children: [
                  LinearProgressIndicator(
                    backgroundColor: theme.colorScheme.surfaceContainerHighest,
                  ),
                  const SizedBox(height: 8),
                  Text(_status, style: theme.textTheme.bodySmall),
                ],
              )
            else if (_status.isNotEmpty)
              Text(_status, style: theme.textTheme.bodyMedium),

            const SizedBox(height: 16),

            // Error
            if (_error != null)
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: theme.colorScheme.errorContainer,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  _error!,
                  style: TextStyle(color: theme.colorScheme.onErrorContainer),
                ),
              ),

            const SizedBox(height: 16),

            // Convert button
            if (_leafFolders.isNotEmpty && !_isConverting)
              ElevatedButton.icon(
                onPressed: _convert,
                icon: const Icon(Icons.picture_as_pdf),
                label: Text('Convert ${_leafFolders.length} folder(s)'),
                style: ElevatedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 16),
                ),
              ),

            const SizedBox(height: 16),

            // Results
            if (_generatedPdfs.isNotEmpty)
              Expanded(
                child: Card(
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Generated PDFs',
                          style: theme.textTheme.titleMedium,
                        ),
                        const Divider(),
                        Expanded(
                          child: ListView.builder(
                            itemCount: _generatedPdfs.length,
                            itemBuilder: (context, index) {
                              final path = _generatedPdfs[index];
                              return ListTile(
                                dense: true,
                                leading: const Icon(Icons.description),
                                title: Text(p.basename(path)),
                                subtitle: Text(
                                  p.dirname(path),
                                  style: theme.textTheme.bodySmall,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              );
                            },
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
