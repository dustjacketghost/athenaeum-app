import 'package:flutter/material.dart';

import '../releases/new_releases.dart' show dayKey;
import '../site_icons.dart';
import 'discover.dart';
import 'discover_covers.dart';
import 'discover_env.dart';

/// Coming soon as one list in date order, like the website's: a small cover,
/// the book in words, a date for each format and Request. Hiding is on the
/// book's card. Rows are built as they scroll in.
class SliverBookRows extends StatelessWidget {
  final DiscoverEnv env;
  final List<DiscoverBook> books;
  const SliverBookRows({super.key, required this.env, required this.books});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final line = cs.onSurface.withValues(alpha: 0.12);
    return DecoratedSliver(
      decoration: BoxDecoration(
        color: cs.onSurface.withValues(alpha: 0.03),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: line),
      ),
      sliver: SliverList.separated(
        itemCount: books.length,
        separatorBuilder: (_, _) => Divider(height: 1, thickness: 1, color: line),
        itemBuilder: (context, i) => BookListRow(key: ValueKey(books[i].workKey), env: env, book: books[i]),
      ),
    );
  }
}

class BookListRow extends BookTile {
  const BookListRow({super.key, required super.env, required super.book}) : super(showDate: true);

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final b = book;
    final small = TextStyle(fontSize: 12, height: 1.35, color: cs.onSurfaceVariant);
    final today = dayKey(env.today);

    Widget date(String day, {bool ebook = false, bool audiobook = false}) {
      final out = day.compareTo(today) <= 0;
      return FormatDay(
        (day: day, ebook: ebook, audiobook: audiobook),
        label: out ? 'Out now' : shortDay(day),
        color: out ? cs.primary : cs.onSurface,
      );
    }

    return Material(
      type: MaterialType.transparency,
      child: Row(children: [
        Expanded(
          child: Semantics(
            button: true,
            label: words,
            child: InkWell(
              onTap: () => open(context),
              onLongPress: () => hold(context),
              onSecondaryTap: () => hold(context),
              child: ExcludeSemantics(
                child: Padding(
                  padding: const EdgeInsetsDirectional.fromSTEB(12, 9, 0, 9),
                  child: Row(children: [
                    SizedBox(
                      width: 44,
                      child: Center(
                        child: DiscoverArt(
                            env: env,
                            url: b.coverUrl,
                            title: b.title,
                            square: b.square,
                            width: env.squareCovers ? 44 : 36,
                            radius: 7),
                      ),
                    ),
                    const SizedBox(width: 11),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Row(spacing: 4, children: [
                          Flexible(
                            child: Text(b.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                    fontSize: 14, height: 1.35, fontWeight: FontWeight.w600, color: cs.onSurface)),
                          ),
                          if (saved) Icon(Icons.bookmark_rounded, size: 14, color: cs.primary),
                        ]),
                        SeriesLine(name: b.seriesName, index: b.seriesIndex, style: small),
                        Text(b.authorLine, maxLines: 1, overflow: TextOverflow.ellipsis, style: small),
                      ]),
                    ),
                    const SizedBox(width: 8),
                    Column(crossAxisAlignment: CrossAxisAlignment.end, spacing: 4, children: [
                      if (b.release case final release?)
                        for (final d in releaseDays(release)) date(d.day, ebook: d.ebook, audiobook: d.audiobook)
                      else if (b.releaseDay != null)
                        date(b.releaseDate!),
                    ]),
                  ]),
                ),
              ),
            ),
          ),
        ),
        if (canRequest)
          Padding(padding: const EdgeInsetsDirectional.only(start: 2, end: 6), child: requestButton(context))
        else
          SizedBox(
            width: asked ? 56 : 12,
            child: asked ? const ExcludeSemantics(child: Icon(SiteIcons.check, size: 18, color: askedGreen)) : null,
          ),
      ]),
    );
  }
}
