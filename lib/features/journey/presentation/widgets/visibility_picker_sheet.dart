import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../data/models/journey_models.dart';

IconData visibilityIcon(MilestoneVisibility v) {
  switch (v) {
    case MilestoneVisibility.public:
      return Icons.public_rounded;
    case MilestoneVisibility.anonymous:
      return Icons.masks_outlined;
    case MilestoneVisibility.private:
      return Icons.lock_outline_rounded;
  }
}

String visibilityLabel(MilestoneVisibility v) {
  switch (v) {
    case MilestoneVisibility.public:
      return 'Public';
    case MilestoneVisibility.anonymous:
      return 'Anonymous';
    case MilestoneVisibility.private:
      return 'Private';
  }
}

String visibilitySubtitle(
  MilestoneVisibility v, {
  bool isJourney = false,
  bool isProMode = false,
}) {
  switch (v) {
    case MilestoneVisibility.public:
      if (isProMode) {
        return 'Visible in Together feed with your verified profile';
      }
      return isJourney
          ? 'This journey & its steps are shared with your name'
          : 'Shared with your name in the Together community';
    case MilestoneVisibility.anonymous:
      return isJourney
          ? 'Shared in Together without showing your identity'
          : 'Shared in Together without showing your identity';
    case MilestoneVisibility.private:
      return isJourney
          ? 'Only visible to you on your private path'
          : 'Only visible to you on your private timeline';
  }
}

Future<MilestoneVisibility?> showVisibilityPickerSheet(
  BuildContext context, {
  required MilestoneVisibility current,
  bool allowAnonymous = true,
  bool isJourney = false,
  bool isProMode = false,
  String? title,
}) {
  final options = allowAnonymous
      ? const [
          MilestoneVisibility.public,
          MilestoneVisibility.anonymous,
          MilestoneVisibility.private,
        ]
      : const [
          MilestoneVisibility.public,
          MilestoneVisibility.private,
        ];

  return showModalBottomSheet<MilestoneVisibility>(
    context: context,
    backgroundColor: Colors.transparent,
    builder: (ctx) {
      final theme = Theme.of(ctx);
      final primary = theme.colorScheme.primary;

      return Container(
        decoration: BoxDecoration(
          color: theme.colorScheme.surface,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
          border: Border(
            top: BorderSide(
              color: theme.dividerColor.withValues(alpha: 0.2),
            ),
          ),
        ),
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
        child: SafeArea(
          top: false,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: theme.dividerColor.withValues(alpha: 0.4),
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
              ),
              const SizedBox(height: 18),
              Text(
                title ?? (isJourney ? 'Journey Visibility' : 'Who can see this?'),
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 14),
              ...options.map((v) {
                final selected = current == v;
                return Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: InkWell(
                    onTap: () {
                      HapticFeedback.selectionClick();
                      Navigator.of(ctx).pop(v);
                    },
                    borderRadius: BorderRadius.circular(18),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 14,
                      ),
                      decoration: BoxDecoration(
                        color: selected
                            ? primary.withValues(alpha: 0.12)
                            : theme.scaffoldBackgroundColor.withValues(
                                alpha: 0.5,
                              ),
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(
                          color: selected
                              ? primary.withValues(alpha: 0.55)
                              : theme.dividerColor.withValues(alpha: 0.18),
                          width: selected ? 1.5 : 1,
                        ),
                      ),
                      child: Row(
                        children: [
                          Container(
                            width: 40,
                            height: 40,
                            decoration: BoxDecoration(
                              color: selected
                                  ? primary.withValues(alpha: 0.18)
                                  : theme.colorScheme.onSurface.withValues(
                                      alpha: 0.06,
                                    ),
                              shape: BoxShape.circle,
                            ),
                            child: Icon(
                              visibilityIcon(v),
                              size: 20,
                              color: selected
                                  ? primary
                                  : theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  visibilityLabel(v),
                                  style: theme.textTheme.titleSmall?.copyWith(
                                    fontWeight: FontWeight.w700,
                                    color: selected
                                        ? primary
                                        : theme.colorScheme.onSurface,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  visibilitySubtitle(
                                    v,
                                    isJourney: isJourney,
                                    isProMode: isProMode,
                                  ),
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: theme.colorScheme.onSurfaceVariant,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          if (selected)
                            Icon(
                              Icons.check_circle_rounded,
                              color: primary,
                              size: 22,
                            ),
                        ],
                      ),
                    ),
                  ),
                );
              }),
            ],
          ),
        ),
      );
    },
  );
}
