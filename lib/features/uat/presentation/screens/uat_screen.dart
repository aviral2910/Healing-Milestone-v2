import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../main.dart';
import '../../../journey/presentation/widgets/gratitude_tree.dart';

class UatScreen extends ConsumerWidget {
  const UatScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final primary = theme.colorScheme.primary;
    final isUatMode = ref.watch(uatModeProvider);
    final isDevicePreview = ref.watch(devicePreviewProvider);
    final uatScore = ref.watch(uatGratitudeScoreProvider);
    final uatHydration = ref.watch(uatTreeHydrationProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'UAT Menu',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        backgroundColor: theme.scaffoldBackgroundColor,
        elevation: 0,
      ),
      body: ListView(
        padding: const EdgeInsets.all(16.0),
        children: [
          Text(
            'Developer Tools',
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.bold,
              color: primary,
            ),
          ),
          const SizedBox(height: 16),
          SwitchListTile(
            title: const Text('Enable UAT Features'),
            subtitle: const Text(
              'Enables dummy data creation, tree stage & drying tester, and developer bypasses.',
            ),
            value: isUatMode,
            activeThumbColor: primary,
            onChanged: (value) {
              ref.read(uatModeProvider.notifier).state = value;
              if (!value) {
                ref.read(uatGratitudeScoreProvider.notifier).state = null;
                ref.read(uatTreeHydrationProvider.notifier).state = null;
              }
            },
          ),
          Divider(color: theme.dividerColor),
          SwitchListTile(
            title: const Text('Enable Device Preview'),
            subtitle: const Text(
              'Simulate the app on different device sizes.',
            ),
            value: isDevicePreview,
            activeThumbColor: primary,
            onChanged: (value) {
              ref.read(devicePreviewProvider.notifier).state = value;
            },
          ),
          if (isUatMode) ...[
            Divider(color: theme.dividerColor),
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Gratitude Tree Override',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: primary,
                  ),
                ),
                if (uatScore != null || uatHydration != null)
                  TextButton(
                    onPressed: () {
                      ref.read(uatGratitudeScoreProvider.notifier).state = null;
                      ref.read(uatTreeHydrationProvider.notifier).state = null;
                    },
                    child: const Text('Reset to Live'),
                  ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              'Pick a growth stage or hydration state below (also available live under the tree on My Path).',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: GratitudeTreeStage.values.map((stage) {
                final isSelected =
                    uatScore != null &&
                    GratitudeTreeStage.fromScore(uatScore) == stage;
                return ChoiceChip(
                  label: Text('${stage.label} (${stage.sampleScore})'),
                  selected: isSelected,
                  onSelected: (_) {
                    ref.read(uatGratitudeScoreProvider.notifier).state =
                        stage.sampleScore;
                  },
                );
              }).toList(),
            ),
            const SizedBox(height: 14),
            Text(
              'Hydration State',
              style: theme.textTheme.labelLarge?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: TreeHydration.values.map((h) {
                final isSelected = uatHydration == h.name;
                return ChoiceChip(
                  label: Text(h.label),
                  selected: isSelected,
                  onSelected: (_) {
                    ref.read(uatTreeHydrationProvider.notifier).state = h.name;
                  },
                );
              }).toList(),
            ),
          ],
        ],
      ),
    );
  }
}
