import 'package:flutter/material.dart';

import '../../utils/haptics.dart';
import '../site_icons.dart';
import 'discover.dart';
import 'discover_card.dart';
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

class BookListRow extends StatelessWidget {
  final DiscoverEnv env;
  final DiscoverBook book;
  final String? day;
  final bool showDate;
  const BookListRow({super.key, required this.env, required this.book, this.day, this.showDate = false});

  void _open(BuildContext context) => showDiscoverCard(context, env, book);
  void _hide(BuildContext context) => env.hide(Navigator.of(context), book);
  void _request(BuildContext context) => env.request(Navigator.of(context), book);
  void _hold(BuildContext context) {
    Haptics.medium();
    showDiscoverHoldMenu(context, env, book);
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final store = env.store;
    final b = book;
    final asked = store.requested.contains(b.workKey);
    final saved = store.isSaved(b);
    final small = TextStyle(fontSize: 12.5, height: 1.35, color: cs.onSurfaceVariant);
    final release = b.release;
    final words = requestWords(store.formatsToRequest(b));
    return Material(
      type: MaterialType.transparency,
      child: Row(children: [
        Expanded(
          child: Semantics(
            button: true,
            label: bookWords(b, asked: asked, saved: saved, showDate: showDate),
            child: InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: () => _open(context),
              onLongPress: () => _hold(context),
              onSecondaryTap: () => _hold(context),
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
        CoverButton(
          icon: SiteIcons.eyeOff,
          tooltip: 'Not interested',
          label: 'Not interested in ${b.title}',
          fill: Colors.transparent,
          ink: cs.onSurfaceVariant,
          onTap: () => _hide(context),
        ),
        if (store.canRequest && !asked)
          CoverButton(
            icon: SiteIcons.bookPlus,
            tooltip: words,
            label: '$words: ${b.title}',
            filled: true,
            busy: store.sending.contains(b.workKey),
            onTap: () => _request(context),
          ),
      ]),
    );
  }
}
