import 'package:flutter/material.dart';

import '../../l10n/app_localizations.dart';

/// The small app name over each page's title on phones. Absorb showed its
/// own name there until Absorb 1.15.1 Beta 7; the Athenaeum keeps the line.
class StacksBrandLine extends StatelessWidget {
  const StacksBrandLine({super.key});

  static TextStyle? styleOf(BuildContext context) =>
      Theme.of(context).textTheme.labelSmall?.copyWith(
            color: Theme.of(context).colorScheme.onSurfaceVariant,
            letterSpacing: 4,
            fontWeight: FontWeight.w300,
          );

  @override
  Widget build(BuildContext context) => Text(
        AppLocalizations.of(context)!.appTitle,
        maxLines: 1,
        softWrap: false,
        overflow: TextOverflow.fade,
        style: styleOf(context),
      );
}
