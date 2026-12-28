import 'package:flutter/material.dart';

import '../../widgets/stats_tints.dart';
import '../brand/title_font.dart';
import 'timeline_controller.dart';
import 'timeline_models.dart';
import 'timeline_time.dart';
import 'timeline_widgets.dart';

/// The month's name and total. Tapping it swaps the list and the calendar;
/// over the calendar it also has arrows to the months beside it.
class TimelineMonthBar extends StatelessWidget {
  final TimelineMonth month;
  final bool open;
  final VoidCallback onTap;
  final VoidCallback? onOlder;
  final VoidCallback? onNewer;
  const TimelineMonthBar({
    super.key,
    required this.month,
    required this.open,
    required this.onTap,
    this.onOlder,
    this.onNewer,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final title = Text(
      monthTitle(month.month),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: const TextStyle(fontFamily: stacksTitleFont, fontSize: 15, fontWeight: FontWeight.w700),
    );
    final arrow = Icon(
      open ? Icons.expand_less_rounded : Icons.expand_more_rounded,
      size: 20,
      color: cs.onSurfaceVariant,
    );
    return TimelineCard(
      child: Row(
        children: [
          if (open) _step(Icons.chevron_left_rounded, 'Previous month', onOlder),
          Expanded(
            child: Semantics(
              button: true,
              expanded: open,
              hint: open ? 'Close the calendar' : 'Open the calendar',
              child: InkWell(
                onTap: onTap,
                child: Container(
                  constraints: const BoxConstraints(minHeight: 46),
                  padding: EdgeInsetsDirectional.fromSTEB(open ? 4 : 14, 8, open ? 4 : 10, 8),
                  child: Row(
                    mainAxisAlignment: open ? MainAxisAlignment.center : MainAxisAlignment.start,
                    children: open
                        ? [Flexible(child: title), const SizedBox(width: 4), arrow]
                        : [
                            Icon(Icons.calendar_month_rounded, size: 20, color: cs.primary),
                            const SizedBox(width: 10),
                            Expanded(child: title),
                            Expanded(
                              child: Text(
                                '${timelineLength(month.seconds)} \u00b7 ${plural(month.daysRead, 'day')}',
                                textAlign: TextAlign.end,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(fontSize: 12.5, color: cs.onSurfaceVariant, fontFeatures: tabular),
                              ),
                            ),
                            const SizedBox(width: 4),
                            arrow,
                          ],
                  ),
                ),
              ),
            ),
          ),
          if (open) _step(Icons.chevron_right_rounded, 'Next month', onNewer),
        ],
      ),
    );
  }

  Widget _step(IconData icon, String tooltip, VoidCallback? onTap) =>
      IconButton(tooltip: tooltip, icon: Icon(icon), onPressed: onTap);
}

/// A month of covers: each day shows the book most of its time went to.
class TimelineCalendarMonth extends StatelessWidget {
  final TimelineController timeline;
  final String month;
  final String selected;
  final ValueChanged<String> onSelect;
  const TimelineCalendarMonth({
    super.key,
    required this.timeline,
    required this.month,
    required this.selected,
    required this.onSelect,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final words = MaterialLocalizations.of(context);
    final dim = TextStyle(fontSize: 11.5, color: cs.onSurfaceVariant);
    final facts = timeline.monthOf(month);
    final start = parseDay('$month-01');
    final length = DateTime(start.year, start.month + 1, 0).day;
    final offset = (start.weekday % 7 - words.firstDayOfWeekIndex) % 7;
    final marked = {
      for (final d in timeline.calendar?.days ?? const <TimelineCalendarDay>[])
        if (d.day.startsWith(month)) d.day: d,
    };
    final today = timeline.calendar?.today ?? '';

    Widget fact(String value, String label) => Expanded(
      child: Column(
        children: [
          Text(
            value,
            maxLines: 1,
            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700, fontFeatures: tabular),
          ),
          const SizedBox(height: 1),
          Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: dim),
        ],
      ),
    );

    return Column(
      children: [
        Row(
          children: [
            fact(timelineLength(facts.seconds), 'time'),
            fact('${facts.daysRead}', facts.daysRead == 1 ? 'day' : 'days'),
            fact('${facts.books}', facts.books == 1 ? 'book' : 'books'),
            fact('${facts.finished}', 'finished'),
          ],
        ),
        const SizedBox(height: 12),
        ExcludeSemantics(
          child: Row(
            children: [
              for (var i = 0; i < 7; i++)
                Expanded(
                  child: Text(
                    words.narrowWeekdays[(words.firstDayOfWeekIndex + i) % 7],
                    textAlign: TextAlign.center,
                    style: dim.copyWith(fontSize: 11),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 4),
        for (var first = 1 - offset; first <= length; first += 7)
          Row(
            children: [
              for (var i = 0; i < 7; i++)
                // A week that has not begun yet needs no room for covers.
                Expanded(
                  child: _slot(first + i, length, marked, today, _day(first < 1 ? 1 : first).compareTo(today) > 0),
                ),
            ],
          ),
      ],
    );
  }

  Widget _slot(int number, int length, Map<String, TimelineCalendarDay> marked, String today, bool ahead) {
    if (number < 1 || number > length) return const SizedBox();
    final day = _day(number);
    return _DayCell(
      number: number,
      day: day,
      future: day.compareTo(today) > 0,
      short: ahead,
      mark: marked[day],
      data: timeline.days[day],
      books: timeline.books,
      selected: day == selected,
      onTap: () => onSelect(day),
    );
  }

  String _day(int number) => '$month-${number.toString().padLeft(2, '0')}';
}

class _DayCell extends StatelessWidget {
  final int number;
  final String day;
  final bool future;
  final bool short;
  final TimelineCalendarDay? mark;
  final TimelineDay? data;
  final Map<int, TimelineBook> books;
  final bool selected;
  final VoidCallback onTap;
  const _DayCell({
    required this.number,
    required this.day,
    required this.future,
    required this.short,
    required this.mark,
    required this.data,
    required this.books,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final main = data?.mainBook;
    final finished = data?.finishedABook ?? false;
    final height = short ? 34.0 : 62.0;
    final green = StatsTints(cs).of(StatTint.finished) ?? cs.onSurface;
    final mark = this.mark;
    return Semantics(
      button: !future,
      selected: selected,
      label: [
        shortDay(day),
        if (mark != null) mark.seconds >= 1 ? timelineLength(mark.seconds) : 'no reading time',
        if (finished) 'finished a book',
      ].join(', '),
      excludeSemantics: true,
      onTap: future ? null : onTap,
      child: Padding(
        padding: const EdgeInsets.all(2),
        child: Material(
          color: future ? Colors.transparent : cs.surfaceContainerLow,
          clipBehavior: Clip.antiAlias,
          borderRadius: BorderRadius.circular(9),
          child: InkWell(
            onTap: future ? null : onTap,
            child: Container(
              height: height,
              foregroundDecoration: BoxDecoration(
                borderRadius: BorderRadius.circular(9),
                border: selected ? Border.all(color: cs.primary, width: 2.5) : null,
              ),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  if (main != null) ...[
                    TimelineCover(
                      book: books[main.bookId],
                      listening: main.listening,
                      height: height,
                      width: double.infinity,
                      radius: 0,
                    ),
                    const DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          stops: [0, 0.42, 1],
                          colors: [Color(0xA6000000), Color(0x1A000000), Color(0x33000000)],
                        ),
                      ),
                    ),
                  ],
                  PositionedDirectional(
                    start: 6,
                    top: 4,
                    child: Text(
                      '$number',
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        // Covers often have their title right behind it.
                        shadows: main == null ? null : const [Shadow(blurRadius: 3), Shadow(blurRadius: 6)],
                        color: main != null ? Colors.white : cs.onSurfaceVariant.withValues(alpha: future ? 0.4 : 1),
                      ),
                    ),
                  ),
                  // Still on its way, or a day with only time on a removed book.
                  if (mark != null && main == null)
                    Align(
                      alignment: const Alignment(0, 0.4),
                      child: Container(
                        width: 6,
                        height: 6,
                        decoration: BoxDecoration(color: cs.primary, shape: BoxShape.circle),
                      ),
                    ),
                  if (finished)
                    PositionedDirectional(
                      end: 4,
                      bottom: 4,
                      child: CircleAvatar(
                        radius: 8,
                        backgroundColor: green,
                        child: Icon(
                          Icons.check_rounded,
                          size: 12,
                          color: ThemeData.estimateBrightnessForColor(green) == Brightness.dark
                              ? Colors.white
                              : const Color(0xFF10261A),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
