import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;

import '../models/image_group.dart';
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

  // Which folder is currently expanded (-1 = none).
  int _expandedIndex = -1;

  // Right-click multi-selection: set of image path strings.
  final _multiSelected = <String>{};

  @override
  void initState() {
    super.initState();
    debugPrint('[PREVIEW] initState');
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
    debugPrint('[PREVIEW] loaded ${_items.length} folders');
    // Immediately notify parent so _previewItems is never empty.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      widget.onItemsChanged(_items);
      debugPrint('[PREVIEW] initial onItemsChanged called with ${_items.length} folders');
    });
  }

  // ── Folder expand / collapse ──

  void _toggleExpand(int index) {
    debugPrint('[PREVIEW] _toggleExpand folder $index');
    setState(() {
      if (_expandedIndex == index) {
        _items[index].expanded = false;
        _expandedIndex = -1;
      } else {
        if (_expandedIndex != -1) {
          _collapseFolder(_expandedIndex);
        }
        _items[index].expanded = true;
        _expandedIndex = index;
      }
    });
  }

  void _collapseFolder(int index) {
    debugPrint('[PREVIEW] _collapseFolder $index');
    _items[index].expanded = false;
    for (final img in _items[index].images) {
      img.expanded = false;
      if (img.isGroup) img.group!.expanded = false;
    }
    final paths = _items[index]
        .images
        .where((i) => !i.isGroup)
        .map((i) => i.path);
    ThumbnailGenerator.evict(paths);
  }

  // ── Group expand / collapse ──

  void _toggleGroup(int folderIndex, int imageIndex) {
    debugPrint('[PREVIEW] _toggleGroup folder=$folderIndex image=$imageIndex');
    setState(() {
      final group = _items[folderIndex].images[imageIndex].group!;
      group.expanded = !group.expanded;
    });
  }

  // ── Single image thumbnail expand / collapse ──

  void _toggleImageExpanded(int folderIndex, int imageIndex) {
    debugPrint('[PREVIEW] _toggleImageExpanded folder=$folderIndex image=$imageIndex');
    setState(() {
      _items[folderIndex].images[imageIndex].expanded =
          !_items[folderIndex].images[imageIndex].expanded;
    });
  }

  // ── Inclusion toggles ──

  void _toggleFolder(int index, bool? value) {
    debugPrint('[PREVIEW] _toggleFolder $index -> $value');
    setState(() {
      _items[index].included = value ?? false;
      for (final img in _items[index].images) {
        img.included = _items[index].included;
      }
    });
    widget.onItemsChanged(_items);
  }

  void _toggleImage(int folderIndex, int imageIndex, bool? value) {
    debugPrint('[PREVIEW] _toggleImage folder=$folderIndex image=$imageIndex -> $value');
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

  // ── Right-click multi-select ──

  void _onImageRightClick(int folderIndex, int imageIndex) {
    final image = _items[folderIndex].images[imageIndex];
    debugPrint('[PREVIEW] _onImageRightClick folder=$folderIndex image=$imageIndex path=${image.path}');

    // Only allow right-click selection on non-group images.
    if (image.isGroup) {
      debugPrint('[PREVIEW] right-click on group header ignored');
      return;
    }

    setState(() {
      if (_multiSelected.contains(image.path)) {
        _multiSelected.remove(image.path);
        debugPrint('[PREVIEW] deselected ${image.path}');
      } else {
        _multiSelected.add(image.path);
        debugPrint('[PREVIEW] selected ${image.path}, total=${_multiSelected.length}');
      }
    });
  }

  // ── Grouping ──

  Future<void> _showGroupDialog() async {
    debugPrint('[PREVIEW] _showGroupDialog selected=${_multiSelected.length}');
    if (_multiSelected.length < 2) {
      debugPrint('[PREVIEW] not enough images selected, aborting');
      return;
    }

    final direction = await showDialog<ConcatDirection>(
      context: context,
      builder: (context) => _GroupDialog(count: _multiSelected.length),
    );
    debugPrint('[PREVIEW] dialog returned direction=$direction');
    if (direction == null) return;

    await _createGroup(direction);
  }

  Future<void> _createGroup(ConcatDirection direction) async {
    final selectedPaths = _multiSelected.toList();
    debugPrint('[PREVIEW] _createGroup selectedPaths=$selectedPaths direction=$direction');

    if (_expandedIndex == -1) {
      debugPrint('[PREVIEW] ERROR: no folder expanded');
      setState(() => _multiSelected.clear());
      return;
    }

    final folderImages = _items[_expandedIndex].images;
    final allInFolder =
        selectedPaths.every((p) => folderImages.any((i) => i.path == p));
    if (!allInFolder) {
      debugPrint('[PREVIEW] ERROR: not all images in expanded folder');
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

    int insertIndex = 0;
    for (var i = 0; i < folderImages.length; i++) {
      if (folderImages[i].path == selectedPaths.first) {
        insertIndex = i;
        break;
      }
    }
    debugPrint('[PREVIEW] insertIndex=$insertIndex folderLen=${folderImages.length}');

    setState(() {
      folderImages.insert(
        insertIndex + 1,
        PreviewImage(
          path: 'group_${selectedPaths.first}',
          group: ImageGroup(
            imagePaths: selectedPaths,
            direction: direction,
          ),
          included: true,
        ),
      );
      debugPrint('[PREVIEW] inserted group at ${insertIndex + 1}, new len=${folderImages.length}');
      _multiSelected.clear();
    });

    widget.onItemsChanged(_items);
  }

  // ── Drag to sort ──

  void _onReorder(int folderIndex, int oldIndex, int newIndex) {
    debugPrint('[PREVIEW] _onReorder folder=$folderIndex old=$oldIndex new=$newIndex');
    setState(() {
      if (newIndex > oldIndex) newIndex--;
      final imgs = _items[folderIndex].images;
      final item = imgs.removeAt(oldIndex);
      imgs.insert(newIndex, item);
    });
    widget.onItemsChanged(_items);
  }

  int get _totalIncludedImages => _items.fold(
        0,
        (sum, item) => sum + item.includedCount,
      );

  int get _totalIncludedFolders =>
      _items.where((item) => item.includedCount > 0).length;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final showGroupFab = _multiSelected.length >= 2;
    debugPrint('[PREVIEW] build: expanded=$_expandedIndex multiSelected=${_multiSelected.length} showFab=$showGroupFab');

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
                  onPressed: () {
                    debugPrint('[PREVIEW] onBack pressed');
                    widget.onBack();
                  },
                ),
                const Spacer(),
                Text(
                  'Preview',
                  style: theme.textTheme.titleMedium
                      ?.copyWith(fontWeight: FontWeight.w600),
                ),
                const Spacer(),
                ElevatedButton.icon(
                  onPressed: () {
                    debugPrint('[PREVIEW] Convert button pressed, '
                        'includedImages=$_totalIncludedImages folders=$_totalIncludedFolders');
                    if (_totalIncludedImages > 0) {
                      debugPrint('[PREVIEW] calling onConvert');
                      widget.onConvert();
                    } else {
                      debugPrint('[PREVIEW] nothing selected, ignoring');
                    }
                  },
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
                'Tap folder to expand • Right-click filename to select for grouping • '
                'Drag handle (≡) to reorder',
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
                        // Folder header
                        InkWell(
                          onTap: () => _toggleExpand(folderIndex),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 12,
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

                        // Image list (only when folder expanded)
                        if (isExpanded)
                          _FolderImageList(
                            item: item,
                            folderIndex: folderIndex,
                            multiSelected: _multiSelected,
                            onToggleImage: _toggleImage,
                            onImageRightClick: _onImageRightClick,
                            onToggleGroup: _toggleGroup,
                            onToggleImageExpanded: _toggleImageExpanded,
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
                onPressed: () {
                  debugPrint('[PREVIEW] FAB pressed');
                  _showGroupDialog();
                },
                icon: const Icon(Icons.join_inner),
                label: Text('Group ${_multiSelected.length} images'),
              ),
            ),
          ),
      ],
    );
  }
}

// ── Image list inside an expanded folder (with drag-to-sort) ──

class _FolderImageList extends StatelessWidget {
  final PreviewItem item;
  final int folderIndex;
  final Set<String> multiSelected;
  final void Function(int folderIndex, int imageIndex, bool?) onToggleImage;
  final void Function(int folderIndex, int imageIndex) onImageRightClick;
  final void Function(int folderIndex, int imageIndex) onToggleGroup;
  final void Function(int folderIndex, int imageIndex) onToggleImageExpanded;
  final void Function(int folderIndex, int oldIndex, int newIndex) onReorder;

  const _FolderImageList({
    required this.item,
    required this.folderIndex,
    required this.multiSelected,
    required this.onToggleImage,
    required this.onImageRightClick,
    required this.onToggleGroup,
    required this.onToggleImageExpanded,
    required this.onReorder,
  });

  @override
  Widget build(BuildContext context) {
    return ConstrainedBox(
      constraints: const BoxConstraints(maxHeight: 400),
      child: ReorderableListView.builder(
        physics: const ClampingScrollPhysics(),
        shrinkWrap: true,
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
            folderIndex: folderIndex,
            isMultiSelected: multiSelected.contains(image.path),
            onToggle: (v) => onToggleImage(folderIndex, imageIndex, v),
            onRightClick: () => onImageRightClick(folderIndex, imageIndex),
            onToggleGroup: () => onToggleGroup(folderIndex, imageIndex),
            onToggleExpanded: () => onToggleImageExpanded(folderIndex, imageIndex),
            onReorder: () {}, // drag handle triggers reorder via ReorderableListView
          );
        },
      ),
    );
  }
}

// ── Single image row ──

class _ImageRow extends StatelessWidget {
  final PreviewImage image;
  final int imageIndex;
  final int folderIndex;
  final bool isMultiSelected;
  final ValueChanged<bool?> onToggle;
  final VoidCallback onRightClick;
  final VoidCallback onToggleGroup;
  final VoidCallback onToggleExpanded;
  final VoidCallback onReorder;

  const _ImageRow({
    required super.key,
    required this.image,
    required this.imageIndex,
    required this.folderIndex,
    required this.isMultiSelected,
    required this.onToggle,
    required this.onRightClick,
    required this.onToggleGroup,
    required this.onToggleExpanded,
    required this.onReorder,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Container(
      decoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(color: theme.colorScheme.outlineVariant),
        ),
        color: isMultiSelected
            ? theme.colorScheme.primaryContainer.withValues(alpha: 0.3)
            : null,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Main row
          GestureDetector(
            onSecondaryTap: onRightClick,
            child: InkWell(
              onTap: image.isGroup ? onToggleGroup : onToggleExpanded,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
                child: Row(
                  children: [
                    // Drag handle
                    ReorderableDragStartListener(
                      index: imageIndex,
                      child: Padding(
                        padding: const EdgeInsets.only(right: 4),
                        child: Icon(
                          Icons.drag_handle,
                          size: 18,
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                    Checkbox(
                      value: image.included,
                      onChanged: onToggle,
                    ),
                    Icon(
                      image.isGroup
                          ? (image.group!.expanded
                              ? Icons.folder_open
                              : Icons.folder)
                          : (image.expanded
                              ? Icons.image
                              : Icons.image_outlined),
                      size: 20,
                      color: theme.colorScheme.primary,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: GestureDetector(
                        onSecondaryTap: onRightClick,
                        child: Text(
                          image.isGroup
                              ? image.group!.label
                              : p.basename(image.path),
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: image.isGroup
                                ? FontWeight.w600
                                : FontWeight.normal,
                            color: image.included
                                ? theme.colorScheme.onSurface
                                : theme.colorScheme.outline,
                          ),
                        ),
                      ),
                    ),
                    if (image.isGroup)
                      Icon(
                        image.group!.expanded
                            ? Icons.expand_more
                            : Icons.chevron_right,
                        size: 18,
                      )
                    else
                      Icon(
                        image.expanded
                            ? Icons.expand_more
                            : Icons.chevron_right,
                        size: 18,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                  ],
                ),
              ),
            ),
          ),

          // Expanded content
          if (image.isGroup && image.group!.expanded)
            _GroupMemberList(
              group: image.group!,
              onImageRightClick: onRightClick,
            )
          else if (!image.isGroup && image.expanded)
            _LazyThumbnail(path: image.path),
        ],
      ),
    );
  }
}

// ── Group member list ──

class _GroupMemberList extends StatelessWidget {
  final ImageGroup group;
  final VoidCallback onImageRightClick;

  const _GroupMemberList({
    required this.group,
    required this.onImageRightClick,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Container(
      color: theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.3),
      padding: const EdgeInsets.only(left: 48, right: 8, top: 4, bottom: 4),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final path in group.imagePaths)
            GestureDetector(
              onSecondaryTap: onImageRightClick,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Row(
                  children: [
                    const Icon(Icons.image, size: 16),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        p.basename(path),
                        style: const TextStyle(fontSize: 12),
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

// ── Lazy thumbnail ──

class _LazyThumbnail extends StatefulWidget {
  final String path;

  const _LazyThumbnail({required this.path});

  @override
  State<_LazyThumbnail> createState() => _LazyThumbnailState();
}

class _LazyThumbnailState extends State<_LazyThumbnail> {
  Uint8List? _thumb;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final thumb = await ThumbnailGenerator.generate(widget.path);
    if (mounted) {
      setState(() {
        _thumb = thumb;
        _loading = false;
      });
    }
  }

  @override
  void dispose() {
    ThumbnailGenerator.evict([widget.path]);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Container(
      height: 120,
      color: theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.3),
      padding: const EdgeInsets.all(8),
      child: _loading
          ? const Center(
              child: SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            )
          : _thumb != null
              ? ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: Image.memory(
                    _thumb!,
                    fit: BoxFit.contain,
                    height: 120,
                  ),
                )
              : const Center(child: Icon(Icons.broken_image, size: 32)),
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
