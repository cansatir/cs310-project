import 'package:expense_tracker/providers/appearance_provider.dart';
import 'package:expense_tracker/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

class AppearanceSettings extends StatelessWidget {
  const AppearanceSettings({super.key});

  String _label(ThemeMode mode) {
    if (mode == ThemeMode.light) return 'Light';
    if (mode == ThemeMode.dark) return 'Dark';
    return 'System default';
  }

  @override
  Widget build(BuildContext context) {
    final appearance = context.watch<AppearanceProvider?>();
    if (appearance == null) return const SizedBox.shrink();
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Appearance', style: theme.textTheme.titleLarge),
        const SizedBox(height: AppTheme.mediumSpacing),
        InputDecorator(
          decoration: const InputDecoration(labelText: 'Theme'),
          child: DropdownButtonHideUnderline(
            child: DropdownButton<ThemeMode>(
              value: appearance.mode,
              isExpanded: true,
              items: ThemeMode.values
                  .map(
                    (mode) => DropdownMenuItem(
                      value: mode,
                      child: Text(_label(mode)),
                    ),
                  )
                  .toList(),
              onChanged: appearance.isBusy
                  ? null
                  : (mode) {
                      if (mode != null) appearance.setMode(mode);
                    },
            ),
          ),
        ),
        const SizedBox(height: AppTheme.smallSpacing),
        Text(
          'System default follows your device appearance.',
          style: theme.textTheme.bodySmall,
        ),
        if (appearance.isBusy)
          const LinearProgressIndicator(semanticsLabel: 'Updating appearance'),
        if (appearance.errorMessage != null) ...[
          const SizedBox(height: AppTheme.smallSpacing),
          Semantics(
            liveRegion: true,
            child: Text(
              appearance.errorMessage!,
              style: TextStyle(color: theme.colorScheme.error),
            ),
          ),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: TextButton(
              onPressed: appearance.isBusy ? null : appearance.load,
              child: const Text('Reload appearance'),
            ),
          ),
        ],
      ],
    );
  }
}
