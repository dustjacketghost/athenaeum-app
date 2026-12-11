import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../services/api_service.dart';
import '../../widgets/book_detail_sheet.dart';
import '../rating/personal_rating.dart';
import 'year_review.dart';

/// What the screen needs from the server, so it can be tried with made-up answers.
class YearReviewSource {
  final Future<Map<String, dynamic>> Function(int year) load;
  final Future<String> Function() ratingScale;
  final String? Function(int bookId) coverUrl;
  final String? Function(int authorId) authorPhotoUrl;
  final Map<String, String> headers;
  final void Function(BuildContext context, int bookId)? openBook;

  const YearReviewSource({
    required this.load,
    required this.ratingScale,
    required this.coverUrl,
    required this.authorPhotoUrl,
    this.headers = const {},
    this.openBook,
  });

  factory YearReviewSource.of(BookOrbitApiService api) => YearReviewSource(
        load: api.stacksYearReview,
        ratingScale: api.stacksRatingScale,
        coverUrl: (id) => api.getCoverUrl('$id', width: 300),
        authorPhotoUrl: api.stacksAuthorPhotoUrl,
        headers: api.mediaHeaders,
        openBook: (context, id) => showBookDetailSheet(context, '$id'),
      );
}

/// The website's Year in Review page for the app: the reader's year in books,
/// one card after another, with arrows to step between years.
class YearReviewScreen extends StatefulWidget {
  final YearReviewSource source;
  final int? year;
  final DateTime? now;
  const YearReviewScreen({super.key, required this.source, this.year, this.now});

  static Future<void> open(BuildContext context, BookOrbitApiService api, {int? year}) => Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => YearReviewScreen(source: YearReviewSource.of(api), year: year)),
      );

  @override
  State<YearReviewScreen> createState() => _YearReviewScreenState();
}

class _YearReviewScreenState extends State<YearReviewScreen> {
  late int _year = widget.year ?? defaultReviewYear(widget.now);
  YearReview? _review;
  RatingScale _scale = RatingScale.five;
  bool _loading = true;
  bool _failed = false;
  int _request = 0;

  int get _thisYear => (widget.now ?? DateTime.now()).year;

  @override
  void initState() {
    super.initState();
    _load();
    widget.source.ratingScale().then((s) {
      if (mounted) setState(() => _scale = RatingScale.of(s));
    }).catchError((_) {});
  }

  Future<void> _load() async {
    final mine = ++_request;
    setState(() {
      _loading = true;
      _failed = false;
    });
    try {
      final review = YearReview.fromJson(await widget.source.load(_year));
      if (!mounted || mine != _request) return;
      setState(() {
        _review = review;
        _loading = false;
      });
    } catch (e) {
      debugPrint('[Stacks] year in review $_year: $e');
      if (!mounted || mine != _request) return;
      setState(() {
        _review = null;
        _failed = true;
        _loading = false;
      });
    }
  }

  void _step(int by) {
    setState(() {
      _year += by;
      _review = null;
    });
    _load();
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final review = _review;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Year in Review'),
        actions: [
          IconButton(
            key: const Key('year-review-previous'),
            tooltip: 'Previous year',
            onPressed: _year > yearReviewMinYear ? () => _step(-1) : null,
            icon: const Icon(Icons.chevron_left_rounded),
          ),
          Text('$_year', key: const Key('year-review-year'), style: tt.titleMedium?.copyWith(fontWeight: FontWeight.w600)),
          IconButton(
            key: const Key('year-review-next'),
            tooltip: 'Next year',
            onPressed: _year < _thisYear ? () => _step(1) : null,
            icon: const Icon(Icons.chevron_right_rounded),
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: _loading && review == null
          ? const Center(child: CircularProgressIndicator())
          : _failed
              ? _message(cs, tt, Icons.cloud_off_rounded, "Couldn't load your Year in Review.", retry: true)
              : review == null || review.isEmpty
                  ? _message(cs, tt, Icons.auto_awesome_rounded, 'Nothing read in $_year yet',
                      body: 'Read or listen to a book and your year will start to fill in here.')
                  : RefreshIndicator(
                      onRefresh: _load,
                      child: ListView(
                        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
                        children: _cards(context, cs, tt, review),
                      ),
                    ),
    );
  }

  Widget _message(ColorScheme cs, TextTheme tt, IconData icon, String title, {String? body, bool retry = false}) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Icon(icon, size: 40, color: cs.onSurfaceVariant),
          const SizedBox(height: 12),
          Text(title, textAlign: TextAlign.center, style: tt.titleSmall),
          if (body != null) ...[
            const SizedBox(height: 4),
            Text(body, textAlign: TextAlign.center, style: tt.bodyMedium?.copyWith(color: cs.onSurfaceVariant)),
          ],
          if (retry) ...[
            const SizedBox(height: 8),
            TextButton(onPressed: _load, child: const Text('Try again')),
          ],
        ]),
      ),
    );
  }

  List<Widget> _cards(BuildContext context, ColorScheme cs, TextTheme tt, YearReview r) {
    const gap = SizedBox(height: 12);
    return [
      _hero(cs, tt, r),
      if (r.goal != null) ...[gap, _goal(cs, tt, r)],
      if (r.personality != null) ...[gap, _personality(cs, tt, r)],
      gap,
      _months(cs, tt, r),
      if (_habits(r).isNotEmpty) ...[gap, _habitGrid(cs, tt, r)],
      if (r.topBooks.isNotEmpty) ...[gap, _topBooks(context, cs, tt, r)],
      if (r.topAuthors.isNotEmpty) ...[gap, _topAuthors(cs, tt, r)],
      if (r.topGenres.isNotEmpty) ...[gap, _topGenres(cs, tt, r)],
      if (r.highlight != null) ...[gap, _highlight(cs, tt, r)],
      if (r.finishedBooks.isNotEmpty) ...[gap, _finished(context, cs, tt, r)],
    ];
  }

  Widget _card(ColorScheme cs, {required Widget child, Gradient? gradient, Key? key}) => Container(
        key: key,
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: gradient == null ? cs.surfaceContainer : null,
          gradient: gradient,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: cs.outlineVariant.withValues(alpha: 0.5)),
        ),
        child: child,
      );

  Widget _title(TextTheme tt, String text) =>
      Padding(padding: const EdgeInsets.only(bottom: 12), child: Text(text, style: tt.titleSmall?.copyWith(fontWeight: FontWeight.w600)));

  Widget _hero(ColorScheme cs, TextTheme tt, YearReview r) {
    Widget stat(String value, String label, {Key? key}) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(value, key: key, style: tt.headlineMedium?.copyWith(fontWeight: FontWeight.w700)),
          Text(label, style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
        ]);
    final small = tt.bodySmall?.copyWith(color: cs.onSurfaceVariant);
    final books = r.booksChange;
    final time = r.timeChange;
    return _card(
      cs,
      key: const Key('year-review-hero'),
      gradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [cs.primary.withValues(alpha: 0.18), cs.surfaceContainer, cs.surfaceContainer],
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('YOUR ${r.year} IN BOOKS',
            style: tt.labelSmall?.copyWith(color: cs.primary, letterSpacing: 1.1, fontWeight: FontWeight.w600)),
        const SizedBox(height: 12),
        Row(children: [
          Expanded(
              child: stat(_n(r.booksFinished), r.booksFinished == 1 ? 'book finished' : 'books finished',
                  key: const Key('year-review-books'))),
          Expanded(child: stat(formatPoints(hoursOf(r.totalSeconds)), 'hours with books')),
        ]),
        const SizedBox(height: 12),
        Row(children: [
          Expanded(child: stat(_n(r.activeDays), r.activeDays == 1 ? 'day with a book' : 'days with a book')),
          Expanded(child: stat(_n(r.pages), r.pages == 1 ? 'page read' : 'pages read')),
        ]),
        const SizedBox(height: 12),
        Wrap(spacing: 14, runSpacing: 4, children: [
          _iconText(Icons.auto_stories_rounded, '${formatReviewDuration(r.readingSeconds)} reading', small),
          _iconText(Icons.headphones_rounded,
              '${formatReviewDuration(r.listeningSeconds)} listening (${(r.listeningShare * 100).round()}%)', small),
          if (r.rereads > 0) Text(r.rereads == 1 ? '1 reread' : '${r.rereads} rereads', style: small),
          if (r.highlights > 0) Text(r.highlights == 1 ? '1 highlight' : '${r.highlights} highlights', style: small),
          if (r.partial && r.throughDay.isNotEmpty) Text('Counted through ${dayName(r.throughDay)}', style: small),
        ]),
        if (r.previousYear != null && books != null) ...[
          const SizedBox(height: 10),
          Text(
            '${r.previousYear!.booksFinished} finished in ${r.previousYear!.year} (${signedPercent(books)} books).'
            '${time == null ? '' : ' Time with books ${signedPercent(time)}.'}',
            key: const Key('year-review-compare'),
            style: tt.bodyMedium,
          ),
        ],
      ]),
    );
  }

  String _n(int v) => NumberFormat.decimalPattern().format(v);

  Widget _iconText(IconData icon, String text, TextStyle? style) => Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(icon, size: 14, color: style?.color),
        const SizedBox(width: 4),
        Flexible(child: Text(text, style: style)),
      ]);

  Widget _goal(ColorScheme cs, TextTheme tt, YearReview r) {
    final g = r.goal!;
    final share = g.target > 0 ? (g.reached / g.target).clamp(0.0, 1.0) : 0.0;
    return _card(
      cs,
      key: const Key('year-review-goal'),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Icon(Icons.flag_rounded, size: 18, color: cs.primary),
          const SizedBox(width: 6),
          Expanded(child: Text('Reading goal', style: tt.titleSmall)),
          Text('${g.reached} of ${g.target}', style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
        ]),
        const SizedBox(height: 10),
        ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: LinearProgressIndicator(value: share, minHeight: 8, backgroundColor: cs.surfaceContainerHighest),
        ),
        if (g.metOn != null) ...[
          const SizedBox(height: 8),
          Text('Goal reached on ${dayName(g.metOn!)}', style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
        ],
      ]),
    );
  }

  Widget _personality(ColorScheme cs, TextTheme tt, YearReview r) {
    final p = r.personalityText;
    return _card(
      cs,
      key: const Key('year-review-personality'),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('YOUR READING PERSONALITY',
            style: tt.labelSmall?.copyWith(color: cs.onSurfaceVariant, letterSpacing: 1.1)),
        const SizedBox(height: 6),
        Row(children: [
          Icon(Icons.auto_awesome_rounded, color: cs.primary),
          const SizedBox(width: 8),
          Text(p.name, style: tt.titleLarge?.copyWith(fontWeight: FontWeight.w600)),
        ]),
        const SizedBox(height: 4),
        Text(p.body, style: tt.bodyMedium?.copyWith(color: cs.onSurfaceVariant)),
      ]),
    );
  }

  Widget _months(ColorScheme cs, TextTheme tt, YearReview r) {
    final max = r.months.fold<double>(0, (m, e) => e.seconds > m ? e.seconds : m);
    final label = tt.labelSmall?.copyWith(fontSize: 10, color: cs.onSurfaceVariant);
    Widget legend(Color c, String text) => Row(mainAxisSize: MainAxisSize.min, children: [
          Container(width: 10, height: 10, decoration: BoxDecoration(color: c, borderRadius: BorderRadius.circular(2))),
          const SizedBox(width: 5),
          Text(text, style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
        ]);
    return _card(
      cs,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        _title(tt, 'Month by month'),
        SizedBox(
          height: 150,
          child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
            for (final m in r.months)
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 2),
                  child: Column(children: [
                    Expanded(
                      child: LayoutBuilder(builder: (_, c) {
                        final h = c.maxHeight;
                        return Column(mainAxisAlignment: MainAxisAlignment.end, children: [
                          Container(height: max > 0 ? h * m.listeningSeconds / max : 0, color: cs.primary.withValues(alpha: 0.4)),
                          Container(height: max > 0 ? h * m.readingSeconds / max : 0, color: cs.primary),
                        ]);
                      }),
                    ),
                    const SizedBox(height: 4),
                    Text(m.month >= 1 && m.month <= 12 ? monthNames[m.month - 1].substring(0, 1) : '', style: label),
                    Text(m.booksFinished > 0 ? '${m.booksFinished}' : '',
                        style: label?.copyWith(color: cs.onSurface, fontWeight: FontWeight.w600)),
                  ]),
                ),
              ),
          ]),
        ),
        const SizedBox(height: 10),
        Wrap(spacing: 14, runSpacing: 4, children: [
          legend(cs.primary, 'Reading'),
          legend(cs.primary.withValues(alpha: 0.4), 'Listening'),
          Text('Numbers are books finished', style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
        ]),
      ]),
    );
  }

  List<({IconData icon, String label, String value})> _habits(YearReview r) => [
        if (r.busiestMonth != null && r.busiestMonth! >= 1 && r.busiestMonth! <= 12)
          (icon: Icons.calendar_month_rounded, label: 'Busiest month', value: monthNames[r.busiestMonth! - 1]),
        if (r.busiestWeekday != null && r.busiestWeekday! >= 0 && r.busiestWeekday! <= 6)
          (icon: Icons.today_rounded, label: 'Favorite day', value: weekdayFromSunday(r.busiestWeekday!)),
        if (r.busiestHour != null)
          (icon: Icons.schedule_rounded, label: 'Favorite time to start', value: hourName(r.busiestHour!)),
        if (r.busiestDay != null)
          (
            icon: Icons.star_rounded,
            label: 'Biggest day',
            value: '${dayName(r.busiestDay!.day)}, ${formatReviewDuration(r.busiestDay!.seconds)}',
          ),
        if (r.longestStreakDays != null)
          (
            icon: Icons.local_fire_department_rounded,
            label: 'Longest streak',
            value: r.longestStreakDays == 1 ? '1 day in a row' : '${r.longestStreakDays} days in a row',
          ),
        if (r.longestSession != null)
          (
            icon: Icons.timer_rounded,
            label: 'Longest session',
            value: r.longestSession!.title == null || r.longestSession!.title!.isEmpty
                ? formatReviewDuration(r.longestSession!.seconds)
                : '${formatReviewDuration(r.longestSession!.seconds)} with ${r.longestSession!.title}',
          ),
      ];

  Widget _habitGrid(ColorScheme cs, TextTheme tt, YearReview r) {
    final habits = _habits(r);
    return LayoutBuilder(builder: (_, c) {
      final width = (c.maxWidth - 12) / 2;
      return Wrap(spacing: 12, runSpacing: 12, children: [
        for (final h in habits)
          SizedBox(
            width: width,
            child: _card(
              cs,
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                _iconText(h.icon, h.label, tt.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
                const SizedBox(height: 4),
                Text(h.value, style: tt.bodyMedium?.copyWith(fontWeight: FontWeight.w600)),
              ]),
            ),
          ),
      ]);
    });
  }

  Widget _cover(ColorScheme cs, YearReviewBook book) {
    final url = book.hasCover && book.bookId != null ? widget.source.coverUrl(book.bookId!) : null;
    final placeholder = Container(
      color: cs.surfaceContainerHighest,
      alignment: Alignment.center,
      padding: const EdgeInsets.all(4),
      child: Text(book.title, maxLines: 4, overflow: TextOverflow.ellipsis, textAlign: TextAlign.center,
          style: TextStyle(fontSize: 10, color: cs.onSurfaceVariant)),
    );
    return AspectRatio(
      aspectRatio: 2 / 3,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(6),
        child: url == null
            ? placeholder
            : CachedNetworkImage(
                imageUrl: url,
                httpHeaders: widget.source.headers,
                fit: BoxFit.cover,
                placeholder: (_, __) => placeholder,
                errorWidget: (_, __, ___) => placeholder,
              ),
      ),
    );
  }

  void _open(BuildContext context, YearReviewBook book) {
    final open = widget.source.openBook;
    if (open != null && book.bookId != null) open(context, book.bookId!);
  }

  Widget _topBooks(BuildContext context, ColorScheme cs, TextTheme tt, YearReview r) {
    return _card(
      cs,
      key: const Key('year-review-top-books'),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        _title(tt, 'Most time with'),
        SizedBox(
          height: 202,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: r.topBooks.length,
            separatorBuilder: (_, __) => const SizedBox(width: 12),
            itemBuilder: (context, i) {
              final b = r.topBooks[i];
              return GestureDetector(
                onTap: () => _open(context, b.book),
                child: SizedBox(
                  width: 96,
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    _cover(cs, b.book),
                    const SizedBox(height: 6),
                    Text('${i + 1}. ${b.book.title}', maxLines: 1, overflow: TextOverflow.ellipsis,
                        style: tt.bodySmall?.copyWith(fontWeight: FontWeight.w600)),
                    Text(formatReviewDuration(b.seconds), style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
                  ]),
                ),
              );
            },
          ),
        ),
      ]),
    );
  }

  Widget _topAuthors(ColorScheme cs, TextTheme tt, YearReview r) {
    String initials(String name) {
      final parts = name.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
      if (parts.isEmpty) return '?';
      return (parts.first[0] + (parts.length > 1 ? parts.last[0] : '')).toUpperCase();
    }

    return _card(
      cs,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        _title(tt, 'Top authors'),
        for (final a in r.topAuthors)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Row(children: [
              CircleAvatar(
                radius: 18,
                backgroundColor: cs.primaryContainer,
                foregroundImage: a.hasPhoto && widget.source.authorPhotoUrl(a.authorId) != null
                    ? CachedNetworkImageProvider(widget.source.authorPhotoUrl(a.authorId)!, headers: widget.source.headers)
                    : null,
                child: Text(initials(a.name), style: tt.labelMedium?.copyWith(color: cs.onPrimaryContainer)),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(a.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: tt.bodyMedium?.copyWith(fontWeight: FontWeight.w600)),
                  Text('${a.books == 1 ? '1 book' : '${a.books} books'}, ${formatReviewDuration(a.seconds)}',
                      style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
                ]),
              ),
            ]),
          ),
      ]),
    );
  }

  Widget _topGenres(ColorScheme cs, TextTheme tt, YearReview r) {
    final max = r.topGenres.fold<double>(1, (m, g) => g.seconds > m ? g.seconds : m);
    return _card(
      cs,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        _title(tt, 'Top genres'),
        for (final g in r.topGenres)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Expanded(child: Text(g.name, style: tt.bodyMedium?.copyWith(fontWeight: FontWeight.w600))),
                Text(formatReviewDuration(g.seconds), style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
              ]),
              const SizedBox(height: 4),
              ClipRRect(
                borderRadius: BorderRadius.circular(3),
                child: LinearProgressIndicator(
                  value: (g.seconds / max).clamp(0.04, 1.0),
                  minHeight: 6,
                  color: cs.primary.withValues(alpha: 0.7),
                  backgroundColor: cs.surfaceContainerHighest,
                ),
              ),
            ]),
          ),
      ]),
    );
  }

  Widget _highlight(ColorScheme cs, TextTheme tt, YearReview r) {
    final h = r.highlight!;
    return _card(
      cs,
      key: const Key('year-review-highlight'),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        _iconText(Icons.format_quote_rounded, 'A HIGHLIGHT FROM YOUR YEAR',
            tt.labelSmall?.copyWith(color: cs.onSurfaceVariant, letterSpacing: 1.1)),
        const SizedBox(height: 10),
        Container(
          padding: const EdgeInsets.only(left: 12),
          decoration: BoxDecoration(border: Border(left: BorderSide(color: cs.primary, width: 2))),
          child: Text(h.text, style: tt.bodyLarge?.copyWith(fontStyle: FontStyle.italic)),
        ),
        if (h.note != null && h.note!.isNotEmpty) ...[
          const SizedBox(height: 8),
          Text(h.note!, style: tt.bodyMedium?.copyWith(color: cs.onSurfaceVariant)),
        ],
        const SizedBox(height: 8),
        Text(h.bookTitle, style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
      ]),
    );
  }

  Widget _finished(BuildContext context, ColorScheme cs, TextTheme tt, YearReview r) {
    final count = r.finishedBooks.length;
    return _card(
      cs,
      key: const Key('year-review-finished'),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        _title(tt, count == 1 ? 'The book you finished' : 'The $count books you finished'),
        GridView.count(
          crossAxisCount: 4,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: 10,
          crossAxisSpacing: 10,
          childAspectRatio: 2 / 3,
          children: [
            for (final f in r.finishedBooks)
              GestureDetector(
                onTap: () => _open(context, f.book),
                child: Stack(children: [
                  Positioned.fill(child: _cover(cs, f.book)),
                  if (f.rating != null)
                    Positioned(
                      left: 4,
                      bottom: 4,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                        decoration: BoxDecoration(color: Colors.black.withValues(alpha: 0.6), borderRadius: BorderRadius.circular(10)),
                        child: Row(mainAxisSize: MainAxisSize.min, children: [
                          const Icon(Icons.star_rounded, size: 11, color: Colors.white),
                          const SizedBox(width: 2),
                          Text(formatPoints(_scale.shown(f.rating!)),
                              style: const TextStyle(fontSize: 9, fontWeight: FontWeight.w700, color: Colors.white)),
                        ]),
                      ),
                    ),
                ]),
              ),
          ],
        ),
      ]),
    );
  }
}

/// The way in from the Stats tab's Year in Review section.
class YearReviewEntry extends StatelessWidget {
  final BookOrbitApiService api;
  final int year;
  const YearReviewEntry({super.key, required this.api, required this.year});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Material(
      color: cs.primaryContainer.withValues(alpha: 0.5),
      borderRadius: BorderRadius.circular(14),
      child: ListTile(
        key: const Key('year-review-entry'),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        leading: Icon(Icons.auto_awesome_rounded, color: cs.primary),
        title: Text('Your full $year Year in Review'),
        subtitle: const Text('Reading personality, top books, authors, genres and more'),
        trailing: const Icon(Icons.chevron_right_rounded),
        onTap: () => YearReviewScreen.open(context, api, year: year),
      ),
    );
  }
}
