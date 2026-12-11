// Athenaeum: one dashboard widget as a Home tile, and the fuller card it opens.
// Wording and icons follow the website's cards
// (client/src/features/dashboard/components/widgets).

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import 'dashboard_view.dart';
import 'dashboard_widgets.dart';

({IconData icon, String name}) dashboardWidgetMeta(DashboardWidgetType type) => switch (type) {
      DashboardWidgetType.readingStreak => (icon: LucideIcons.flame, name: 'Reading Streak'),
      DashboardWidgetType.currentlyReading => (icon: LucideIcons.bookOpen, name: 'Currently Reading'),
      DashboardWidgetType.readingGoal => (icon: LucideIcons.target, name: 'Reading Goal'),
      DashboardWidgetType.readingDna => (icon: LucideIcons.dna, name: 'Reading DNA'),
      DashboardWidgetType.monthlyChallenge => (icon: LucideIcons.swords, name: 'Monthly Challenge'),
      DashboardWidgetType.highlightOfTheDay => (icon: LucideIcons.highlighter, name: 'Highlight of the Day'),
      DashboardWidgetType.neglectedGems => (icon: LucideIcons.gem, name: 'Neglected Gems'),
      DashboardWidgetType.readingRhythm => (icon: LucideIcons.heartPulse, name: 'Reading Rhythm'),
      DashboardWidgetType.diversityScore => (icon: LucideIcons.compass, name: 'Diversity Score'),
      DashboardWidgetType.libraryOverview => (icon: LucideIcons.library, name: 'Library Overview'),
      DashboardWidgetType.yearProjection => (icon: LucideIcons.trendingUp, name: 'Year Projection'),
      DashboardWidgetType.longWait => (icon: LucideIcons.clock, name: 'The Long Wait'),
      DashboardWidgetType.upcomingReleases => (icon: LucideIcons.calendarClock, name: 'Out Tuesday'),
    };

const _flameOrange = Color(0xFFF97316);
const _starAmber = Color(0xFFFBBF24);
const _doneGreen = Color(0xFF22C55E);
const _traitColors = [Color(0xFF8B5CF6), Color(0xFF3B82F6), Color(0xFF10B981), Color(0xFFF59E0B), Color(0xFFF43F5E)];

final _number = NumberFormat.decimalPattern('en');
const _months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];

String _plural(int n, String one, String many) => '$n ${n == 1 ? one : many}';

String dashboardDuration(int seconds) {
  final h = seconds ~/ 3600;
  final m = (seconds % 3600) ~/ 60;
  if (h > 0) return m > 0 ? '${h}h ${m}m' : '${h}h';
  return '${m}m';
}

String dashboardStorage(int bytes) {
  const units = ['B', 'KB', 'MB', 'GB', 'TB'];
  var value = bytes.toDouble();
  var unit = 0;
  while (value >= 1024 && unit < units.length - 1) {
    value /= 1024;
    unit++;
  }
  return '${value >= 100 || unit == 0 ? value.round() : value.toStringAsFixed(1)} ${units[unit]}';
}

/// "Today" on the day itself, else the short date, as the website's chip reads.
String dashboardReleaseDay(String date, DateTime now) {
  final day = DateTime.tryParse(date);
  if (day == null) return '';
  if (day.year == now.year && day.month == now.month && day.day == now.day) return 'Today';
  return '${_months[day.month - 1]} ${day.day}';
}

class DashboardTile extends StatelessWidget {
  final DashboardWidgetType type;

  /// Null until the first answer arrives.
  final DashboardWidgetResult? result;
  final bool loadFailed;
  final DashboardSource source;

  /// Called after something the tile shows was changed, so the numbers reload.
  final VoidCallback? onChanged;
  const DashboardTile({super.key, required this.type, required this.result, required this.source, this.loadFailed = false, this.onChanged});

  String get _title {
    final data = result?.data;
    if (data is ReadingGoalData && data.year > 0) return 'Reading Goal ${data.year}';
    return dashboardWidgetMeta(type).name;
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final r = result;
    final failed = r == null ? loadFailed : r.failed;
    final content = r == null || failed ? null : _content(context, r.data);
    final Widget body = failed
        ? _Note('Could not load')
        : r == null
            ? const _Skeleton()
            : content!.tile;
    final detail = content?.detail;
    final banner = type == DashboardWidgetType.readingStreak;

    return Material(
      color: cs.onSurface.withValues(alpha: 0.035),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(banner ? 16 : 14),
        side: BorderSide(color: cs.primary.withValues(alpha: 0.4)),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: detail == null ? null : () => _openDetail(context, detail),
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: banner ? 14 : 12, vertical: banner ? 12 : 10),
          child: banner && content != null
              ? body
              : ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 76),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    _Heading(icon: dashboardWidgetMeta(type).icon, title: _title, small: true),
                    const SizedBox(height: 8),
                    body,
                  ]),
                ),
        ),
      ),
    );
  }

  void _openDetail(BuildContext context, List<Widget> Function(BuildContext sheet) detail) {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (sheet) => SafeArea(
        child: SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + MediaQuery.viewInsetsOf(sheet).bottom),
          child: Column(
            key: Key('dashboard-detail-${type.id}'),
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _Heading(icon: dashboardWidgetMeta(type).icon, title: _title),
              const SizedBox(height: 14),
              ...detail(sheet),
            ],
          ),
        ),
      ),
    );
  }

  ({Widget tile, List<Widget> Function(BuildContext sheet)? detail}) _content(BuildContext context, Object? data) {
    final cs = Theme.of(context).colorScheme;
    final muted = TextStyle(fontSize: 11, color: cs.onSurfaceVariant);
    const strong = TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600);
    ({Widget tile, List<Widget> Function(BuildContext sheet)? detail}) empty(String message) => (tile: _Note(message), detail: null);
    void open(BuildContext sheet, int bookId) {
      Navigator.of(sheet).pop();
      source.openBook?.call(context, bookId);
    }

    switch (data) {
      case ReadingStreakData d:
        if (d.isEmpty) return empty('Read today to start your streak');
        return (tile: _StreakBanner(d), detail: null);

      case List<CurrentlyReadingBook> books:
        if (books.isEmpty) return empty('No books in progress. Start reading one to see it here.');
        final first = books.first;
        return (
          tile: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(first.book.title ?? 'Untitled', maxLines: 1, overflow: TextOverflow.ellipsis, style: strong),
            const SizedBox(height: 6),
            _ProgressLine(first.progress / 100, '${first.progress.round()}%'),
            if (books.length > 1) Padding(padding: const EdgeInsets.only(top: 4), child: Text('+${books.length - 1} more', style: muted)),
          ]),
          detail: (sheet) => [
                for (final b in books)
                  _BookRow(
                    source: source,
                    book: b.book,
                    subtitle: b.authors.join(', '),
                    below: _ProgressLine(b.progress / 100, '${b.progress.round()}%'),
                    onTap: () => open(sheet, b.book.bookId),
                  ),
              ],
        );

      case ReadingGoalData d:
        final percent = (d.fraction * 100).round();
        return (
          tile: d.hasGoal
              ? Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  _BigNumber('${d.completedBooks}', 'of ${d.goalBooks}'),
                  const SizedBox(height: 8),
                  _Bar(d.fraction, height: 8),
                ])
              : _Note('Set a reading goal to track your progress'),
          detail: (sheet) => [
                if (d.hasGoal) ...[
                  _BigNumber('${d.completedBooks}', 'of ${d.goalBooks}', size: 30),
                  const SizedBox(height: 10),
                  _Bar(d.fraction, height: 10),
                  const SizedBox(height: 6),
                  Text('$percent% complete', style: muted),
                  const SizedBox(height: 16),
                ],
                if (source.saveGoal != null)
                  _GoalEditor(
                    goal: d.goalBooks,
                    save: (books) async {
                      await source.saveGoal!(books);
                      onChanged?.call();
                    },
                  ),
              ],
        );

      case ReadingDnaData d:
        if (!d.hasEnoughData) return empty('Read at least 5 books to unlock your Reading DNA');
        final traits = [('Length', d.length), ('Variety', d.variety), ('Rhythm', d.rhythm), ('Time', d.time), ('Speed', d.speed)];
        return (
          tile: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('"${d.archetype}"', maxLines: 2, overflow: TextOverflow.ellipsis, style: strong),
            const SizedBox(height: 2),
            Text(_basedOn(d.booksAnalyzed), style: muted),
          ]),
          detail: (sheet) => [
                Center(child: Text('"${d.archetype}"', style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700))),
                const SizedBox(height: 12),
                for (final (i, (label, trait)) in traits.indexed)
                  _ScoreRow(label: label, score: trait.score, value: trait.label, color: _traitColors[i]),
                const SizedBox(height: 8),
                Center(child: Text(_basedOn(d.booksAnalyzed), style: muted)),
              ],
        );

      case MonthlyChallengeData d:
        final color = d.completed ? _doneGreen : null;
        return (
          tile: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(d.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: strong),
            Text(d.completed ? 'Complete!' : '${d.progress} / ${d.target}', style: d.completed ? muted.copyWith(color: _doneGreen) : muted),
            const SizedBox(height: 6),
            _Bar(d.fraction, height: 8, color: color),
          ]),
          detail: (sheet) => [
                Text(d.title, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
                const SizedBox(height: 4),
                Text(d.description, style: TextStyle(fontSize: 13, color: cs.onSurfaceVariant)),
                const SizedBox(height: 12),
                _Bar(d.fraction, height: 10, color: color),
                const SizedBox(height: 6),
                Row(children: [
                  Text('${d.progress} / ${d.target}', style: muted),
                  const Spacer(),
                  if (d.completed) Text('Complete!', style: muted.copyWith(color: _doneGreen, fontWeight: FontWeight.w600)),
                ]),
              ],
        );

      case HighlightOfTheDayData d:
        return (
          tile: Text('"${d.text}"',
              maxLines: 3, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12, height: 1.4, fontStyle: FontStyle.italic)),
          detail: (sheet) => [
                Container(
                  padding: const EdgeInsets.only(left: 12),
                  decoration: BoxDecoration(border: Border(left: BorderSide(color: cs.primary.withValues(alpha: 0.4), width: 2))),
                  child: Text('"${d.text}"', style: const TextStyle(fontSize: 14, height: 1.5, fontStyle: FontStyle.italic)),
                ),
                const SizedBox(height: 12),
                _BookRow(source: source, book: d.book, subtitle: d.chapterTitle ?? '', onTap: () => open(sheet, d.book.bookId)),
              ],
        );

      case List<NeglectedGem> gems:
        if (gems.isEmpty) return empty('All your top-rated books have been read!');
        Widget rating(NeglectedGem g) => Row(mainAxisSize: MainAxisSize.min, children: [
              const Icon(LucideIcons.star, size: 12, color: _starAmber),
              const SizedBox(width: 4),
              Flexible(child: Text('${_trim(g.rating)}/5 · ${g.waitingDays}d waiting', maxLines: 1, overflow: TextOverflow.ellipsis, style: muted)),
            ]);
        return (
          tile: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(gems.first.book.title ?? 'Untitled', maxLines: 1, overflow: TextOverflow.ellipsis, style: strong),
            const SizedBox(height: 4),
            rating(gems.first),
            if (gems.length > 1) Padding(padding: const EdgeInsets.only(top: 4), child: Text('+${gems.length - 1} more', style: muted)),
          ]),
          detail: (sheet) => [
                for (final g in gems) _BookRow(source: source, book: g.book, below: rating(g), onTap: () => open(sheet, g.book.bookId)),
              ],
        );

      case ReadingRhythmData d:
        if (d.activeDays == 0) return empty('Start reading to see your rhythm take shape');
        return (
          tile: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            _RhythmBars(d, height: 30),
            const SizedBox(height: 6),
            Text('${d.consistencyPercent}% consistency', style: muted),
          ]),
          detail: (sheet) => [
                _RhythmBars(d, height: 110),
                const SizedBox(height: 10),
                Row(children: [
                  Expanded(child: Text('${_plural(d.activeDays, 'active day', 'active days')} · ${d.consistencyPercent}% consistency', style: muted)),
                  Text('avg ${dashboardDuration(d.avgSecondsPerDay)}/day', style: muted),
                ]),
              ],
        );

      case DiversityScoreData d:
        if (!d.hasEnoughData) return empty('Read at least 3 books to see your diversity score');
        final subs = [('Genre', d.genreScore), ('Author', d.authorScore), ('Era', d.eraScore), ('Lang', d.languageScore)];
        return (
          tile: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            _BigNumber('${d.score}', '/100'),
            const SizedBox(height: 2),
            Text(d.label, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w500, color: cs.primary)),
          ]),
          detail: (sheet) => [
                _BigNumber('${d.score}', '/100', size: 30),
                Text(d.label, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w500, color: cs.primary)),
                const SizedBox(height: 12),
                for (final (label, score) in subs) _ScoreRow(label: label, score: score),
                const SizedBox(height: 8),
                Text(_plural(d.booksAnalyzed, 'book analyzed', 'books analyzed'), style: muted),
              ],
        );

      case LibraryOverviewData d:
        if (d.totalBooks == 0) return empty('Your library is empty. Add some books to get started.');
        final stats = [
          (LucideIcons.bookOpen, _number.format(d.totalBooks), 'Books'),
          (LucideIcons.users, _number.format(d.totalAuthors), 'Authors'),
          (LucideIcons.libraryBig, _number.format(d.totalSeries), 'Series'),
          (LucideIcons.hardDrive, dashboardStorage(d.totalStorageBytes), 'Storage'),
        ];
        return (
          tile: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            _BigNumber(_number.format(d.totalBooks), 'books'),
            if (d.booksAddedThisYear > 0) Text('+${_number.format(d.booksAddedThisYear)} added this year', style: muted.copyWith(color: cs.primary)),
          ]),
          detail: (sheet) => [
                for (final (icon, value, label) in stats)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 5),
                    child: Row(children: [
                      Icon(icon, size: 16, color: cs.onSurfaceVariant),
                      const SizedBox(width: 10),
                      Expanded(child: Text(label, style: TextStyle(fontSize: 13, color: cs.onSurfaceVariant))),
                      Text(value, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
                    ]),
                  ),
                if (d.booksAddedThisYear > 0)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text('+${_number.format(d.booksAddedThisYear)} added this year', style: muted.copyWith(color: cs.primary)),
                  ),
              ],
        );

      case YearProjectionData d:
        final (trendIcon, trendText, trendColor) = switch (d.trend) {
          ProjectionTrend.up => (LucideIcons.trendingUp, 'Trending up', const Color(0xFF34D399)),
          ProjectionTrend.down => (LucideIcons.trendingDown, 'Trending down', const Color(0xFFF87171)),
          ProjectionTrend.stable => (LucideIcons.minus, 'Steady pace', cs.onSurfaceVariant),
        };
        final trend = Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(trendIcon, size: 14, color: trendColor),
          const SizedBox(width: 4),
          Text(trendText, style: TextStyle(fontSize: 12, color: trendColor)),
        ]);
        return (
          tile: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [_BigNumber('${d.projectedBooks}', 'books'), const SizedBox(height: 2), trend]),
          detail: (sheet) => [
                _BigNumber('${d.projectedBooks}', 'books', size: 30),
                const SizedBox(height: 4),
                trend,
                const SizedBox(height: 12),
                Text('${_number.format(d.projectedPages)} pages · ${_number.format(d.projectedHours)} hours', style: const TextStyle(fontSize: 13)),
                const SizedBox(height: 4),
                Text('${d.booksCompletedYtd} read · ${d.daysRemaining}d left', style: muted),
              ],
        );

      case LongWaitData d:
        final facts = [if (d.pageCount != null) _plural(d.pageCount!, 'page', 'pages'), if (d.genre != null) d.genre!].join(' · ');
        return (
          tile: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(d.book.title ?? 'Untitled', maxLines: 1, overflow: TextOverflow.ellipsis, style: strong),
            const SizedBox(height: 2),
            _BigNumber('${d.waitingDays}', 'days waiting', color: cs.primary),
          ]),
          detail: (sheet) => [
                _BookRow(
                  source: source,
                  book: d.book,
                  subtitle: facts,
                  below: _BigNumber('${d.waitingDays}', 'days waiting', color: cs.primary),
                  onTap: () => open(sheet, d.book.bookId),
                ),
              ],
        );

      case UpcomingReleasesData d:
        if (d.items.isEmpty) return empty('Nothing you follow comes out this Tuesday.');
        final day = dashboardReleaseDay(d.date, DateTime.now());
        final shown = d.items.take(3).toList();
        final more = d.total > shown.length ? d.total - shown.length : d.items.length - shown.length;
        return (
          tile: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              for (final item in shown)
                Padding(padding: const EdgeInsets.only(right: 6), child: _Cover(source: source, url: item.coverUrl, title: item.title, width: 26)),
              if (more > 0) Flexible(child: Text('+$more more', maxLines: 1, overflow: TextOverflow.ellipsis, style: muted)),
            ]),
            if (day.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 4), child: Text(day, style: muted.copyWith(color: cs.primary))),
          ]),
          detail: (sheet) => [
                if (day.isNotEmpty) Padding(padding: const EdgeInsets.only(bottom: 8), child: Text(day, style: muted.copyWith(color: cs.primary))),
                for (final item in d.items)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Row(children: [
                      _Cover(source: source, url: item.coverUrl, title: item.title, width: 30),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(item.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: strong),
                          if (item.authors.isNotEmpty) Text(item.authors.join(', '), maxLines: 1, overflow: TextOverflow.ellipsis, style: muted),
                        ]),
                      ),
                      if (item.ebook) Padding(padding: const EdgeInsets.only(left: 6), child: Icon(LucideIcons.bookOpen, size: 14, color: cs.onSurfaceVariant)),
                      if (item.audiobook) Padding(padding: const EdgeInsets.only(left: 6), child: Icon(LucideIcons.headphones, size: 14, color: cs.onSurfaceVariant)),
                      if (item.requested) Padding(padding: const EdgeInsets.only(left: 6), child: Text('Requested', style: muted.copyWith(color: cs.primary))),
                    ]),
                  ),
                if (source.openNewReleases != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 10),
                    child: SizedBox(
                      width: double.infinity,
                      child: FilledButton.tonal(
                        onPressed: () {
                          Navigator.of(sheet).pop();
                          source.openNewReleases!(context);
                        },
                        child: Text(d.moreCount > 0 ? '${d.moreCount} more on New Releases' : 'Open New Releases'),
                      ),
                    ),
                  ),
              ],
        );
    }

    return switch (type) {
      DashboardWidgetType.highlightOfTheDay => empty('Highlight passages while reading to see them here'),
      DashboardWidgetType.longWait => empty("No books waiting. You've started everything!"),
      _ => empty('Nothing to show yet'),
    };
  }
}

String _basedOn(int books) => 'Based on ${_plural(books, 'book', 'books')}';
String _trim(double v) => v == v.roundToDouble() ? '${v.round()}' : v.toStringAsFixed(1);

class _Heading extends StatelessWidget {
  final IconData icon;
  final String title;
  final bool small;
  const _Heading({required this.icon, required this.title, this.small = false});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Row(children: [
      Icon(icon, size: small ? 14 : 16, color: cs.primary),
      SizedBox(width: small ? 6 : 8),
      Flexible(
        child: Text(title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: small ? 12.5 : 15, fontWeight: FontWeight.w600, color: cs.onSurface)),
      ),
    ]);
  }
}

class _Note extends StatelessWidget {
  final String text;
  const _Note(this.text);

  @override
  Widget build(BuildContext context) =>
      Text(text, style: TextStyle(fontSize: 11.5, height: 1.35, color: Theme.of(context).colorScheme.onSurfaceVariant));
}

class _Skeleton extends StatelessWidget {
  const _Skeleton();

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.08);
    Widget bar(double width) => Container(
        width: width, height: 10, margin: const EdgeInsets.only(bottom: 8), decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(5)));
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [bar(90), bar(56)]);
  }
}

class _BigNumber extends StatelessWidget {
  final String number;
  final String label;
  final double size;
  final Color? color;
  const _BigNumber(this.number, this.label, {this.size = 22, this.color});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
      Text(number, style: TextStyle(fontSize: size, height: 1.1, fontWeight: FontWeight.w700, color: color ?? cs.onSurface)),
      const SizedBox(width: 6),
      Flexible(child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant))),
    ]);
  }
}

class _Bar extends StatelessWidget {
  final double fraction;
  final double height;
  final Color? color;
  const _Bar(this.fraction, {this.height = 6, this.color});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return ClipRRect(
      borderRadius: BorderRadius.circular(height / 2),
      child: LinearProgressIndicator(
        value: fraction.clamp(0, 1).toDouble(),
        minHeight: height,
        backgroundColor: cs.onSurface.withValues(alpha: 0.1),
        color: color ?? cs.primary,
      ),
    );
  }
}

class _ProgressLine extends StatelessWidget {
  final double fraction;
  final String label;
  const _ProgressLine(this.fraction, this.label);

  @override
  Widget build(BuildContext context) => Row(children: [
        Expanded(child: _Bar(fraction)),
        const SizedBox(width: 6),
        Text(label, style: TextStyle(fontSize: 11, color: Theme.of(context).colorScheme.onSurfaceVariant)),
      ]);
}

class _ScoreRow extends StatelessWidget {
  final String label;
  final int score;
  final String? value;
  final Color? color;
  const _ScoreRow({required this.label, required this.score, this.value, this.color});

  @override
  Widget build(BuildContext context) {
    final muted = TextStyle(fontSize: 11.5, color: Theme.of(context).colorScheme.onSurfaceVariant);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(children: [
        SizedBox(width: 52, child: Text(label, textAlign: TextAlign.right, style: muted)),
        const SizedBox(width: 10),
        Expanded(child: _Bar(score / 100, color: color)),
        if (value != null) ...[const SizedBox(width: 10), SizedBox(width: 84, child: Text(value!, maxLines: 1, overflow: TextOverflow.ellipsis, style: muted))],
      ]),
    );
  }
}

class _StreakBanner extends StatelessWidget {
  final ReadingStreakData data;
  const _StreakBanner(this.data);

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final muted = TextStyle(fontSize: 11, color: cs.onSurfaceVariant);
    return Row(children: [
      Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const _Heading(icon: LucideIcons.flame, title: 'Reading Streak'),
          const SizedBox(height: 8),
          Row(children: [
            const Icon(LucideIcons.flame, size: 22, color: _flameOrange),
            const SizedBox(width: 6),
            Text('${data.currentStreak}',
                key: const Key('dashboard-streak-count'), style: const TextStyle(fontSize: 30, height: 1, fontWeight: FontWeight.w700)),
            const SizedBox(width: 8),
            Flexible(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(data.currentStreak == 1 ? 'day streak' : 'days streak', style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant)),
                Row(mainAxisSize: MainAxisSize.min, children: [
                  Icon(LucideIcons.trophy, size: 11, color: cs.onSurfaceVariant),
                  const SizedBox(width: 4),
                  Flexible(child: Text('Best: ${_plural(data.longestStreak, 'day', 'days')}', maxLines: 1, overflow: TextOverflow.ellipsis, style: muted)),
                ]),
              ]),
            ),
          ]),
        ]),
      ),
      Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
        Row(mainAxisSize: MainAxisSize.min, children: [
          for (final (i, on) in data.lastSevenDays.indexed)
            Container(
              key: Key('dashboard-streak-day-$i'),
              width: 12,
              height: 12,
              margin: const EdgeInsets.only(left: 6),
              decoration: BoxDecoration(shape: BoxShape.circle, color: on ? cs.primary : cs.onSurface.withValues(alpha: 0.12)),
            ),
        ]),
        const SizedBox(height: 6),
        Text('Last 7 days', style: muted),
      ]),
    ]);
  }
}

class _RhythmBars extends StatelessWidget {
  final ReadingRhythmData data;
  final double height;
  const _RhythmBars(this.data, {required this.height});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final max = data.maxSeconds;
    return SizedBox(
      height: height,
      child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
        for (final day in data.days)
          Expanded(
            child: Container(
              height: day.seconds > 0 && max > 0 ? (height * day.seconds / max).clamp(3, height).toDouble() : 3,
              margin: const EdgeInsets.symmetric(horizontal: 1),
              decoration: BoxDecoration(
                color: day.seconds > 0 ? cs.primary.withValues(alpha: 0.7) : cs.onSurface.withValues(alpha: 0.08),
                borderRadius: const BorderRadius.vertical(top: Radius.circular(2)),
              ),
            ),
          ),
      ]),
    );
  }
}

class _Cover extends StatelessWidget {
  final DashboardSource source;
  final String? url;
  final String title;
  final double width;
  const _Cover({required this.source, required this.url, required this.title, required this.width});

  @override
  Widget build(BuildContext context) {
    final placeholder = Container(color: Theme.of(context).colorScheme.surfaceContainerHighest);
    final link = url;
    return SizedBox(
      width: width,
      child: AspectRatio(
        aspectRatio: 2 / 3,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(3),
          child: link == null
              ? placeholder
              : CachedNetworkImage(
                  imageUrl: link,
                  fit: BoxFit.cover,
                  placeholder: (_, __) => placeholder,
                  errorWidget: (_, __, ___) => placeholder,
                ),
        ),
      ),
    );
  }
}

class _BookRow extends StatelessWidget {
  final DashboardSource source;
  final DashboardBook book;
  final String subtitle;
  final Widget? below;
  final VoidCallback? onTap;
  const _BookRow({required this.source, required this.book, this.subtitle = '', this.below, this.onTap});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final placeholder = Container(color: cs.surfaceContainerHighest);
    final url = book.hasCover ? source.coverUrl(book.bookId) : null;
    return InkWell(
      onTap: source.openBook == null ? null : onTap,
      borderRadius: BorderRadius.circular(8),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(children: [
          SizedBox(
            width: 40,
            child: AspectRatio(
              aspectRatio: 2 / 3,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: url == null
                    ? placeholder
                    : CachedNetworkImage(
                        imageUrl: url,
                        cacheKey: source.cacheScope == null ? null : '${source.cacheScope}|$url|${book.coverVersion ?? ''}',
                        httpHeaders: source.headers,
                        fit: BoxFit.cover,
                        placeholder: (_, __) => placeholder,
                        errorWidget: (_, __, ___) => placeholder,
                      ),
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(book.title ?? 'Untitled', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600)),
              if (subtitle.isNotEmpty)
                Text(subtitle, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant)),
              if (below != null) Padding(padding: const EdgeInsets.only(top: 6), child: below),
            ]),
          ),
        ]),
      ),
    );
  }
}

/// The yearly goal, typed in and saved where the website keeps it.
class _GoalEditor extends StatefulWidget {
  final int? goal;
  final Future<void> Function(int books) save;
  const _GoalEditor({required this.goal, required this.save});

  @override
  State<_GoalEditor> createState() => _GoalEditorState();
}

class _GoalEditorState extends State<_GoalEditor> {
  late final _text = TextEditingController(text: widget.goal == null ? '' : '${widget.goal}');
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving) return;
    final books = int.tryParse(_text.text.trim());
    if (books == null || books < 1 || books > 999) {
      setState(() => _error = 'Enter a number from 1 to 999');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await widget.save(books);
      if (mounted) Navigator.of(context).pop();
    } catch (_) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = 'Could not save the goal. Check your connection and try again.';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Expanded(
          child: TextField(
            key: const Key('dashboard-goal-field'),
            controller: _text,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(3)],
            decoration: InputDecoration(labelText: 'Books per year', errorText: _error, isDense: true, border: const OutlineInputBorder()),
            onSubmitted: (_) => _save(),
          ),
        ),
        const SizedBox(width: 12),
        FilledButton(
          key: const Key('dashboard-goal-save'),
          onPressed: _saving ? null : _save,
          child: Text(widget.goal == null ? 'Set goal' : 'Save'),
        ),
      ]);
}
