import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../data/models/period_cycle_models.dart';

class DailyLogBottomSheet extends StatefulWidget {
  final DateTime date;
  final PeriodDailyLogRecord? existingLog;
  final Future<void> Function({
    required String flowIntensity,
    required List<String> symptoms,
    String? mood,
    String? notes,
  })
  onSave;
  final Future<void> Function()? onClear;

  const DailyLogBottomSheet({
    super.key,
    required this.date,
    this.existingLog,
    required this.onSave,
    this.onClear,
  });

  static Future<void> show(
    BuildContext context, {
    required DateTime date,
    PeriodDailyLogRecord? existingLog,
    required Future<void> Function({
      required String flowIntensity,
      required List<String> symptoms,
      String? mood,
      String? notes,
    })
    onSave,
    Future<void> Function()? onClear,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => DailyLogBottomSheet(
        date: date,
        existingLog: existingLog,
        onSave: onSave,
        onClear: onClear,
      ),
    );
  }

  @override
  State<DailyLogBottomSheet> createState() => _DailyLogBottomSheetState();
}

class _DailyLogBottomSheetState extends State<DailyLogBottomSheet> {
  Color _accent(BuildContext context) => Theme.of(context).colorScheme.primary;
  Color _onAccent(BuildContext context) =>
      Theme.of(context).colorScheme.onPrimary;

  static const Map<String, String> _flowEmoji = {
    'none': '○',
    'spotting': '·',
    'light': '💧',
    'medium': '💧💧',
    'heavy': '💧💧💧',
  };

  static const Map<String, String> _moodEmoji = {
    'calm': '😌',
    'happy': '😊',
    'tired': '😴',
    'irritable': '😤',
    'anxious': '😰',
    'low': '😔',
  };

  late String _flow;
  late Set<String> _symptoms;
  String? _mood;
  late TextEditingController _notesCtrl;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _flow = widget.existingLog?.flowIntensity ?? 'none';
    _symptoms = Set<String>.from(widget.existingLog?.symptoms ?? const []);
    _mood = widget.existingLog?.mood;
    _notesCtrl = TextEditingController(text: widget.existingLog?.notes ?? '');
  }

  @override
  void dispose() {
    _notesCtrl.dispose();
    super.dispose();
  }

  Future<void> _handleSave() async {
    setState(() => _saving = true);
    try {
      await widget.onSave(
        flowIntensity: _flow,
        symptoms: _symptoms.toList(),
        mood: _mood,
        notes: _notesCtrl.text.trim().isEmpty ? null : _notesCtrl.text.trim(),
      );
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not save log: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _handleClear() async {
    if (widget.onClear == null) return;
    setState(() => _saving = true);
    try {
      await widget.onClear!();
      if (mounted) Navigator.pop(context);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final accent = _accent(context);
    final onAccent = _onAccent(context);
    final dateLabel = DateFormat('EEE, MMM d, yyyy').format(widget.date);

    return Material(
      color: theme.colorScheme.surface,
      borderRadius: const BorderRadius.vertical(top: Radius.circular(32)),
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          20,
          14,
          20,
          MediaQuery.of(context).viewInsets.bottom + 24,
        ),
        child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: theme.colorScheme.onSurfaceVariant.withValues(
                    alpha: 0.35,
                  ),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: accent.withValues(alpha: 0.14),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    Icons.water_drop_rounded,
                    color: accent,
                    size: 20,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Daily Check-In',
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      Text(
                        dateLabel,
                        style: TextStyle(
                          color: theme.colorScheme.onSurfaceVariant,
                          fontSize: 13,
                        ),
                      ),
                    ],
                  ),
                ),
                if (widget.existingLog != null && widget.onClear != null)
                  TextButton(
                    onPressed: _saving ? null : _handleClear,
                    child: Text(
                      'Clear',
                      style: TextStyle(color: theme.colorScheme.error),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 20),

            Text(
              'Flow Intensity',
              style: theme.textTheme.labelLarge?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: PeriodCycleConstants.flowOptions.map((opt) {
                final id = opt['id']!;
                final selected = _flow == id;
                final emoji = _flowEmoji[id] ?? '';
                return ChoiceChip(
                  label: Text('$emoji ${opt['label']!}'),
                  selected: selected,
                  showCheckmark: false,
                  selectedColor: accent.withValues(alpha: 0.22),
                  side: BorderSide(
                    color: selected
                        ? accent
                        : theme.colorScheme.onSurface.withValues(alpha: 0.12),
                  ),
                  labelStyle: TextStyle(
                    color: selected ? accent : theme.colorScheme.onSurface,
                    fontWeight: selected ? FontWeight.bold : FontWeight.w500,
                  ),
                  onSelected: (_) => setState(() => _flow = id),
                );
              }).toList(),
            ),
            const SizedBox(height: 20),

            Text(
              'How are you feeling? (Mood)',
              style: theme.textTheme.labelLarge?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: PeriodCycleConstants.moodOptions.map((opt) {
                final id = opt['id']!;
                final selected = _mood == id;
                final emoji = _moodEmoji[id] ?? '';
                return ChoiceChip(
                  label: Text('$emoji ${opt['label']!}'),
                  selected: selected,
                  showCheckmark: false,
                  selectedColor: accent.withValues(alpha: 0.2),
                  side: BorderSide(
                    color: selected
                        ? accent
                        : theme.colorScheme.onSurface.withValues(alpha: 0.12),
                  ),
                  labelStyle: TextStyle(
                    color: selected ? accent : theme.colorScheme.onSurface,
                    fontWeight: selected ? FontWeight.bold : FontWeight.w500,
                  ),
                  onSelected: (val) => setState(() => _mood = val ? id : null),
                );
              }).toList(),
            ),
            const SizedBox(height: 20),

            Text(
              'Symptoms',
              style: theme.textTheme.labelLarge?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: PeriodCycleConstants.symptomOptions.map((opt) {
                final id = opt['id']!;
                final selected = _symptoms.contains(id);
                return FilterChip(
                  label: Text(opt['label']!),
                  selected: selected,
                  selectedColor: accent.withValues(alpha: 0.18),
                  checkmarkColor: accent,
                  side: BorderSide(
                    color: selected
                        ? accent
                        : theme.colorScheme.onSurface.withValues(alpha: 0.12),
                  ),
                  labelStyle: TextStyle(
                    color: selected ? accent : theme.colorScheme.onSurface,
                    fontWeight: selected ? FontWeight.w700 : FontWeight.normal,
                  ),
                  onSelected: (val) {
                    setState(() {
                      if (val) {
                        _symptoms.add(id);
                      } else {
                        _symptoms.remove(id);
                      }
                    });
                  },
                );
              }).toList(),
            ),
            const SizedBox(height: 20),

            TextField(
              controller: _notesCtrl,
              maxLines: 2,
              maxLength: 500,
              decoration: InputDecoration(
                labelText: 'Personal Notes (optional)',
                hintText: 'Anything you want to remember for today...',
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
            ),
            const SizedBox(height: 16),

            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: _saving ? null : _handleSave,
                style: ElevatedButton.styleFrom(
                  backgroundColor: accent,
                  foregroundColor: onAccent,
                  elevation: 0,
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(30),
                  ),
                ),
                child: _saving
                    ? SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: onAccent,
                        ),
                      )
                    : const Text(
                        'Save Check-In',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 15,
                        ),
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
