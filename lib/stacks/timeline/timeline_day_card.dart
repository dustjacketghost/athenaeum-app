import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../widgets/stats_tints.dart';
import 'timeline_controller.dart';
import 'timeline_models.dart';
import 'timeline_time.dart';
import 'timeline_widgets.dart';

/// One day: its total, its sittings, and what else happened on it.
class TimelineDayCard extends StatelessWidget {
  final TimelineController timeline;
  final TimelineClock clock;
  final String day;

  /// Lines the calendar expects, so the card is about as tall before it loads.
  final int lines;
  final void Function(TimelineSitting sitting, String day) onOpen;
  final Future<void> Function(String day) onMore;

  const TimelineDayCard({
    super.key,
    required this.timeline,
    required this.clock,
    required this.day,
    required this.lines,
    required this.onOpen,
    required this.onMore,
  });

  String _title(int bookId) => timeline.books[bookId]?.title ?? 'Untitled';

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final data = timeline.days[day];
    final known = timeline.has(day);
    return TimelineCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _heading(cs, data, known: known),
          if (data != null)
            ..._lines(context, data)
          else if (known && timeline.dayFailed(day))
            _failed(cs)
          else if (known)
            for (var i = 0; i < lines.clamp(1, 6); i++) _placeholder(cs),
        ],
      ),
    );
  }

  Widget _heading(ColorScheme cs, TimelineDay? data, {required bool known}) {
    const strong = TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, fontFeatures: tabular);
    final seconds = data?.seconds ?? 0;
    return Container(
      constraints: const BoxConstraints(minHeight: 40),
      color: cs.surfaceContainerHigh.withValues(alpha: 0.7),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      child: Row(
        children: [
          Expanded(
            child: Semantics(
              header: true,
              child: Text(
                dayHeading(day, timeline.calendar?.today ?? day),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: strong,
              ),
            ),
          ),
          if (data != null && data.listeningSeconds >= 1 && data.readingSeconds >= 1) ...[
            SizedBox(
              width: 54,
              child: ListenReadBar(listening: data.listeningSeconds, reading: data.readingSeconds, height: 5),
            ),
            const SizedBox(width: 10),
          ],
          if (seconds >= 1)
            Text(timelineLength(seconds), style: strong)
          else if (data != null || !known)
            Text('No reading time', style: TextStyle(fontSize: 12.5, color: cs.onSurfaceVariant)),
        ],
      ),
    );
  }

  Widget _failed(ColorScheme cs) => Padding(
    padding: const EdgeInsetsDirectional.only(start: 14, end: 6),
    child: Row(
      children: [
        Expanded(
          child: Text('This day could not be loaded.', style: TextStyle(fontSize: 13, color: cs.onSurfaceVariant)),
        ),
        TextButton(onPressed: timeline.retry, child: const Text('Try again')),
      ],
    ),
  );

  Widget _placeholder(ColorScheme cs) {
    Widget bar(double? width, double height, [double radius = 4]) => Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: cs.onSurface.withValues(alpha: 0.07),
        borderRadius: BorderRadius.circular(radius),
      ),
    );
    return SizedBox(
      height: 66,
      child: Padding(
        padding: const EdgeInsetsDirectional.only(start: 76, end: 14),
        child: Row(
          children: [
            bar(44, 44, 5),
            const SizedBox(width: 10),
            Expanded(child: bar(null, 12)),
            const SizedBox(width: 60),
            bar(36, 12),
          ],
        ),
      ),
    );
  }

  List<Widget> _lines(BuildContext context, TimelineDay data) {
    final cs = Theme.of(context).colorScheme;
    final full = timeline.fullDays[day];
    final sittings = full?.sittings ?? data.sittings;
    final more = data.more;
    final brief = data.brief;
    return [
      for (final (i, s) in sittings.indexed)
        TimelineSittingRow(
          sitting: s,
          book: timeline.books[s.bookId],
          clock: clock,
          first: i == 0,
          last: i == sittings.length - 1,
          onTap: () => onOpen(s, day),
        ),
      if (more != null)
        full == null
            ? _TimelineLine(
                icon: LucideIcons.layers,
                text: [
                  (text: 'Show ', strong: false),
                  (text: plural(more.sittings, 'more sitting'), strong: true),
                  if (more.ended > 0) (text: ', ${more.ended} finished', strong: false),
                ],
                end: timelineLength(more.seconds),
                open: false,
                onTap: () => onMore(day),
              )
            : _TimelineLine(
                icon: LucideIcons.layers,
                text: const [(text: 'Show fewer', strong: false)],
                open: true,
                onTap: () => timeline.foldDay(day),
              ),
      if (data.removedSeconds > 0)
        _TimelineLine(
          icon: Icons.menu_book_rounded,
          text: const [(text: 'Reading from a removed book', strong: false)],
          end: timelineLength(data.removedSeconds),
        ),
      for (final (i, entry) in data.journal.indexed)
        _TimelineLine(
          icon: LucideIcons.notebookPen,
          text: [(text: '${_title(entry.bookId)}  ', strong: true), (text: entry.body, strong: false)],
          lines: timeline.isOpen('$day/journal/$i') ? null : 2,
          onTap: () => timeline.toggle('$day/journal/$i'),
        ),
      for (final entry in data.highlights) ...[
        _fold(
          'highlights/${entry.bookId}',
          icon: LucideIcons.highlighter,
          text: [
            (text: '${plural(entry.count, 'highlight')} in ', strong: false),
            (text: _title(entry.bookId), strong: true),
          ],
        ),
        if (timeline.isOpen('$day/highlights/${entry.bookId}'))
          Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(60, 0, 14, 10),
            child: TimelineHighlights(entry.highlights, count: entry.count),
          ),
      ],
      ..._milestones(context, data),
      if (data.achievements.length == 1)
        _TimelineLine(
          icon: LucideIcons.trophy,
          color: readAwardColor(cs),
          text: [(text: 'Earned ', strong: false), (text: data.achievements.single.name, strong: true)],
        )
      else if (data.achievements.isNotEmpty) ...[
        _fold(
          'awards',
          icon: LucideIcons.trophy,
          color: readAwardColor(cs),
          text: [
            (text: 'Earned ', strong: false),
            (text: plural(data.achievements.length, 'achievement'), strong: true),
          ],
        ),
        if (timeline.isOpen('$day/awards'))
          for (final a in data.achievements) _Small(text: a.name, end: a.description),
      ],
      if (brief != null) ...[
        _fold(
          'brief',
          icon: LucideIcons.eye,
          text: [
            if (timeline.filters.bookId != null)
              (
                text: brief.sittings.length == 1
                    ? 'Opened briefly'
                    : 'Opened briefly ${plural(brief.sittings.length, 'time')}',
                strong: false,
              )
            else ...[
              (text: sittings.isEmpty && data.removedSeconds <= 0 ? 'Opened ' : 'Also opened ', strong: false),
              (text: plural(brief.books, 'book'), strong: true),
              (text: ' briefly', strong: false),
            ],
          ],
          end: timelineLength(brief.seconds),
        ),
        if (timeline.isOpen('$day/brief'))
          for (final s in brief.sittings)
            _Small(
              text: _title(s.bookId),
              end: [?s.milestone?.verb, clock.time(s.startedAt), timelineLength(s.seconds)].join(' \u00b7 '),
              onTap: () => onOpen(s, day),
            ),
      ],
    ];
  }

  /// Reads that began or ended on a day with no sitting to carry them. More
  /// than three of a kind share one line.
  List<Widget> _milestones(BuildContext context, TimelineDay data) {
    String title(TimelineMilestone m) => timeline.books[m.bookId]?.title ?? m.title ?? 'Untitled';
    String days(TimelineMilestone m) => m.kind == TimelineMilestoneKind.started || m.days == null
        ? ''
        : m.days == 1
        ? 'in one day'
        : 'in ${m.days} days';
    return [
      for (final kind in TimelineMilestoneKind.values)
        if (data.milestones.where((m) => m.kind == kind).toList() case final found when found.isNotEmpty)
          if (found.length > 3) ...[
            _fold(
              kind.name,
              icon: timelineMilestoneIcon(kind),
              color: timelineMilestoneColor(context, kind),
              text: [
                (text: '${TimelineMilestone(kind: kind).verb} ', strong: false),
                (text: plural(found.length, 'book'), strong: true),
              ],
            ),
            if (timeline.isOpen('$day/${kind.name}'))
              for (final m in found) _Small(text: title(m), end: days(m)),
          ] else
            for (final m in found)
              _TimelineLine(
                icon: timelineMilestoneIcon(kind),
                color: timelineMilestoneColor(context, kind),
                text: [
                  (text: '${TimelineMilestone(kind: kind).verb} ', strong: false),
                  (text: title(m), strong: true),
                  if (kind == TimelineMilestoneKind.started && m.earlierReads > 0) (text: ' again', strong: false),
                ],
                end: days(m),
              ),
    ];
  }

  Widget _fold(String key, {required IconData icon, required List<_Words> text, String end = '', Color? color}) =>
      _TimelineLine(
        icon: icon,
        color: color,
        text: text,
        end: end,
        open: timeline.isOpen('$day/$key'),
        onTap: () => timeline.toggle('$day/$key'),
      );
}

Color readAwardColor(ColorScheme cs) => StatsTints(cs).of(StatTint.best) ?? cs.onSurface;

typedef _Words = ({String text, bool strong});

/// Something about the day that isn't a sitting, on one line.
class _TimelineLine extends StatelessWidget {
  final IconData icon;
  final Color? color;
  final List<_Words> text;
  final String end;

  /// Set when there is more to unfold.
  final bool? open;
  final int? lines;
  final VoidCallback? onTap;
  const _TimelineLine({
    required this.icon,
    required this.text,
    this.color,
    this.end = '',
    this.open,
    this.lines = 2,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final open = this.open;
    return Semantics(
      expanded: open,
      button: onTap != null,
      child: InkWell(
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 44),
          padding: const EdgeInsetsDirectional.fromSTEB(28, 8, 14, 8),
          child: Row(
            children: [
              Icon(icon, size: 16, color: color ?? cs.onSurfaceVariant),
              const SizedBox(width: 16),
              Expanded(
                child: Text.rich(
                  TextSpan(
                    children: [
                      for (final t in text)
                        TextSpan(
                          text: t.text,
                          style: t.strong ? TextStyle(fontWeight: FontWeight.w600, color: cs.onSurface) : null,
                        ),
                    ],
                  ),
                  maxLines: lines,
                  overflow: lines == null ? null : TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 13, height: 1.35, color: cs.onSurfaceVariant),
                ),
              ),
              if (end.isNotEmpty) ...[
                const SizedBox(width: 8),
                Text(
                  end,
                  style: TextStyle(fontSize: 12.5, color: cs.onSurfaceVariant, fontFeatures: tabular),
                ),
              ],
              if (open != null) ...[
                const SizedBox(width: 4),
                Icon(
                  open ? Icons.expand_less_rounded : Icons.expand_more_rounded,
                  size: 18,
                  color: cs.onSurfaceVariant,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// One entry of an unfolded line.
class _Small extends StatelessWidget {
  final String text;
  final String end;
  final VoidCallback? onTap;
  const _Small({required this.text, required this.end, this.onTap});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return InkWell(
      onTap: onTap,
      child: Container(
        constraints: BoxConstraints(minHeight: onTap == null ? 32 : 44),
        padding: const EdgeInsetsDirectional.fromSTEB(60, 4, 14, 4),
        child: Row(
          children: [
            Flexible(
              flex: 3,
              fit: FlexFit.tight,
              child: Text(text, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13)),
            ),
            if (end.isNotEmpty) ...[
              const SizedBox(width: 8),
              Flexible(
                flex: 4,
                child: Text(
                  end,
                  textAlign: TextAlign.end,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant, fontFeatures: tabular),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class TimelineHighlights extends StatelessWidget {
  final List<TimelineHighlight> highlights;

  /// All there are; the server sends the first ones.
  final int count;
  const TimelineHighlights(this.highlights, {super.key, required this.count});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final dim = TextStyle(fontSize: 12, height: 1.35, color: cs.onSurfaceVariant);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final h in highlights)
          Container(
            margin: const EdgeInsets.only(bottom: 8),
            padding: const EdgeInsetsDirectional.only(start: 10),
            decoration: BoxDecoration(
              border: BorderDirectional(start: BorderSide(color: cs.primary.withValues(alpha: 0.6), width: 3)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  h.text.isEmpty ? 'Highlight without text' : h.text,
                  style: const TextStyle(fontSize: 13, height: 1.4),
                ),
                if (h.note case final note?) Text(note, style: dim),
              ],
            ),
          ),
        if (count > highlights.length) Text('${count - highlights.length} more', style: dim),
      ],
    );
  }
}
