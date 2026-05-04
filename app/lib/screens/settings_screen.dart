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
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final value = await SettingsService.getMaxConcurrent();
    setState(() {
      _maxConcurrent = value;
      _loading = false;
    });
  }

  Future<void> _save(int value) async {
    await SettingsService.setMaxConcurrent(value);
    ThumbnailGenerator.setMaxConcurrent(value);
    setState(() => _maxConcurrent = value);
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

                        // Max concurrent slider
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
                        const SizedBox(height: 8),
                        Slider(
                          value: _maxConcurrent.toDouble(),
                          min: 1,
                          max: 10,
                          divisions: 9,
                          label: _maxConcurrent.toString(),
                          onChanged: (v) => _save(v.round()),
                        ),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              '1  (slower, less RAM)',
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                            Text(
                              '10  (faster, more RAM)',
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'Current: $_maxConcurrent',
                          style: theme.textTheme.bodySmall?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
