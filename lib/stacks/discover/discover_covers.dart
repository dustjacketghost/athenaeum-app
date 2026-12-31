import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../../utils/haptics.dart';
import '../../widgets/absorbing_shared.dart' show BlurPaddedCover, softCover;
import '../dates.dart';
import '../provider_icon.dart';
import '../rating/cover_rating_pill.dart' show RatingMemory;
import '../releases/new_releases.dart' show parseReleaseDate;
import '../releases/release_store_badges.dart' show StoreIcons;
import '../site_icons.dart';
import '../brand/title_font.dart';
import '../../services/bookorbit_mapper.dart';
import 'discover.dart';
import 'discover_env.dart';
import 'discover_card.dart';

/// "Jan 12".
String shortDay(String day) {
  final d = parseReleaseDate(day);
  return '${monthNames[d.month - 1].substring(0, 3)} ${d.day}';
}

/// A book's cover in the shape of the app's Cover shape setting, or its title
/// where there is none. Discover has one picture per book, so one of the other
/// shape is shown whole over a soft copy of itself instead of cut.
class DiscoverArt extends StatelessWidget {
  final DiscoverEnv env;
  final String? url;
  final String title;

  /// The picture's own shape.
  final bool square;
  final double width;
  final double radius;
  const DiscoverArt({
    super.key,
    required this.env,
    required this.url,
    required this.title,
    required this.square,
    required this.width,
    this.radius = 12,
  });

  /// [b]'s cover, of the shape covers are set to when it has one.
  DiscoverArt.book(DiscoverBook b, {super.key, required this.env, required this.width, this.radius = 12})
      : url = b.cover(square: env.squareCovers).url,
        square = b.cover(square: env.squareCovers).square,
        title = b.title;

  double get height => env.squareCovers ? width : width * 1.5;

  /// Some covers are kept on the server and need the account's sign-in;
  /// the rest come from the sites, which must never get it.
  static (String, Map<String, String>?)? source(String? url, StoreIcons? icons) {
    if (url == null || url.isEmpty) return null;
    if (!url.startsWith('/')) return (url, null);
    if (icons == null) return null;
    return ('${icons.base.replaceAll(RegExp(r'/+$'), '')}$url', icons.headers);
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final blank = Container(
      width: width,
      height: height,
      color: cs.surfaceContainerHighest,
      alignment: Alignment.center,
      padding: EdgeInsets.all(width < 80 ? 4 : 12),
      child: width < 80
          ? Icon(SiteIcons.bookOpen, size: 18, color: cs.onSurfaceVariant)
          : Text(title,
              textAlign: TextAlign.center,
              maxLines: 4,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 13, color: cs.onSurfaceVariant)),
    );
    final from = source(url, env.icons);
    final fits = square == env.squareCovers;
    return ExcludeSemantics(
      child: ClipRRect(
        borderRadius: BorderRadius.circular(radius),
        child: from == null
            ? blank
            : SizedBox(
                width: width,
                height: height,
                child: BlurPaddedCover(
                  enabled: !fits,
                  blurChild: softCover(from.$1, headers: from.$2),
                  child: CachedNetworkImage(
                    imageUrl: from.$1,
                    httpHeaders: from.$2,
                    width: width,
                    height: height,
                    fit: fits ? BoxFit.cover : BoxFit.contain,
                    memCacheWidth: (width * MediaQuery.devicePixelRatioOf(context)).round(),
                    placeholder: (_, _) => blank,
                    errorWidget: (_, _, _) => blank,
                  ),
                ),
              ),
      ),
    );
  }
}

/// "Sun Eater #1", as on Book Requests. A long name is cut before the number.
class SeriesLine extends StatelessWidget {
  final String? name;
  final String? index;
  final TextStyle? style;
  const SeriesLine({super.key, required this.name, this.index, this.style});

  @override
  Widget build(BuildContext context) {
    final name = this.name;
    if (name == null) return const SizedBox.shrink();
    return Row(mainAxisSize: MainAxisSize.min, children: [
      Flexible(child: Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, style: style)),
      if (index != null) Text(' #$index', maxLines: 1, style: style),
    ]);
  }
}

/// A site's logo, or its letters while that loads.
class SiteLogo extends StatelessWidget {
  final String source;
  final StoreIcons? icons;
  final double size;
  const SiteLogo(this.source, {super.key, this.icons, this.size = 14});

  @override
  Widget build(BuildContext context) {
    final badge = BookOrbitMapper.providerBadge(source);
    final file = badge['icon'] as String?;
    final mark = Text('${badge['mark']}', style: TextStyle(fontSize: size * 0.62, height: 1, fontWeight: FontWeight.w800));
    if (file == null || icons == null) return mark;
    return ProviderIcon(url: icons!.url(file), headers: icons!.headers, size: size, fallback: mark);
  }
}

/// The day a group of books comes out: "Tue 5 Jan", or "Tue 5 Out now".
class ReleaseDayHeading extends StatelessWidget {
  final String day;
  final DateTime today;
  const ReleaseDayHeading({super.key, required this.day, required this.today});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final date = parseReleaseDate(day);
    final out = day.compareTo(dayKey(today)) <= 0;
    final small = TextStyle(fontSize: 14, color: cs.onSurfaceVariant);
    final month = monthNames[date.month - 1];
    final year = date.year == today.year || date.difference(today).inDays.abs() < 300 ? '' : ' ${date.year}';
    return Semantics(
      header: true,
      label: '${weekdayNames[date.weekday - 1]}, $month ${date.day}${out ? ', out now' : ''}',
      excludeSemantics: true,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(0, 2, 0, 8),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          spacing: 8,
          children: [
            Text(weekdayNames[date.weekday - 1].substring(0, 3), style: small),
            Text('${date.day}', style: Theme.of(context).textTheme.sectionTitle?.copyWith(fontSize: 25, height: 1.1)),
            Text(out ? 'Out now' : '${month.substring(0, 3)}$year',
                style: small.copyWith(color: cs.primary, fontWeight: FontWeight.w600)),
          ],
        ),
      ),
    );
  }
}

/// Covers side by side, two across on a phone. Rows are built as they scroll in.
class SliverCoverGrid extends StatelessWidget {
  final DiscoverEnv env;
  final List<DiscoverBook> books;

  /// The day the covers stand under, which their date chips leave out.
  final String? day;

  /// Names the day on each cover, for a list that is not grouped by day.
  final bool showDates;
  const SliverCoverGrid({super.key, required this.env, required this.books, this.day, this.showDates = false});

  static const _gap = 12.0;

  static int columnsFor(double width) => (width / 200).floor().clamp(2, 8);

  @override
  Widget build(BuildContext context) => SliverLayoutBuilder(
        builder: (context, constraints) {
          final across = columnsFor(constraints.crossAxisExtent);
          final width = (constraints.crossAxisExtent - _gap * (across - 1)) / across;
          return SliverList.builder(
            itemCount: (books.length / across).ceil(),
            itemBuilder: (context, row) => Padding(
              padding: const EdgeInsets.only(bottom: 16),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, spacing: _gap, children: [
                for (final b in books.skip(row * across).take(across))
                  SizedBox(
                    key: ValueKey(b.workKey),
                    width: width,
                    child: CoverTile(env: env, book: b, width: width, day: day, showDate: showDates),
                  ),
              ]),
            ),
          );
        },
      );
}

const _scrim = Color(0xD9120B22);
const askedGreen = Color(0xFF6FD694);

/// One book on a Discover page, with what it can do however it is laid out.
abstract class BookTile extends StatelessWidget {
  final DiscoverEnv env;
  final DiscoverBook book;

  /// The day the book stands under, which its formats leave out.
  final String? day;
  final bool showDate;
  const BookTile({super.key, required this.env, required this.book, this.day, this.showDate = false});

  bool get asked => env.store.requested.contains(book.workKey);
  bool get saved => env.store.isSaved(book);
  bool get canRequest => env.store.canRequest && !asked;

  /// Its dates. A book with no date for either format has its overall one.
  List<ReleaseDay> get days {
    final formats = book.release == null ? const <ReleaseDay>[] : releaseDays(book.release!);
    if (formats.isNotEmpty || !showDate || book.releaseDay == null) return formats;
    return [(day: book.releaseDate!, ebook: false, audiobook: false)];
  }

  /// All the tile says, for screen readers.
  String get words => [
        book.title,
        if (book.seriesName != null) '${book.seriesName}${book.seriesIndex == null ? '' : ' #${book.seriesIndex}'}',
        book.authorLine,
        if (asked) 'Requested',
        if (saved) 'Saved',
        for (final d in days) d.ebook || d.audiobook ? formatDayWords(d) : shortDay(d.day),
        for (final r in book.ratings) ratingWords(r),
      ].join(', ');

  void open(BuildContext context) => showDiscoverCard(context, env, book);
  void hold(BuildContext context) {
    Haptics.medium();
    showDiscoverHoldMenu(context, env, book);
  }

  Widget hideButton(BuildContext context) => CoverButton(
        icon: SiteIcons.eyeOff,
        tooltip: 'Not interested',
        label: 'Not interested in ${book.title}',
        onTap: () => env.hide(Navigator.of(context), book),
      );

  Widget requestButton(BuildContext context) {
    final text = requestWords(env.store.formatsToRequest(book));
    return CoverButton(
      icon: SiteIcons.bookPlus,
      tooltip: text,
      label: '$text: ${book.title}',
      filled: true,
      busy: env.store.sending.contains(book.workKey),
      onTap: () => env.request(Navigator.of(context), book),
    );
  }
}

class CoverTile extends BookTile {
  final double width;
  const CoverTile({
    super.key,
    required super.env,
    required super.book,
    required this.width,
    super.day,
    super.showDate,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final b = book;
    final small = TextStyle(fontSize: 11.5, height: 1.35, color: cs.onSurfaceVariant);
    final release = b.release;
    final lines = [
      Text(b.title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(fontSize: 12.5, height: 1.3, fontWeight: FontWeight.w600, color: cs.onSurface)),
      if (b.seriesName != null) SeriesLine(name: b.seriesName, index: b.seriesIndex, style: small),
      Text(b.authorLine, maxLines: 1, overflow: TextOverflow.ellipsis, style: small),
      // Keeps covers in a row level beside a book with a series.
      if (b.seriesName == null) Text('', style: small),
    ];
    return Material(
      type: MaterialType.transparency,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Stack(children: [
          Semantics(
            button: true,
            label: words,
            child: GestureDetector(
              onTap: () => open(context),
              onLongPress: () => hold(context),
              onSecondaryTap: () => hold(context),
              child: DiscoverArt.book(b, env: env, width: width),
            ),
          ),
          PositionedDirectional(
            top: 6,
            start: 6,
            child: _Badges(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 4, children: [
                if (asked || saved)
                  Row(spacing: 4, children: [
                    if (asked) const _Mark(SiteIcons.check, askedGreen),
                    if (saved) _Mark(Icons.bookmark_rounded, cs.primary),
                  ]),
                if (release != null)
                  for (final d in releaseDays(release)) _DateChip(d, showDay: d.day != day)
                else if (showDate && b.releaseDay != null)
                  _Chip(child: Text(shortDay(b.releaseDate!), style: _chipText)),
              ]),
            ),
          ),
          if (b.ratings.isNotEmpty)
            PositionedDirectional(
              bottom: 6,
              start: 6,
              child: _Badges(child: _Chip(child: SiteRatings(env: env, ratings: b.ratings))),
            ),
          PositionedDirectional(
            top: 0,
            end: 0,
            child: hideButton(context),
          ),
          if (canRequest)
            PositionedDirectional(
              bottom: 0,
              end: 0,
              child: requestButton(context),
            ),
        ]),
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          excludeFromSemantics: true,
          onTap: () => open(context),
          onLongPress: () => hold(context),
          child: ExcludeSemantics(
            child: Padding(
              padding: const EdgeInsets.only(top: 7),
              child: SizedBox(
                width: width,
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: lines),
              ),
            ),
          ),
        ),
      ]),
    );
  }
}

/// "Request both", "Request ebook" or just "Request" when only the server knows.
String requestWords(List<String>? formats) => switch (formats) {
      ['ebook'] => 'Request ebook',
      ['audiobook'] => 'Request audiobook',
      [_, _, ...] => 'Request both',
      _ => 'Request',
    };

/// "Ebook and Audiobook, Jan 5", for screen readers.
String formatDayWords(ReleaseDay d) =>
    '${[if (d.ebook) 'Ebook', if (d.audiobook) 'Audiobook'].join(' and ')}, ${shortDay(d.day)}';

String ratingWords(SiteRating r) {
  final scale = RatingMemory.scale.value;
  return 'Rated ${scale.site(r.rating)} out of ${scale.max} on ${discoverSourceName(r.source)}';
}

/// What lies over a cover without being a button. The cover's own label says
/// it: left to themselves, the badges of a whole row are read out as one.
class _Badges extends StatelessWidget {
  final Widget child;
  const _Badges({required this.child});

  @override
  Widget build(BuildContext context) => IgnorePointer(child: ExcludeSemantics(child: child));
}

const _chipText = TextStyle(fontSize: 11, height: 1.15, fontWeight: FontWeight.w700, color: Colors.white);

class _Chip extends StatelessWidget {
  final Widget child;
  const _Chip({required this.child});

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3.5),
        decoration: BoxDecoration(color: _scrim, borderRadius: BorderRadius.circular(20)),
        child: child,
      );
}

class _DateChip extends StatelessWidget {
  final ReleaseDay date;
  final bool showDay;
  const _DateChip(this.date, {required this.showDay});

  @override
  Widget build(BuildContext context) => _Chip(child: FormatDay(date, label: showDay ? shortDay(date.day) : null));
}

/// Which format comes out on a day. The plain Material names are drawn as the
/// filled book and headphones, which read better this small.
class FormatDay extends StatelessWidget {
  final ReleaseDay date;
  final String? label;
  final Color color;
  const FormatDay(this.date, {super.key, this.label, this.color = Colors.white});

  @override
  Widget build(BuildContext context) => Row(mainAxisSize: MainAxisSize.min, spacing: 3, children: [
        if (date.ebook) Icon(Icons.menu_book, size: 13, color: color),
        if (date.audiobook) Icon(Icons.headphones, size: 13, color: color),
        if (label != null) Text(label!, style: _chipText.copyWith(color: color)),
      ]);
}

/// What each site's readers think. With one site on, its rating stands alone.
class SiteRatings extends StatelessWidget {
  final DiscoverEnv env;
  final List<SiteRating> ratings;
  const SiteRatings({super.key, required this.env, required this.ratings});

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: RatingMemory.scale,
        builder: (context, _) {
          final scale = RatingMemory.scale.value;
          final named = env.store.sources.length > 1;
          return Row(mainAxisSize: MainAxisSize.min, spacing: 3, children: [
            Icon(Icons.star_rounded, size: 13, color: Theme.of(context).colorScheme.primary),
            for (final r in ratings) ...[
              Text(scale.site(r.rating), style: _chipText),
              if (named) SiteLogo(r.source, icons: env.icons, size: 12),
            ],
          ]);
        },
      );
}

class _Mark extends StatelessWidget {
  final IconData icon;
  final Color color;
  const _Mark(this.icon, this.color);

  @override
  Widget build(BuildContext context) => Container(
        width: 22,
        height: 22,
        decoration: const BoxDecoration(shape: BoxShape.circle, color: Color(0xE6120B22)),
        child: Icon(icon, size: 13, color: color),
      );
}

class CoverButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final String label;
  final VoidCallback onTap;
  final bool filled;
  final bool busy;
  const CoverButton({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.label,
    required this.onTap,
    this.filled = false,
    this.busy = false,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Tooltip(
      message: tooltip,
      excludeFromSemantics: true,
      child: Semantics(
        button: true,
        enabled: !busy,
        label: label,
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: busy ? null : onTap,
          child: Padding(
            padding: const EdgeInsets.all(6),
            child: Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(shape: BoxShape.circle, color: filled ? cs.primary : _scrim),
              child: busy
                  ? Padding(
                      padding: const EdgeInsets.all(10),
                      child: CircularProgressIndicator(strokeWidth: 2, color: cs.onPrimary),
                    )
                  : Icon(icon, size: 18, color: filled ? cs.onPrimary : Colors.white),
            ),
          ),
        ),
      ),
    );
  }
}
