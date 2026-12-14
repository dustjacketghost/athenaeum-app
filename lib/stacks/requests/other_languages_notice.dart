import 'package:flutter/material.dart';

import '../account/request_languages.dart';
import 'request_language_filter.dart';

/// Says how many request search results are hidden for being in another
/// language, with a button to show or hide them.
class OtherLanguagesNotice extends StatelessWidget {
  final int count;
  final String language;
  final bool showing;
  final VoidCallback onToggle;

  const OtherLanguagesNotice({
    super.key,
    required this.count,
    required this.language,
    required this.showing,
    required this.onToggle,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final results = count == 1 ? '1 result' : '$count results';
    final name = requestLanguageName(statedLanguageCode(language) ?? language);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(children: [
        Expanded(
          child: Text(
            showing ? 'Including $results not in $name.' : '$results not in $name hidden.',
            style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant),
          ),
        ),
        TextButton(onPressed: onToggle, child: Text(showing ? 'Hide' : 'Show')),
      ]),
    );
  }
}
