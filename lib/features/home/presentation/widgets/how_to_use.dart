import 'package:flutter/material.dart';

import '../../../../core/theme/app_spacing.dart';

/// Home's way back to the guide, under its rows.
///
/// Quieter than they are, and with no chevron: a row leads to a page, and
/// this opens a sheet over the one the reader is on. Its own widget, so the
/// rows stay the flows home offers and nothing else.
class HowToUse extends StatelessWidget {
  const HowToUse({required this.onPressed, super.key});

  /// What the entry says.
  static const String label = 'How to use';

  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return TextButton(
      onPressed: onPressed,
      style: TextButton.styleFrom(
        // As wide as the rows over it, and a tap target's height.
        minimumSize: const Size.fromHeight(48),
        padding: const EdgeInsets.symmetric(vertical: AppSpacing.md),
        foregroundColor: theme.colorScheme.onSurfaceVariant,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.md),
        ),
      ),
      child: const Text(label, textAlign: TextAlign.center),
    );
  }
}
