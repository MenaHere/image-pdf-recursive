
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;

import '../models/image_group.dart';
import '../models/leaf_folder.dart';
import '../models/preview_item.dart';
import '../services/image_concatenator.dart';
import '../services/settings_service.dart';
import '../services/thumbnail_generator.dart';

/// Height of one image row in the reorderable list.
const _kRowHeight = 100.0;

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

  // Which folder is currently expanded (-1 = none).
  int _expandedIndex = -1;

  // Multi-selection state (Ctrl+click): set of image path strings.
  final _multiSelected = <String>{};

  // Viewport padding: how many extra rows to build above/below the viewport.
  int _viewportPadding = 5;

  @override
  void initState() {
    super.initState();
    _loadSettings();
    _items = widget.leafFolders
        .map(
          (f) => PreviewItem(
            folderName: f.name,
            folderPath: f.path,
            images: f.imagePaths
                .map((path) => PreviewImage(path: path))
                .toList(),
            expanded: false,
          ),
        )
        .toList();
  }

  Future<void> _loadSettings() async {
    final value = await SettingsService.getViewportPadding();
    setState(() => _viewportPadding = value);
  }

  // ── Folder expand / collapse ──

  void _toggleExpand(int index) {
    setState(() {
      // Collapse previously expanded folder and free its thumbnails.
      if (_expandedIndex != -1 && _expandedIndex != index) {
        _items[_expandedIndex].expanded = false;
        _evictThumbnails(_expandedIndex);
      }

      // Toggle the tapped folder.
      if (_expandedIndex == index) {
        _items[index].expanded = false;
        _evictThumbnails(index);
        _expandedIndex = -1;
      } else {
        _items[index].expanded = true;
        _expandedIndex = index;
      }
    });
  }

  void _evictThumbnails(int folderIndex) {
    final paths = _items[folderIndex]
        .images
        .where((i) => !i.isGroup)
        .map((i) => i.path);
    ThumbnailGenerator.evict(paths);
    for (final img in _items[folderIndex].images) {
      if (!img.isGroup) img.thumbnail = null;
    }
  }

  // ── Inclusion toggles ──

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
      _updateFolderCheckbox(folderIndex);
    });
    widget.onItemsChanged(_items);
  }

  void _updateFolderCheckbox(int folderIndex) {
    final imgs = _items[folderIndex].images;
    final allOn = imgs.every((i) => i.included);
    final allOff = imgs.every((i) => !i.included);
    if (allOn) {
      _items[folderIndex].included = true;
    } else if (allOff) {
      _items[folderIndex].included = false;
    }
  }

  // ── Multi-select (Ctrl+click) ──

  bool get _ctrlPressed {
    final keys = HardwareKeyboard.instance.logicalKeysPressed;
    return keys.contains(LogicalKeyboardKey.controlLeft) ||
        keys.contains(LogicalKeyboardKey.controlRight);
  }

  void _onImageTap(int folderIndex, int imageIndex) {
    final image = _items[folderIndex].images[imageIndex];

    if (_ctrlPressed) {
      setState(() {
        if (_multiSelected.contains(image.path)) {
          _multiSelected.remove(image.path);
        } else {
          _multiSelected.add(image.path);
        }
      });
    } else {
      setState(() {
        _multiSelected.clear();
        image.included = !image.included;
        _updateFolderCheckbox(folderIndex);
      });
      widget.onItemsChanged(_items);
    }
  }

  // ── Grouping ──

  Future<void> _showGroupDialog() async {
    if (_multiSelected.length < 2) return;

    final direction = await showDialog<ConcatDirection>(
      context: context,
      builder: (context) => _GroupDialog(count: _multiSelected.length),
    );
    if (direction == null) return;

    await _createGroup(direction);
  }

  Future<void> _createGroup(ConcatDirection direction) async {
    final selectedPaths = _multiSelected.toList();
    debugPrint('[GROUP] selectedPaths=$selectedPaths direction=$direction');

    // All selected images must belong to the currently expanded folder.
    if (_expandedIndex == -1) {
      debugPrint('[GROUP] ERROR: no folder expanded');
      setState(() => _multiSelected.clear());
      return;
    }

    final folderImages = _items[_expandedIndex].images;
    final allInFolder =
        selectedPaths.every((p) => folderImages.any((i) => i.path == p));
    if (!allInFolder) {
      debugPrint('[GROUP] ERROR: not all images in expanded folder');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Can only group images within the same folder.'),
          ),
        );
      }
      setState(() => _multiSelected.clear());
      return;
    }

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => const Center(child: CircularProgressIndicator()),
    );

    Uint8List? concatenated;
    Uint8List? thumb;
    try {
      concatenated = await ImageConcatenator.concatenate(
        selectedPaths,
        direction,
      );
      debugPrint('[GROUP] concatenated=${concatenated?.length ?? 0} bytes');

      if (concatenated != null) {
        thumb = await ImageConcatenator.thumbnail(concatenated, size: 160);
        debugPrint('[GROUP] thumb=${thumb?.length ?? 0} bytes');
      }
    } catch (e, st) {
      debugPrint('[GROUP] EXCEPTION during concat/thumb: $e');
      debugPrint('$st');
    }

    if (mounted) Navigator.of(context).pop();

    if (concatenated == null) {
      debugPrint('[GROUP] concatenated was null, aborting');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Failed to group images.')),
        );
      }
      setState(() => _multiSelected.clear());
      return;
    }

    // Find insertion index (first selected image position).
    int insertIndex = 0;
    for (var i = 0; i < folderImages.length; i++) {
      if (folderImages[i].path == selectedPaths.first) {
        insertIndex = i;
        break;
      }
    }
    debugPrint('[GROUP] insertIndex=$insertIndex folderLen=${folderImages.length}');

    setState(() {
      // Insert the combined group image AFTER the first selected image,
      // keeping all original images intact.
      final newIndex = insertIndex + 1;
      folderImages.insert(
        newIndex > folderImages.length ? folderImages.length : newIndex,
        PreviewImage(
          path: 'group_${selectedPaths.first}',
          group: ImageGroup(
            imagePaths: selectedPaths,
            direction: direction,
            concatenatedBytes: concatenated,
          ),
          thumbnail: thumb,
          included: true,
        ),
      );
      debugPrint('[GROUP] inserted at $newIndex, new len=${folderImages.length}');
      _multiSelected.clear();
    });

    widget.onItemsChanged(_items);
  }

  // ── Drag-to-sort ──

  void _onReorder(int folderIndex, int oldIndex, int newIndex) {
    setState(() {
      if (newIndex > oldIndex) newIndex--;
      final imgs = _items[folderIndex].images;
      final item = imgs.removeAt(oldIndex);
      imgs.insert(newIndex, item);
    });
    widget.onItemsChanged(_items);
  }

  // ── Stats ──

  int get _totalIncludedImages => _items.fold(
        0,
        (sum, item) => sum + item.includedCount,
      );

  int get _totalIncludedFolders =>
      _items.where((item) => item.includedCount > 0).length;

  // ── Build ──

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final showGroupFab = _multiSelected.length >= 2;

    return Stack(
      children: [
        Column(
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
                  onPressed:
                      _totalIncludedImages > 0 ? widget.onConvert : null,
                  icon: const Icon(Icons.picture_as_pdf, size: 18),
                  label: Text('Convert ($_totalIncludedFolders)'),
                  style: ElevatedButton.styleFrom(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    textStyle: const TextStyle(fontSize: 13),
                  ),
                ),
              ],
            ),
            const Divider(),

            // Summary
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
              child: Text(
                '$_totalIncludedFolders folder(s), '
                '$_totalIncludedImages image(s) selected',
                style: theme.textTheme.bodySmall,
              ),
            ),

            // Hint
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: Text(
                'Tap bar to expand • Ctrl+click image to multi-select • '
                'Drag handle to reorder',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                  fontStyle: FontStyle.italic,
                ),
              ),
            ),

            // Folder accordion list
            Expanded(
              child: ListView.builder(
                itemCount: _items.length,
                itemBuilder: (context, folderIndex) {
                  final item = _items[folderIndex];
                  final isExpanded = folderIndex == _expandedIndex;

                  return Card(
                    margin: const EdgeInsets.symmetric(vertical: 4),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        // Folder header (always visible)
                        InkWell(
                          onTap: () => _toggleExpand(folderIndex),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 10,
                            ),
                            child: Row(
                              children: [
                                Checkbox(
                                  value: item.included,
                                  tristate: item.includedCount > 0 &&
                                      item.includedCount < item.totalCount,
                                  onChanged: (v) =>
                                      _toggleFolder(folderIndex, v),
                                ),
                                Icon(
                                  isExpanded
                                      ? Icons.expand_more
                                      : Icons.chevron_right,
                                  size: 20,
                                ),
                                const SizedBox(width: 6),
                                Expanded(
                                  child: Text(
                                    '${item.folderName}/  '
                                    '(${item.includedCount}/${item.totalCount})',
                                    style: const TextStyle(
                                      fontSize: 14,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),

                        // Image list (only when expanded)
                        if (isExpanded)
                          _ImageList(
                            item: item,
                            folderIndex: folderIndex,
                            multiSelected: _multiSelected,
                            viewportPadding: _viewportPadding,
                            onToggleImage: _toggleImage,
                            onImageTap: _onImageTap,
                            onReorder: _onReorder,
                          ),
                      ],
                    ),
                  );
                },
              ),
            ),
          ],
        ),

        // Floating group button
        if (showGroupFab)
          Positioned(
            bottom: 16,
            left: 0,
            right: 0,
            child: Center(
              child: FloatingActionButton.extended(
                onPressed: _showGroupDialog,
                icon: const Icon(Icons.join_inner),
                label: Text('Group ${_multiSelected.length} images'),
              ),
            ),
          ),
      ],
    );
  }
}

// ── Image list (ReorderableListView inside a height-capped box) ──

class _ImageList extends StatelessWidget {
  final PreviewItem item;
  final int folderIndex;
  final Set<String> multiSelected;
  final int viewportPadding;
  final void Function(int folderIndex, int imageIndex, bool?) onToggleImage;
  final void Function(int folderIndex, int imageIndex) onImageTap;
  final void Function(int folderIndex, int oldIndex, int newIndex) onReorder;

  const _ImageList({
    required this.item,
    required this.folderIndex,
    required this.multiSelected,
    required this.viewportPadding,
    required this.onToggleImage,
    required this.onImageTap,
    required this.onReorder,
  });

  @override
  Widget build(BuildContext context) {
    final cacheExtent = viewportPadding * _kRowHeight;

    // Cap the list height so it scrolls internally when there are many images.
    return ConstrainedBox(
      constraints: const BoxConstraints(maxHeight: 320),
      child: ReorderableListView.builder(
        physics: const ClampingScrollPhysics(),
        cacheExtent: cacheExtent,
        buildDefaultDragHandles: false,
        itemCount: item.images.length,
        onReorder: (oldIndex, newIndex) =>
            onReorder(folderIndex, oldIndex, newIndex),
        itemBuilder: (context, imageIndex) {
          final image = item.images[imageIndex];
          return _ImageRow(
            key: ValueKey(image.isGroup ? 'group_${image.path}' : image.path),
            image: image,
            imageIndex: imageIndex,
            isMultiSelected: multiSelected.contains(image.path),
            onToggle: (v) => onToggleImage(folderIndex, imageIndex, v),
            onTap: () => onImageTap(folderIndex, imageIndex),
          );
        },
      ),
    );
  }
}

// ── Single image row in the reorderable list ──

class _ImageRow extends StatefulWidget {
  final PreviewImage image;
  final int imageIndex;
  final bool isMultiSelected;
  final ValueChanged<bool?> onToggle;
  final VoidCallback onTap;

  const _ImageRow({
    required super.key,
    required this.image,
    required this.imageIndex,
    required this.isMultiSelected,
    required this.onToggle,
    required this.onTap,
  });

  @override
  State<_ImageRow> createState() => _ImageRowState();
}

class _ImageRowState extends State<_ImageRow> {
  Uint8List? _thumb;
  bool _loading = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (_loading) return;
    setState(() => _loading = true);

    Uint8List? thumb;
    if (widget.image.isGroup && widget.image.thumbnail != null) {
      thumb = widget.image.thumbnail;
    } else {
      thumb = await ThumbnailGenerator.generate(widget.image.path);
    }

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
    final image = widget.image;

    return Container(
      height: _kRowHeight,
      decoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(color: theme.colorScheme.outlineVariant),
        ),
        color: widget.isMultiSelected
            ? theme.colorScheme.primaryContainer.withValues(alpha: 0.4)
            : null,
      ),
      child: Row(
        children: [
          // Inclusion checkbox
          Checkbox(
            value: image.included,
            onChanged: widget.onToggle,
          ),

          // Thumbnail (tappable for multi-select)
          GestureDetector(
            onTap: widget.onTap,
            child: Container(
              width: 88,
              height: 88,
              margin: const EdgeInsets.all(4),
              decoration: BoxDecoration(
                color: theme.colorScheme.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(4),
                border: widget.isMultiSelected
                    ? Border.all(color: theme.colorScheme.primary, width: 2)
                    : null,
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: _buildThumbnail(theme),
              ),
            ),
          ),

          const SizedBox(width: 8),

          // Label
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  image.isGroup
                      ? image.group!.label
                      : p.basename(image.path),
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight:
                        image.isGroup ? FontWeight.w600 : FontWeight.normal,
                    color: image.included
                        ? theme.colorScheme.onSurface
                        : theme.colorScheme.outline,
                  ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                if (image.isGroup)
                  Text(
                    '${image.group!.imagePaths.length} images combined',
                    style: theme.textTheme.bodySmall,
                  ),
              ],
            ),
          ),

          // Drag handle
          ReorderableDragStartListener(
            index: widget.imageIndex,
            child: Padding(
              padding: const EdgeInsets.all(8),
              child: Icon(
                Icons.drag_handle,
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildThumbnail(ThemeData theme) {
    if (_loading) {
      return const Center(
        child: SizedBox(
          width: 20,
          height: 20,
          child: CircularProgressIndicator(strokeWidth: 2),
        ),
      );
    }
    if (_thumb != null) {
      return Image.memory(_thumb!, fit: BoxFit.cover);
    }
    return const Center(
      child: Icon(Icons.broken_image, size: 28),
    );
  }
}

// ── Group direction dialog ──

class _GroupDialog extends StatelessWidget {
  final int count;

  const _GroupDialog({required this.count});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return AlertDialog(
      title: Text('Group $count Images'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'How should these images be combined?',
            style: theme.textTheme.bodyMedium,
          ),
          const SizedBox(height: 16),
          OutlinedButton.icon(
            onPressed: () =>
                Navigator.of(context).pop(ConcatDirection.horizontal),
            icon: const Icon(Icons.horizontal_distribute),
            label: const Text('Horizontal (default)'),
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: () =>
                Navigator.of(context).pop(ConcatDirection.vertical),
            icon: const Icon(Icons.vertical_distribute),
            label: const Text('Vertical'),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
      ],
    );
  }
}
