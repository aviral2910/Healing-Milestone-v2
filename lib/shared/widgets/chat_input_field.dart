import 'package:flutter/material.dart';
import 'package:healing_milestones/core/theme/app_theme.dart';

class ChatInputField extends StatelessWidget {
  final TextEditingController controller;
  final FocusNode? focusNode;
  final String hintText;
  final bool isLoading;
  final bool hasText;
  final VoidCallback onSend;
  final Widget? leadingIcon;
  final Widget? trailingIcon;

  const ChatInputField({
    super.key,
    required this.controller,
    required this.onSend,
    this.focusNode,
    this.hintText = 'Message...',
    this.isLoading = false,
    this.hasText = false,
    this.leadingIcon,
    this.trailingIcon,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final bool canSend = hasText && !isLoading;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 3),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(26),
        border: Border.all(
          color: (focusNode?.hasFocus ?? false)
              ? theme.colorScheme.primary.withValues(alpha: 0.45)
              : theme.colorScheme.onSurface.withValues(
                  alpha: isDark ? 0.12 : 0.10,
                ),
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          if (leadingIcon != null) leadingIcon!,
          Expanded(
            child: TextField(
              controller: controller,
              focusNode: focusNode,
              style: theme.textTheme.bodyMedium?.copyWith(
                fontSize: 15,
                height: 1.35,
              ),
              minLines: 1,
              maxLines: 5,
              textInputAction: TextInputAction.send,
              onSubmitted: (_) {
                if (canSend) onSend();
              },
              decoration: InputDecoration(
                hintText: hintText,
                hintStyle: theme.textTheme.bodyMedium?.copyWith(
                  fontSize: 15,
                  color: theme.colorScheme.onSurfaceVariant.withValues(
                    alpha: 0.65,
                  ),
                ),
                border: InputBorder.none,
                isDense: true,
                contentPadding: EdgeInsets.fromLTRB(
                  leadingIcon != null ? 4 : 14,
                  11,
                  8,
                  11,
                ),
              ),
              textCapitalization: TextCapitalization.sentences,
            ),
          ),
          if (isLoading)
            Padding(
              padding: const EdgeInsets.all(10.0),
              child: SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: theme.colorScheme.primary,
                ),
              ),
            )
          else if (hasText || trailingIcon == null)
            Padding(
              padding: const EdgeInsets.only(right: 3, bottom: 2),
              child: Material(
                color: Colors.transparent,
                child: InkWell(
                  onTap: canSend ? onSend : null,
                  borderRadius: BorderRadius.circular(20),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 180),
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: canSend
                          ? AppTheme.primaryGradient(context)
                          : null,
                      color: canSend
                          ? null
                          : theme.colorScheme.onSurface.withValues(
                              alpha: isDark ? 0.08 : 0.07,
                            ),
                    ),
                    child: Icon(
                      Icons.arrow_upward_rounded,
                      size: 20,
                      color: canSend
                          ? theme.colorScheme.onPrimary
                          : theme.colorScheme.onSurfaceVariant.withValues(
                              alpha: 0.45,
                            ),
                    ),
                  ),
                ),
              ),
            )
          else ...[
            trailingIcon!,
            const SizedBox(width: 2),
          ],
        ],
      ),
    );
  }
}
