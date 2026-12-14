import 'package:flutter/material.dart';

import '../account/request_languages.dart';
import 'request_language_filter.dart';

/// The language request search keeps: the account's request language when it
/// pins one, else the app's own language, as the website follows its
/// interface language.
String requestSearchLanguage(BuildContext context, String? pinned) =>
    pinned ?? Localizations.localeOf(context).languageCode;

/// Says how many request search results are hidden for being in another
/// language, with a button to show or hide them. Shows nothing when none are.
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
    if (count == 0) return const SizedBox.shrink();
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
