import 'package:flutter/material.dart';

import '../services/settings_service.dart';
import '../services/thumbnail_generator.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  int _maxConcurrent = 4;
  int _viewportPadding = 5;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final concurrent = await SettingsService.getMaxConcurrent();
    final padding = await SettingsService.getViewportPadding();
    setState(() {
      _maxConcurrent = concurrent;
      _viewportPadding = padding;
      _loading = false;
    });
  }

  Future<void> _saveConcurrent(int value) async {
    await SettingsService.setMaxConcurrent(value);
    ThumbnailGenerator.setMaxConcurrent(value);
    setState(() => _maxConcurrent = value);
  }

  Future<void> _savePadding(int value) async {
    await SettingsService.setViewportPadding(value);
    setState(() => _viewportPadding = value);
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
              // Header
              Row(
                children: [
                  IconButton(
                    icon: const Icon(Icons.arrow_back),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                  const Spacer(),
                  Text(
                    'Settings',
                    style: theme.textTheme.titleLarge
                        ?.copyWith(fontWeight: FontWeight.w600),
                  ),
                  const Spacer(),
                  const SizedBox(width: 48),
                ],
              ),
              const Divider(),

              if (_loading)
                const Center(child: CircularProgressIndicator())
              else
                Expanded(
                  child: ListView(
                    children: [
                      Card(
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Performance',
                                style: theme.textTheme.titleSmall,
                              ),
                              const SizedBox(height: 16),

                              // Max concurrent
                              Row(
                                children: [
                                  const Icon(Icons.memory, size: 20),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      'Max concurrent thumbnail loads',
                                      style: theme.textTheme.bodyMedium,
                                    ),
                                  ),
                                ],
                              ),
                              Slider(
                                value: _maxConcurrent.toDouble(),
                                min: 1,
                                max: 10,
                                divisions: 9,
                                label: _maxConcurrent.toString(),
                                onChanged: (v) =>
                                    _saveConcurrent(v.round()),
                              ),
                              Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  Text('1  (slower, less RAM)',
                                      style: theme.textTheme.bodySmall),
                                  Text('10  (faster, more RAM)',
                                      style: theme.textTheme.bodySmall),
                                ],
                              ),
                              Text(
                                'Current: $_maxConcurrent',
                                style: theme.textTheme.bodySmall?.copyWith(
                                  fontWeight: FontWeight.w600,
                                ),
                              ),

                              const Divider(height: 32),

                              // Viewport padding
                              Row(
                                children: [
                                  const Icon(Icons.visibility, size: 20),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      'Viewport preload padding (rows)',
                                      style: theme.textTheme.bodyMedium,
                                    ),
                                  ),
                                ],
                              ),
                              Slider(
                                value: _viewportPadding.toDouble(),
                                min: 0,
                                max: 15,
                                divisions: 15,
                                label: _viewportPadding.toString(),
                                onChanged: (v) =>
                                    _savePadding(v.round()),
                              ),
                              Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  Text('0  (minimal RAM)',
                                      style: theme.textTheme.bodySmall),
                                  Text('15  (smoother scroll)',
                                      style: theme.textTheme.bodySmall),
                                ],
                              ),
                              Text(
                                'Current: $_viewportPadding rows',
                                style: theme.textTheme.bodySmall?.copyWith(
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              const SizedBox(height: 8),
                              Text(
                                'How many extra rows of thumbnails to load '
                                'above and below the visible area.',
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: theme.colorScheme.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),

                      const SizedBox(height: 16),

                      // TODO card
                      Card(
                        color: theme.colorScheme.surfaceContainerHighest,
                        child: const Padding(
                          padding: EdgeInsets.all(16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Icon(Icons.construction, size: 18),
                                  SizedBox(width: 8),
                                  Text(
                                    'Coming soon',
                                    style: TextStyle(
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ],
                              ),
                              SizedBox(height: 8),
                              Text('• Drag images across different PDFs'),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
