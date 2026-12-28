import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../services/book_requests.dart';
import '../../widgets/overlay_toast.dart';
import '../account/request_languages.dart';
import '../brand/title_font.dart';
import '../releases/release_store_badges.dart';
import 'request_language_filter.dart';
import 'request_sources.dart';

/// Athenaeum: shows which ISBNs a request search result's sources gave, as the
/// website's Book Requests search does with its ISBN chip and sources table.

/// One source's view of a search result.
class RequestIsbnSource {
  final String provider;
  final String title;

  /// A valid ISBN-13, converted from an ISBN-10 when needed, or null.
  final String? isbn;
  final String year;
  final String language;

  /// The book's page on the source's site, or null when it has none.
  final String? url;

  const RequestIsbnSource({
    required this.provider,
    required this.title,
    required this.isbn,
    required this.year,
    required this.language,
    this.url,
  });
}

List<RequestIsbnSource> requestIsbnSources(BookRequestWork work) => [
      for (final r in work.records)
        RequestIsbnSource(
          provider: r.provider,
          title: r.title,
          isbn: canonicalRequestIsbn(r.isbn10, r.isbn13),
          year: r.year,
          language: r.language,
          url: requestSourceUrl(r),
        ),
    ];

/// The distinct ISBNs, the one a request sends first.
List<String> requestIsbns(BookRequestWork work) {
  final seen = <String>{};
  final sent = work.isbn;
  if (sent != null) seen.add(sent);
  for (final s in requestIsbnSources(work)) {
    if (s.isbn != null) seen.add(s.isbn!);
  }
  return seen.toList();
}

/// The chip's words, the same as the website's.
String requestIsbnSummary(BookRequestWork work) {
  final isbns = requestIsbns(work);
  if (isbns.isEmpty) return 'No ISBN';
  if (isbns.length > 1) return '${isbns.length} ISBNs';
  final agreeing = {for (final s in requestIsbnSources(work)) if (s.isbn == isbns.first) s.provider}.length;
  return agreeing > 1 ? 'ISBN confirmed' : '1 ISBN';
}

String requestIsbnLanguage(String stated) {
  if (stated.trim().isEmpty) return '';
  final code = statedLanguageCode(stated);
  return code == null ? stated.trim() : requestLanguageName(code);
}

/// The ISBN chip on a search result; tapping it lists every source's ISBN.
class RequestIsbnChip extends StatelessWidget {
  final BookRequestWork work;
  final String Function(String provider) providerLabel;

  const RequestIsbnChip({super.key, required this.work, required this.providerLabel});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(6),
        onTap: () => showRequestIsbnSheet(context, work, providerLabel),
        child: Container(
          padding: const EdgeInsets.only(left: 7, right: 4, top: 2, bottom: 2),
          decoration: BoxDecoration(
            border: Border.all(color: cs.outlineVariant),
            borderRadius: BorderRadius.circular(6),
          ),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Text(
              requestIsbnSummary(work),
              style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: cs.onSurface),
            ),
            Icon(Icons.expand_more_rounded, size: 14, color: cs.onSurfaceVariant),
          ]),
        ),
      ),
    );
  }
}

Future<void> showRequestIsbnSheet(
  BuildContext context,
  BookRequestWork work,
  String Function(String provider) providerLabel,
) {
  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (_) => RequestIsbnSheet(work: work, providerLabel: providerLabel),
  );
}

/// Every source of a search result with its ISBN, year and language. The
/// ISBN a request sends is ticked. Tapping a source opens its book page, and
/// tapping an ISBN copies it.
class RequestIsbnSheet extends StatelessWidget {
  final BookRequestWork work;
  final String Function(String provider) providerLabel;
  final void Function(String url) onOpen;

  const RequestIsbnSheet({super.key, required this.work, required this.providerLabel, this.onOpen = openStorePage});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final sent = work.isbn;
    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.7),
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          children: [
            Text(work.title, style: tt.sectionTitle, maxLines: 2, overflow: TextOverflow.ellipsis),
            const SizedBox(height: 2),
            Text(requestIsbnSummary(work), style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
            const SizedBox(height: 8),
            for (final s in requestIsbnSources(work)) _sourceRow(context, s, sent),
          ],
        ),
      ),
    );
  }

  Widget _sourceRow(BuildContext context, RequestIsbnSource s, String? sent) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final details = [
      if (s.year.isNotEmpty) s.year,
      if (requestIsbnLanguage(s.language).isNotEmpty) requestIsbnLanguage(s.language),
    ].join(' · ');
    final isbn = s.isbn;
    final used = isbn != null && isbn == sent;
    final url = s.url;
    final label = providerLabel(s.provider);
    final source = Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      if (url == null)
        Text(label, style: tt.labelLarge)
      else
        Row(mainAxisSize: MainAxisSize.min, children: [
          Flexible(child: Text(label, style: tt.labelLarge?.copyWith(color: cs.primary))),
          const SizedBox(width: 5),
          Icon(Icons.open_in_new_rounded, size: 14, color: cs.primary),
        ]),
      if (s.title.isNotEmpty && s.title != work.title)
        Text(s.title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
      if (details.isNotEmpty) Text(details, style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
    ]);
    return InkWell(
      borderRadius: BorderRadius.circular(8),
      onTap: isbn == null ? null : () => _copy(context, isbn),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4),
        child: Row(children: [
          Expanded(
            child: Semantics(
              link: url != null,
              hint: url == null ? null : 'Opens the book page',
              child: InkWell(
                borderRadius: BorderRadius.circular(8),
                onTap: url == null ? null : () => onOpen(url),
                child: Padding(padding: const EdgeInsets.symmetric(vertical: 8), child: source),
              ),
            ),
          ),
          const SizedBox(width: 12),
          if (used) ...[
            Tooltip(
              message: 'Sent with the request',
              child: Icon(Icons.check_rounded, size: 16, color: cs.primary),
            ),
            const SizedBox(width: 4),
          ],
          Flexible(
            child: Text(
              isbn ?? 'No ISBN',
              textAlign: TextAlign.end,
              style: tt.bodyMedium?.copyWith(
                fontFeatures: const [FontFeature.tabularFigures()],
                color: isbn == null ? cs.onSurfaceVariant : (used ? cs.primary : cs.onSurface),
                fontWeight: used ? FontWeight.w600 : null,
              ),
            ),
          ),
        ]),
      ),
    );
  }

  void _copy(BuildContext context, String isbn) {
    Clipboard.setData(ClipboardData(text: isbn));
    showOverlayToast(context, 'Copied $isbn', icon: Icons.copy_rounded);
  }
}
