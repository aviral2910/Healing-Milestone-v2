import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:healing_milestones/core/providers/audio_player_provider.dart';
import 'package:healing_milestones/core/models/story_model.dart';
import 'package:healing_milestones/core/router/app_router.dart';
import 'package:healing_milestones/shared/widgets/audio_visualizer.dart';

class ExpandedTTSBar extends ConsumerWidget {
  final StoryModel story;
  const ExpandedTTSBar({super.key, required this.story});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final audioState = ref.watch(audioPlayerProvider);
    final audioNotifier = ref.read(audioPlayerProvider.notifier);

    final isThisStoryActive = audioState.currentStory?.storyId == story.storyId;
    final isPlaying = isThisStoryActive && audioState.isPlaying;
    final progress = isThisStoryActive ? audioState.progress : 0.0;


    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        // Top Section: Label & Menus
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
          child: Row(
            children: [
              Icon(
                Icons.headphones_rounded,
                size: 20,
                color: theme.colorScheme.primary,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'AUDIO STORY',
                  style: TextStyle(
                    color: theme.colorScheme.primary,
                    fontWeight: FontWeight.w800,
                    fontSize: 11,
                    letterSpacing: 1.5,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              // Speed Picker (uses rootNavigatorKey so it works safely from MaterialApp.builder)
              InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: () {
                  final navCtx = rootNavigatorKey.currentContext;
                  if (navCtx == null) return;
                  showModalBottomSheet<void>(
                    context: navCtx,
                    backgroundColor: theme.colorScheme.surface,
                    shape: const RoundedRectangleBorder(
                      borderRadius: BorderRadius.vertical(
                        top: Radius.circular(24),
                      ),
                    ),
                    builder: (sheetCtx) => SafeArea(
                      top: false,
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Center(
                              child: Container(
                                width: 36,
                                height: 4,
                                margin: const EdgeInsets.only(bottom: 14),
                                decoration: BoxDecoration(
                                  color: theme.colorScheme.onSurface.withValues(
                                    alpha: 0.2,
                                  ),
                                  borderRadius: BorderRadius.circular(2),
                                ),
                              ),
                            ),
                            Text(
                              'Playback Speed',
                              style: theme.textTheme.titleMedium?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 12),
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: [0.5, 0.75, 1.0, 1.25, 1.5, 2.0].map((
                                speed,
                              ) {
                                final isCurrent =
                                    audioState.playbackSpeed == speed;
                                return ChoiceChip(
                                  label: Text('${speed}x'),
                                  selected: isCurrent,
                                  onSelected: (_) async {
                                    Navigator.of(sheetCtx).pop();
                                    await audioNotifier.changeSpeed(speed);
                                  },
                                );
                              }).toList(),
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                },
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.surface,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: theme.colorScheme.primary.withValues(alpha: 0.2)),
                  ),
                  child: Row(
                    children: [
                      Icon(Icons.speed_rounded, size: 14, color: theme.colorScheme.primary),
                      const SizedBox(width: 4),
                      Text(
                        '${audioState.playbackSpeed}x',
                        style: TextStyle(color: theme.colorScheme.primary, fontWeight: FontWeight.bold, fontSize: 12),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 8),
              // Voice Picker (uses rootNavigatorKey so it works safely from MaterialApp.builder)
              if (audioState.availableVoices.isNotEmpty)
                InkWell(
                  borderRadius: BorderRadius.circular(12),
                  onTap: () {
                    final navCtx = rootNavigatorKey.currentContext;
                    if (navCtx == null) return;
                    showModalBottomSheet<void>(
                      context: navCtx,
                      backgroundColor: theme.colorScheme.surface,
                      shape: const RoundedRectangleBorder(
                        borderRadius: BorderRadius.vertical(
                          top: Radius.circular(24),
                        ),
                      ),
                      builder: (sheetCtx) => SafeArea(
                        top: false,
                        child: ConstrainedBox(
                          constraints: BoxConstraints(
                            maxHeight:
                                MediaQuery.sizeOf(sheetCtx).height * 0.55,
                          ),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Padding(
                                padding: const EdgeInsets.fromLTRB(
                                  20,
                                  14,
                                  20,
                                  8,
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Center(
                                      child: Container(
                                        width: 36,
                                        height: 4,
                                        margin: const EdgeInsets.only(
                                          bottom: 14,
                                        ),
                                        decoration: BoxDecoration(
                                          color: theme.colorScheme.onSurface
                                              .withValues(alpha: 0.2),
                                          borderRadius: BorderRadius.circular(
                                            2,
                                          ),
                                        ),
                                      ),
                                    ),
                                    Text(
                                      'Narrator Voice',
                                      style: theme.textTheme.titleMedium
                                          ?.copyWith(
                                            fontWeight: FontWeight.w700,
                                          ),
                                    ),
                                  ],
                                ),
                              ),
                              Flexible(
                                child: ListView.builder(
                                  shrinkWrap: true,
                                  itemCount: audioState.availableVoices.length,
                                  itemBuilder: (_, idx) {
                                    final voice =
                                        audioState.availableVoices[idx];
                                    return ListTile(
                                      leading: Icon(
                                        Icons.record_voice_over_rounded,
                                        color: theme.colorScheme.primary,
                                        size: 20,
                                      ),
                                      title: Text(
                                        voice['displayName'] ??
                                            voice['name'] ??
                                            'Unknown Voice',
                                        style: TextStyle(
                                          color: theme.colorScheme.onSurface,
                                        ),
                                      ),
                                      onTap: () async {
                                        Navigator.of(sheetCtx).pop();
                                        await audioNotifier.changeVoice(voice);
                                      },
                                    );
                                  },
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    decoration: BoxDecoration(
                      color: theme.colorScheme.surface,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: theme.colorScheme.primary.withValues(alpha: 0.2)),
                    ),
                    child: Row(
                      children: [
                        Icon(Icons.record_voice_over_rounded, size: 14, color: theme.colorScheme.primary),
                        const SizedBox(width: 4),
                        Icon(Icons.arrow_drop_down, size: 14, color: theme.colorScheme.primary),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
        // Divider
        Divider(height: 1, color: theme.colorScheme.primary.withValues(alpha: 0.1)),
        // Bottom Section: Play Button, Visualizer, Slider
        Padding(
          padding: const EdgeInsets.all(16.0),
          child: Row(
            children: [
              // Giant Play Button
              GestureDetector(
                onTap: () async {
                  audioNotifier.togglePlayPause(story);
                },
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 300),
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(
                    color: isPlaying ? theme.colorScheme.surface : theme.colorScheme.primary,
                    shape: BoxShape.circle,
                    border: isPlaying ? Border.all(color: theme.colorScheme.primary, width: 2) : null,
                  ),
                  child: Center(
                    child: Padding(
                      padding: EdgeInsets.only(left: isPlaying ? 0 : 2.0),
                      child: Icon(
                        isPlaying ? Icons.pause_rounded : Icons.play_arrow_rounded,
                        color: isPlaying ? theme.colorScheme.primary : theme.colorScheme.onPrimary,
                        size: 28,
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 16),
              // Visualizer and Slider Stack
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    AudioVisualizer(
                      isPlaying: isPlaying,
                      color: theme.colorScheme.primary,
                      barCount: 24,
                    ),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        Expanded(
                          child: SliderTheme(
                            data: SliderTheme.of(context).copyWith(
                              trackHeight: 2,
                              thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6),
                              overlayShape: const RoundSliderOverlayShape(overlayRadius: 12),
                              activeTrackColor: theme.colorScheme.primary,
                              inactiveTrackColor: theme.colorScheme.primary.withValues(alpha: 0.1),
                              thumbColor: theme.colorScheme.primary,
                            ),
                            child: Slider(
                              value: progress.isNaN ? 0.0 : progress.clamp(0.0, 1.0),
                              onChanged: isThisStoryActive ? (val) {
                                audioNotifier.cancelTimer();
                                audioNotifier.updateProgress(val);
                              } : null,
                              onChangeEnd: isThisStoryActive ? (val) {
                                if (isPlaying) { audioNotifier.startPlaybackFrom(val); }
                              } : null,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          '${((progress.isNaN ? 0.0 : progress.clamp(0.0, 1.0)) * 100).toInt()}%',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                            color: theme.colorScheme.primary,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
