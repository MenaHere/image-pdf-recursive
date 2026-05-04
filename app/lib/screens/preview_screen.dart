
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;

import '../models/image_group.dart';
import '../models/leaf_folder.dart';
import '../models/preview_item.dart';
import '../services/image_concatenator.dart';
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
  // Multi-selection state: set of image path strings.
  final _multiSelected = <String>{};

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

  bool get _isCtrlPressed {
    final keys = HardwareKeyboard.instance.logicalKeysPressed;
    return keys.contains(LogicalKeyboardKey.controlLeft) ||
        keys.contains(LogicalKeyboardKey.controlRight);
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
      final allIncluded =
          _items[folderIndex].images.every((i) => i.included);
      final noneIncluded =
          _items[folderIndex].images.every((i) => !i.included);
      if (allIncluded) {
        _items[folderIndex].included = true;
      } else if (noneIncluded) {
        _items[folderIndex].included = false;
      }
    });
    widget.onItemsChanged(_items);
  }

  void _toggleExpand(int index) {
    setState(() {
      _items[index].expanded = !_items[index].expanded;
    });
  }

  void _onImageTap(int folderIndex, int imageIndex) {
    final image = _items[folderIndex].images[imageIndex];

    if (_isCtrlPressed) {
      // Ctrl+click: toggle multi-selection.
      setState(() {
        if (_multiSelected.contains(image.path)) {
          _multiSelected.remove(image.path);
        } else {
          _multiSelected.add(image.path);
        }
      });
    } else {
      // Normal click: clear multi-selection and toggle checkbox.
      setState(() {
        _multiSelected.clear();
        image.included = !image.included;
        // Update folder checkbox state.
        final allIncluded =
            _items[folderIndex].images.every((i) => i.included);
        final noneIncluded =
            _items[folderIndex].images.every((i) => !i.included);
        if (allIncluded) {
          _items[folderIndex].included = true;
        } else if (noneIncluded) {
          _items[folderIndex].included = false;
        }
      });
      widget.onItemsChanged(_items);
    }
  }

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
    // Collect selected images in selection order (LinkedHashSet preserves insertion).
    final selectedPaths = _multiSelected.toList();

    // Find which folder contains the first selected image.
    int? targetFolderIndex;
    final imagesToRemove = <PreviewImage>[];

    for (var fIdx = 0; fIdx < _items.length; fIdx++) {
      for (final img in _items[fIdx].images) {
        if (_multiSelected.contains(img.path)) {
          targetFolderIndex ??= fIdx;
          if (fIdx == targetFolderIndex) {
            imagesToRemove.add(img);
          }
        }
      }
    }

    if (targetFolderIndex == null || imagesToRemove.length < 2) {
      setState(() => _multiSelected.clear());
      return;
    }

    // Show loading indicator.
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => const Center(child: CircularProgressIndicator()),
    );

    // Concatenate images.
    final concatenated = await ImageConcatenator.concatenate(
      selectedPaths,
      direction,
    );

    if (mounted) Navigator.of(context).pop(); // dismiss loading

    if (concatenated == null) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Failed to group images.')),
        );
      }
      setState(() => _multiSelected.clear());
      return;
    }

    // Generate thumbnail.
    final thumb = await ImageConcatenator.thumbnail(concatenated, size: 72);

    // Find insertion index (position of first selected image in the folder).
    final folderImages = _items[targetFolderIndex].images;
    int insertIndex = 0;
    for (var i = 0; i < folderImages.length; i++) {
      if (folderImages[i].path == selectedPaths.first) {
        insertIndex = i;
        break;
      }
    }

    // Remove selected images and insert the group.
    setState(() {
      folderImages.removeWhere((img) => _multiSelected.contains(img.path));
      final group = ImageGroup(
        imagePaths: selectedPaths,
        direction: direction,
        concatenatedBytes: concatenated,
      );
      folderImages.insert(
        insertIndex,
        PreviewImage(
          path: selectedPaths.first,
          group: group,
          thumbnail: thumb,
          included: true,
        ),
      );
      _multiSelected.clear();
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
    final showGroupButton = _multiSelected.length >= 2;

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
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
              child: Text(
                '$_totalIncludedFolders folder(s), $_totalIncludedImages image(s) selected',
                style: theme.textTheme.bodySmall,
              ),
            ),

            // Hint text
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: Text(
                'Ctrl+click to multi-select images for grouping',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                  fontStyle: FontStyle.italic,
                ),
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
                                  onChanged: (v) =>
                                      _toggleFolder(folderIndex, v),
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

                        // Thumbnail grid (lazy-built to avoid
                        // instantiating hundreds of widgets at once).
                        if (item.expanded)
                          Padding(
                            padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
                            child: GridView.builder(
                              shrinkWrap: true,
                              physics: const NeverScrollableScrollPhysics(),
                              gridDelegate:
                                  const SliverGridDelegateWithMaxCrossAxisExtent(
                                maxCrossAxisExtent: 86,
                                mainAxisSpacing: 6,
                                crossAxisSpacing: 6,
                                childAspectRatio: 0.85,
                              ),
                              itemCount: item.images.length,
                              itemBuilder: (context, i) {
                                return _ThumbnailTile(
                                  image: item.images[i],
                                  isMultiSelected: _multiSelected
                                      .contains(item.images[i].path),
                                  onToggle: (v) =>
                                      _toggleImage(folderIndex, i, v),
                                  onTap: () =>
                                      _onImageTap(folderIndex, i),
                                );
                              },
                            ),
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
        if (showGroupButton)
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

class _ThumbnailTile extends StatefulWidget {
  final PreviewImage image;
  final bool isMultiSelected;
  final ValueChanged<bool?> onToggle;
  final VoidCallback onTap;

  const _ThumbnailTile({
    required this.image,
    required this.isMultiSelected,
    required this.onToggle,
    required this.onTap,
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
    Uint8List? thumb;
    if (widget.image.isGroup && widget.image.thumbnail != null) {
      thumb = widget.image.thumbnail;
    } else {
      thumb = await ThumbnailGenerator.generate(widget.image.path, size: 72);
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

    return SizedBox(
      width: 80,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Thumbnail box
          GestureDetector(
            onTap: widget.onTap,
            child: Container(
              width: 80,
              height: 80,
              decoration: BoxDecoration(
                color: theme.colorScheme.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(4),
                border: Border.all(
                  color: widget.isMultiSelected
                      ? theme.colorScheme.primary
                      : (widget.image.included
                          ? Colors.transparent
                          : theme.colorScheme.outlineVariant),
                  width: widget.isMultiSelected ? 3 : 1,
                ),
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    _loading
                        ? const Center(
                            child: SizedBox(
                              width: 20,
                              height: 20,
                              child:
                                  CircularProgressIndicator(strokeWidth: 2),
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

                    // Group badge
                    if (widget.image.isGroup)
                      Positioned(
                        top: 2,
                        left: 2,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 4,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: theme.colorScheme.primary
                                .withValues(alpha: 0.9),
                            borderRadius: BorderRadius.circular(3),
                          ),
                          child: Text(
                            'G${widget.image.group!.imagePaths.length}',
                            style: TextStyle(
                              fontSize: 9,
                              color: theme.colorScheme.onPrimary,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ),

                    // Checkbox overlay
                    Positioned(
                      top: 0,
                      right: 0,
                      child: Container(
                        decoration: BoxDecoration(
                          color: theme.colorScheme.surface
                              .withValues(alpha: 0.7),
                          borderRadius: const BorderRadius.only(
                            bottomLeft: Radius.circular(4),
                          ),
                        ),
                        child: Checkbox(
                          value: widget.image.included,
                          onChanged: widget.onToggle,
                          materialTapTargetSize:
                              MaterialTapTargetSize.shrinkWrap,
                          visualDensity: VisualDensity.compact,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 2),
          // Filename / group label
          Text(
            widget.image.isGroup
                ? widget.image.group!.label
                : p.basename(widget.image.path),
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

/// Dialog for choosing the group concat direction.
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
