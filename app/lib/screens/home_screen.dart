import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;

import '../models/leaf_folder.dart';
import '../models/preview_item.dart';
import '../models/sort_option.dart';
import '../services/folder_scanner.dart';
import '../services/pdf_converter.dart';
import 'preview_screen.dart';
import 'settings_screen.dart';

enum _Screen { home, preview, results }

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  _Screen _currentScreen = _Screen.home;

  String? _selectedPath;
  bool _isScanning = false;
  bool _isConverting = false;
  List<LeafFolder> _leafFolders = [];
  List<PreviewItem> _previewItems = [];
  List<String> _generatedPdfs = [];
  String _status = '';
  String? _error;
  SortConfig _sortConfig = const SortConfig();

  // Progress state
  int _progressCurrent = 0;
  int _progressTotal = 0;
  String _progressFile = '';

  Future<void> _pickFolder() async {
    setState(() {
      _error = null;
      _leafFolders = [];
      _previewItems = [];
      _generatedPdfs = [];
      _status = '';
      _currentScreen = _Screen.home;
    });

    final result = await FilePicker.getDirectoryPath();
    if (result == null) return;

    setState(() {
      _selectedPath = result;
      _isScanning = true;
      _status = 'Scanning folders…';
    });

    try {
      final folders = await FolderScanner.scan(result, sort: _sortConfig);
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

  void _goToPreview() {
    if (_leafFolders.isEmpty) return;
    setState(() {
      _currentScreen = _Screen.preview;
      _error = null;
    });
  }

  Future<void> _convert() async {
    debugPrint('[HOME] _convert called');
    if (_selectedPath == null || _previewItems.isEmpty) {
      debugPrint('[HOME] _convert early return: path=$_selectedPath items=${_previewItems.length}');
      return;
    }

    final itemsWithIncluded = _previewItems
        .where((item) => item.images.any((i) => i.included))
        .toList();
    debugPrint('[HOME] itemsWithIncluded=${itemsWithIncluded.length}');

    if (itemsWithIncluded.isEmpty) {
      debugPrint('[HOME] no images selected');
      setState(() => _error = 'No images selected for conversion.');
      return;
    }

    // Show progress dialog
    debugPrint('[HOME] showing progress dialog');
    if (mounted) {
      showDialog(
        context: context,
        barrierDismissible: false,
        builder: (dialogContext) => StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              title: const Text('Generating PDFs'),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  LinearProgressIndicator(
                    value: _progressTotal > 0
                        ? _progressCurrent / _progressTotal
                        : null,
                  ),
                  const SizedBox(height: 12),
                  Text(
                    '$_progressCurrent / $_progressTotal',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    _progressFile,
                    style: Theme.of(context).textTheme.bodySmall,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            );
          },
        ),
      );
    }

    setState(() {
      _isConverting = true;
      _generatedPdfs = [];
      _error = null;
      _status = 'Starting conversion…';
      _progressCurrent = 0;
      _progressTotal = 0;
      _progressFile = '';
    });

    try {
      final pdfs = await PdfConverter.convertAll(
        itemsWithIncluded,
        _selectedPath!,
        onProgress: (current, total, fileName) {
          debugPrint('[HOME] progress $current/$total file=$fileName');
          setState(() {
            _progressCurrent = current;
            _progressTotal = total;
            _progressFile = fileName;
            _status = 'Processing $current / $total';
          });
        },
      );

      debugPrint('[HOME] conversion done, ${pdfs.length} pdfs');

      // Dismiss progress dialog
      if (mounted) {
        Navigator.of(context).pop();
      }

      setState(() {
        _generatedPdfs = pdfs;
        _isConverting = false;
        _currentScreen = _Screen.results;
        _status = 'Done! Created ${pdfs.length} PDF(s).';
      });
    } catch (e, st) {
      debugPrint('[HOME] conversion FAILED: $e');
      debugPrint('$st');

      // Dismiss progress dialog
      if (mounted) {
        Navigator.of(context).pop();
      }

      setState(() {
        _isConverting = false;
        _error = 'Conversion failed: $e';
      });
    }
  }

  void _onSortChanged(SortConfig newConfig) {
    setState(() => _sortConfig = newConfig);
    if (_selectedPath != null && !_isScanning && !_isConverting) {
      _reScan();
    }
  }

  Future<void> _reScan() async {
    if (_selectedPath == null) return;
    setState(() {
      _isScanning = true;
      _status = 'Rescanning…';
      _currentScreen = _Screen.home;
    });
    try {
      final folders = await FolderScanner.scan(_selectedPath!, sort: _sortConfig);
      setState(() {
        _leafFolders = folders;
        _isScanning = false;
        _status = 'Found ${folders.length} folder(s) with images.';
      });
    } catch (e) {
      setState(() {
        _isScanning = false;
        _error = 'Rescan failed: $e';
      });
    }
  }

  void _reset() {
    setState(() {
      _currentScreen = _Screen.home;
      _selectedPath = null;
      _leafFolders = [];
      _previewItems = [];
      _generatedPdfs = [];
      _status = '';
      _error = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Icon(Icons.picture_as_pdf, color: theme.colorScheme.primary),
                  const SizedBox(width: 8),
                  Text(
                    'Image to PDF',
                    style: theme.textTheme.titleLarge
                        ?.copyWith(fontWeight: FontWeight.w600),
                  ),
                  const Spacer(),
                  IconButton(
                    icon: const Icon(Icons.settings),
                    tooltip: 'Settings',
                    onPressed: () {
                      Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) => const SettingsScreen(),
                        ),
                      );
                    },
                  ),
                ],
              ),
              const Divider(),
              Expanded(
                child: _buildScreen(theme),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildScreen(ThemeData theme) {
    switch (_currentScreen) {
      case _Screen.home:
        return _buildHomeScreen(theme);
      case _Screen.preview:
        return PreviewScreen(
          leafFolders: _leafFolders,
          onBack: () => setState(() => _currentScreen = _Screen.home),
          onConvert: _convert,
          onItemsChanged: (items) => _previewItems = items,
        );
      case _Screen.results:
        return _buildResultsScreen(theme);
    }
  }

  Widget _buildHomeScreen(ThemeData theme) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ElevatedButton.icon(
          onPressed: _isScanning || _isConverting ? null : _pickFolder,
          icon: const Icon(Icons.folder_open),
          label: const Text('Select Folder'),
          style: ElevatedButton.styleFrom(
            padding: const EdgeInsets.symmetric(vertical: 12),
          ),
        ),
        const SizedBox(height: 8),
        if (_selectedPath != null)
          Text(
            'Selected: $_selectedPath',
            style: theme.textTheme.bodySmall,
            overflow: TextOverflow.ellipsis,
          ),
        const SizedBox(height: 12),
        if (_leafFolders.isNotEmpty || _selectedPath != null)
          _SortBar(
            config: _sortConfig,
            onChanged: _onSortChanged,
            enabled: !_isScanning && !_isConverting,
          ),
        const SizedBox(height: 12),

        // Progress bar during conversion
        if (_isConverting && _progressTotal > 0)
          _ProgressBar(
            current: _progressCurrent,
            total: _progressTotal,
            fileName: _progressFile,
          )
        else if (_isScanning || _isConverting)
          Column(
            children: [
              LinearProgressIndicator(
                backgroundColor: theme.colorScheme.surfaceContainerHighest,
              ),
              const SizedBox(height: 6),
              Text(_status, style: theme.textTheme.bodySmall),
            ],
          )
        else if (_status.isNotEmpty)
          Text(_status, style: theme.textTheme.bodyMedium),

        const SizedBox(height: 12),
        if (_error != null)
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: theme.colorScheme.errorContainer,
              borderRadius: BorderRadius.circular(6),
            ),
            child: Text(
              _error!,
              style: TextStyle(
                color: theme.colorScheme.onErrorContainer,
                fontSize: 12,
              ),
            ),
          ),
        const SizedBox(height: 12),
        if (_leafFolders.isNotEmpty && !_isConverting)
          ElevatedButton.icon(
            onPressed: _goToPreview,
            icon: const Icon(Icons.preview),
            label: Text('Preview & Convert (${_leafFolders.length})'),
            style: ElevatedButton.styleFrom(
              padding: const EdgeInsets.symmetric(vertical: 12),
            ),
          ),
      ],
    );
  }

  Widget _buildResultsScreen(ThemeData theme) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            IconButton(
              icon: const Icon(Icons.arrow_back),
              tooltip: 'New Session',
              onPressed: _reset,
            ),
            const Spacer(),
            Text(
              'Results',
              style: theme.textTheme.titleMedium
                  ?.copyWith(fontWeight: FontWeight.w600),
            ),
            const Spacer(),
            const SizedBox(width: 48),
          ],
        ),
        const Divider(),
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Text(
            'Created ${_generatedPdfs.length} PDF(s)',
            style: theme.textTheme.bodyMedium,
          ),
        ),
        const SizedBox(height: 8),
        Expanded(
          child: Card(
            child: Padding(
              padding: const EdgeInsets.all(10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Generated PDFs', style: theme.textTheme.titleSmall),
                  const Divider(),
                  Expanded(
                    child: ListView.builder(
                      itemCount: _generatedPdfs.length,
                      itemBuilder: (context, index) {
                        final path = _generatedPdfs[index];
                        return ListTile(
                          dense: true,
                          leading: const Icon(Icons.description, size: 20),
                          title: Text(
                            p.basename(path),
                            style: const TextStyle(fontSize: 13),
                          ),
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
        const SizedBox(height: 8),
        if (_selectedPath != null)
          Text(
            'Saved to: ${p.join(_selectedPath!, 'pdfs')}',
            style: theme.textTheme.bodySmall,
            overflow: TextOverflow.ellipsis,
          ),
      ],
    );
  }
}

// ── Progress bar widget ──

class _ProgressBar extends StatelessWidget {
  final int current;
  final int total;
  final String fileName;

  const _ProgressBar({
    required this.current,
    required this.total,
    required this.fileName,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final progress = current / total;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Generating PDFs…',
              style: theme.textTheme.bodyMedium
                  ?.copyWith(fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 8),
            LinearProgressIndicator(
              value: progress,
              backgroundColor: theme.colorScheme.surfaceContainerHighest,
            ),
            const SizedBox(height: 6),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  '$current / $total',
                  style: theme.textTheme.bodySmall,
                ),
                Expanded(
                  child: Text(
                    fileName,
                    style: theme.textTheme.bodySmall,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.end,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

// ── Sort bar (unchanged) ──

class _SortBar extends StatelessWidget {
  final SortConfig config;
  final ValueChanged<SortConfig> onChanged;
  final bool enabled;

  const _SortBar({
    required this.config,
    required this.onChanged,
    required this.enabled,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.5),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Row(
        children: [
          Text('Sort:', style: theme.textTheme.bodySmall),
          const SizedBox(width: 8),
          _SortChip(
            label: 'Name',
            selected: config.by == SortBy.name,
            onTap: enabled
                ? () => onChanged(config.copyWith(by: SortBy.name))
                : null,
          ),
          _SortChip(
            label: 'Time',
            selected: config.by == SortBy.time,
            onTap: enabled
                ? () => onChanged(config.copyWith(by: SortBy.time))
                : null,
          ),
          const SizedBox(width: 8),
          const VerticalDivider(width: 1),
          const SizedBox(width: 8),
          IconButton(
            icon: Icon(
              config.order == SortOrder.ascending
                  ? Icons.arrow_upward
                  : Icons.arrow_downward,
              size: 18,
            ),
            tooltip: config.order == SortOrder.ascending
                ? 'Ascending'
                : 'Descending',
            onPressed: enabled
                ? () => onChanged(
                      config.copyWith(
                        order: config.order == SortOrder.ascending
                            ? SortOrder.descending
                            : SortOrder.ascending,
                      ),
                    )
                : null,
          ),
          const Spacer(),
          Text(
            config.label,
            style: theme.textTheme.bodySmall
                ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
          ),
        ],
      ),
    );
  }
}

class _SortChip extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback? onTap;

  const _SortChip({
    required this.label,
    required this.selected,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(right: 4),
      child: Material(
        color: selected
            ? theme.colorScheme.primaryContainer
            : Colors.transparent,
        borderRadius: BorderRadius.circular(4),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(4),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            child: Text(
              label,
              style: TextStyle(
                fontSize: 12,
                color: selected
                    ? theme.colorScheme.onPrimaryContainer
                    : theme.colorScheme.onSurface,
                fontWeight: selected ? FontWeight.w600 : FontWeight.normal,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
