import 'package:flutter/material.dart';

import '../site_icons.dart';
import 'discover.dart';
import 'discover_covers.dart';
import 'discover_env.dart';

/// Coming soon as a list: a small cover, the book in words, and the buttons
/// its cover has. Rows are built as they scroll in.
class SliverBookRows extends StatelessWidget {
  final DiscoverEnv env;
  final List<DiscoverBook> books;

  /// The day the rows stand under, which their formats leave out.
  final String? day;
  final bool showDates;
  const SliverBookRows({super.key, required this.env, required this.books, this.day, this.showDates = false});

  @override
  Widget build(BuildContext context) => SliverList.builder(
        itemCount: books.length,
        itemBuilder: (context, i) => BookListRow(
            key: ValueKey(books[i].workKey), env: env, book: books[i], day: day, showDate: showDates),
      );
}

class BookListRow extends BookTile {
  const BookListRow({super.key, required super.env, required super.book, super.day, super.showDate});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final b = book;
    final small = TextStyle(fontSize: 12.5, height: 1.35, color: cs.onSurfaceVariant);
    final release = b.release;
    return Material(
      type: MaterialType.transparency,
      child: Row(children: [
        Expanded(
          child: Semantics(
            button: true,
            label: words,
            child: InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: () => open(context),
              onLongPress: () => hold(context),
              onSecondaryTap: () => hold(context),
              child: ExcludeSemantics(
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 7),
                  child: Row(spacing: 13, children: [
                    DiscoverArt(
                        env: env,
                        url: b.coverUrl,
                        title: b.title,
                        square: b.square,
                        width: env.squareCovers ? 68 : 54,
                        radius: 8),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(b.title,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                                fontSize: 14.5, height: 1.25, fontWeight: FontWeight.w600, color: cs.onSurface)),
                        const SizedBox(height: 2),
                        SeriesLine(name: b.seriesName, index: b.seriesIndex, style: small),
                        Text(b.authorLine, maxLines: 1, overflow: TextOverflow.ellipsis, style: small),
                        const SizedBox(height: 4),
                        Wrap(spacing: 10, runSpacing: 2, crossAxisAlignment: WrapCrossAlignment.center, children: [
                          if (asked) const Icon(SiteIcons.check, size: 14, color: askedGreen),
                          if (saved) Icon(Icons.bookmark_rounded, size: 14, color: cs.primary),
                          if (release != null)
                            for (final d in releaseDays(release))
                              FormatDay(d, showDay: d.day != day, color: cs.onSurfaceVariant)
                          else if (showDate && b.releaseDay != null)
                            Text(shortDay(b.releaseDate!), style: small),
                          if (b.ratings.isNotEmpty)
                            SiteRatings(env: env, ratings: b.ratings, style: small),
                        ]),
                      ]),
                    ),
                  ]),
                ),
              ),
            ),
          ),
        ),
        hideButton(context, fill: Colors.transparent, ink: cs.onSurfaceVariant),
        if (canRequest) requestButton(context),
      ]),
    );
  }
}
