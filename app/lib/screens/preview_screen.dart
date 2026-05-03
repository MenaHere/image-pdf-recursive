import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;

import '../models/leaf_folder.dart';
import '../models/preview_item.dart';
import '../services/thumbnail_generator.dart';

class PreviewScreen extends StatefulWidget {
  final List<LeafFolder> leafFolders;
  final VoidCallback onBack;
  final VoidCallback onConvert;
  final ValueChanged<List<PreviewItem>> onItemsChanged;

  const PreviewScreen({
    super.key,
    required this.leafFolders,
    required this.onBack,
    required this.onConvert,
    required this.onItemsChanged,
  });

  @override
  State<PreviewScreen> createState() => _PreviewScreenState();
}

class _PreviewScreenState extends State<PreviewScreen> {
  late final List<PreviewItem> _items;
  final _thumbnailCache = <String, Uint8List?>{};

  @override
  void initState() {
    super.initState();
    _items = widget.leafFolders
        .map(
          (f) => PreviewItem(
            folderName: f.name,
            folderPath: f.path,
            images: f.imagePaths
                .map((path) => PreviewImage(path: path))
                .toList(),
          ),
        )
        .toList();
  }

  void _toggleFolder(int index, bool? value) {
    setState(() {
      _items[index].included = value ?? false;
      for (final img in _items[index].images) {
        img.included = _items[index].included;
      }
    });
    widget.onItemsChanged(_items);
  }

  void _toggleImage(int folderIndex, int imageIndex, bool? value) {
    setState(() {
      _items[folderIndex].images[imageIndex].included = value ?? false;
      // Update folder checkbox to indeterminate-like state.
      final allIncluded =
          _items[folderIndex].images.every((i) => i.included);
      final noneIncluded =
          _items[folderIndex].images.every((i) => !i.included);
      if (allIncluded) {
        _items[folderIndex].included = true;
      } else if (noneIncluded) {
        _items[folderIndex].included = false;
      }
      // Partial state: leave as-is visually, but logically it's mixed.
    });
    widget.onItemsChanged(_items);
  }

  void _toggleExpand(int index) {
    setState(() {
      _items[index].expanded = !_items[index].expanded;
    });
  }

  Future<Uint8List?> _loadThumbnail(String path) async {
    if (_thumbnailCache.containsKey(path)) {
      return _thumbnailCache[path];
    }
    final thumb = await ThumbnailGenerator.generate(path, size: 72);
    _thumbnailCache[path] = thumb;
    return thumb;
  }

  int get _totalIncludedImages =>
      _items.fold(0, (sum, item) => sum + item.includedCount);

  int get _totalIncludedFolders =>
      _items.where((item) => item.includedCount > 0).length;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Header
        Row(
          children: [
            IconButton(
              icon: const Icon(Icons.arrow_back),
              tooltip: 'Back',
              onPressed: widget.onBack,
            ),
            const Spacer(),
            Text(
              'Preview',
              style: theme.textTheme.titleMedium
                  ?.copyWith(fontWeight: FontWeight.w600),
            ),
            const Spacer(),
            ElevatedButton.icon(
              onPressed: _totalIncludedImages > 0 ? widget.onConvert : null,
              icon: const Icon(Icons.picture_as_pdf, size: 18),
              label: Text('Convert ($_totalIncludedFolders)'),
              style: ElevatedButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                textStyle: const TextStyle(fontSize: 13),
              ),
            ),
          ],
        ),
        const Divider(),

        // Summary
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
          child: Text(
            '$_totalIncludedFolders folder(s), $_totalIncludedImages image(s) selected',
            style: theme.textTheme.bodySmall,
          ),
        ),

        // Folder list
        Expanded(
          child: ListView.builder(
            itemCount: _items.length,
            itemBuilder: (context, folderIndex) {
              final item = _items[folderIndex];
              return Card(
                margin: const EdgeInsets.symmetric(vertical: 4),
                child: Column(
                  children: [
                    // Folder header
                    InkWell(
                      onTap: () => _toggleExpand(folderIndex),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 6,
                        ),
                        child: Row(
                          children: [
                            Checkbox(
                              value: item.included,
                              tristate: item.includedCount > 0 &&
                                  item.includedCount < item.totalCount,
                              onChanged: (v) => _toggleFolder(folderIndex, v),
                            ),
                            Icon(
                              item.expanded
                                  ? Icons.expand_more
                                  : Icons.chevron_right,
                              size: 18,
                            ),
                            const SizedBox(width: 4),
                            Expanded(
                              child: Text(
                                '${item.folderName}/  '
                                '(${item.includedCount}/${item.totalCount} images)',
                                style: const TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),

                    // Thumbnail grid
                    if (item.expanded)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
                        child: Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: [
                            for (var i = 0; i < item.images.length; i++)
                              _ThumbnailTile(
                                image: item.images[i],
                                onToggle: (v) =>
                                    _toggleImage(folderIndex, i, v),
                                loader: _loadThumbnail,
                              ),
                          ],
                        ),
                      ),
                  ],
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

class _ThumbnailTile extends StatefulWidget {
  final PreviewImage image;
  final ValueChanged<bool?> onToggle;
  final Future<Uint8List?> Function(String) loader;

  const _ThumbnailTile({
    required this.image,
    required this.onToggle,
    required this.loader,
  });

  @override
  State<_ThumbnailTile> createState() => _ThumbnailTileState();
}

class _ThumbnailTileState extends State<_ThumbnailTile> {
  Uint8List? _thumb;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final thumb = await widget.loader(widget.image.path);
    if (mounted) {
      setState(() {
        _thumb = thumb;
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return SizedBox(
      width: 80,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Thumbnail box
          Stack(
            alignment: Alignment.topRight,
            children: [
              Container(
                width: 80,
                height: 80,
                decoration: BoxDecoration(
                  color: theme.colorScheme.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(4),
                  border: widget.image.included
                      ? null
                      : Border.all(
                          color: theme.colorScheme.outlineVariant,
                          width: 1,
                        ),
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: _loading
                      ? const Center(
                          child: SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          ),
                        )
                      : _thumb != null
                          ? Image.memory(
                              _thumb!,
                              fit: BoxFit.cover,
                              width: 80,
                              height: 80,
                            )
                          : const Center(
                              child: Icon(Icons.broken_image, size: 24),
                            ),
                ),
              ),
              // Checkbox overlay
              Container(
                decoration: BoxDecoration(
                  color: theme.colorScheme.surface.withValues(alpha: 0.7),
                  borderRadius: const BorderRadius.only(
                    bottomLeft: Radius.circular(4),
                    topRight: Radius.circular(4),
                  ),
                ),
                child: Checkbox(
                  value: widget.image.included,
                  onChanged: widget.onToggle,
                  materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  visualDensity: VisualDensity.compact,
                ),
              ),
            ],
          ),
          const SizedBox(height: 2),
          // Filename label
          Text(
            p.basename(widget.image.path),
            style: TextStyle(
              fontSize: 9,
              color: widget.image.included
                  ? theme.colorScheme.onSurface
                  : theme.colorScheme.outline,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }
}
