import 'package:flutter/material.dart';

import '../brand/title_font.dart';
import '../site_icons.dart';
import 'new_releases.dart';
import 'new_releases_screen.dart';
import 'release_store_badges.dart';

/// New Releases as a month calendar, like the website's: a number on each day
/// with books, and the chosen day's books listed underneath.
class ReleaseCalendar extends StatefulWidget {
  final List<NewRelease> items;
  final String defaultFormat;
  final Set<int> busy;
  final DateTime? today;
  final String amazonDomain;
  final StoreIcons? icons;
  final void Function(NewRelease, List<String>) onRequest;
  final void Function(NewRelease, bool) onHide;
  final void Function(NewRelease, MatchedFollow) onUnfollow;

  const ReleaseCalendar({
    super.key,
    required this.items,
    required this.defaultFormat,
    required this.onRequest,
    required this.onHide,
    required this.onUnfollow,
    this.busy = const {},
    this.today,
    this.amazonDomain = 'amazon.com',
    this.icons,
  });

  @override
  State<ReleaseCalendar> createState() => _ReleaseCalendarState();
}

class _ReleaseCalendarState extends State<ReleaseCalendar> {
  late final DateTime _today = _dateOnly(widget.today ?? DateTime.now());
  late DateTime _month = DateTime(_today.year, _today.month);
  late DateTime _selected = _today;

  static DateTime _dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);

  void _shiftMonth(int by) => setState(() => _month = DateTime(_month.year, _month.month + by));

  void _previous() => _shiftMonth(-1);

  void _next() => _shiftMonth(1);

  void _goToToday() => setState(() {
    _month = DateTime(_today.year, _today.month);
    _selected = _today;
  });

  void _select(DateTime day) => setState(() {
    _selected = day;
    if (day.month != _month.month || day.year != _month.year) _month = DateTime(day.year, day.month);
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final loc = MaterialLocalizations.of(context);
    final firstDay = loc.firstDayOfWeekIndex;
    final byDay = calendarEntries(widget.items);
    final weeks = monthGrid(_month, firstDay);
    final selected = byDay[dayKey(_selected)] ?? const <CalendarEntry>[];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(monthLabel(_month), style: tt.sectionTitle?.copyWith(fontWeight: FontWeight.w600)),
            ),
            OutlinedButton(
              style: OutlinedButton.styleFrom(visualDensity: VisualDensity.compact),
              onPressed: _goToToday,
              child: const Text('Today'),
            ),
            IconButton(tooltip: 'Previous month', icon: const Icon(SiteIcons.chevronLeft), onPressed: _previous),
            IconButton(tooltip: 'Next month', icon: const Icon(SiteIcons.chevronRight), onPressed: _next),
          ],
        ),
        const SizedBox(height: 6),
        Card(
          margin: EdgeInsets.zero,
          clipBehavior: Clip.antiAlias,
          child: Column(
            children: [
              Container(
                color: cs.surfaceContainerHighest.withValues(alpha: 0.5),
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Row(
                  children: [
                    for (var i = 0; i < 7; i++)
                      Expanded(
                        child: Text(
                          loc.narrowWeekdays[(firstDay + i) % 7],
                          textAlign: TextAlign.center,
                          style: tt.labelSmall?.copyWith(color: cs.onSurfaceVariant, fontWeight: FontWeight.w700),
                        ),
                      ),
                  ],
                ),
              ),
              for (final week in weeks)
                Row(
                  children: [
                    for (final day in week)
                      Expanded(
                        child: _DayCell(
                          day: day,
                          count: byDay[dayKey(day)]?.length ?? 0,
                          inMonth: day.month == _month.month,
                          isToday: day == _today,
                          isSelected: day == _selected,
                          onTap: _select,
                        ),
                      ),
                  ],
                ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 16, 4, 8),
          child: Text(
            fullDayLabel(_selected).toUpperCase(),
            style: tt.labelMedium?.copyWith(
              color: cs.onSurfaceVariant,
              fontWeight: FontWeight.w700,
              letterSpacing: 1.2,
            ),
          ),
        ),
        if (selected.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Text('Nothing comes out this day.', style: tt.bodyMedium?.copyWith(color: cs.onSurfaceVariant)),
          )
        else
          Card(
            margin: EdgeInsets.zero,
            clipBehavior: Clip.antiAlias,
            child: Column(
              children: [
                for (var i = 0; i < selected.length; i++) ...[
                  if (i > 0) Divider(height: 1, color: cs.outlineVariant.withValues(alpha: 0.6)),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 10, 12, 0),
                    child: Row(
                      children: [
                        for (final f in selected[i].formats) ...[
                          Icon(
                            f == 'audiobook' ? SiteIcons.headphones : SiteIcons.bookOpen,
                            size: 14,
                            color: cs.primary,
                          ),
                          const SizedBox(width: 4),
                        ],
                        Text(
                          '${selected[i].formatLabel} out this day',
                          style: tt.labelMedium?.copyWith(color: cs.primary, fontWeight: FontWeight.w600),
                        ),
                      ],
                    ),
                  ),
                  NewReleaseRow(
                    item: selected[i].item,
                    defaultFormat: widget.defaultFormat,
                    busy: widget.busy.contains(selected[i].item.id),
                    today: widget.today,
                    amazonDomain: widget.amazonDomain,
                    icons: widget.icons,
                    onRequest: widget.onRequest,
                    onHide: widget.onHide,
                    onUnfollow: widget.onUnfollow,
                  ),
                ],
              ],
            ),
          ),
      ],
    );
  }
}

class _DayCell extends StatelessWidget {
  final DateTime day;
  final int count;
  final bool inMonth;
  final bool isToday;
  final bool isSelected;
  final ValueChanged<DateTime> onTap;

  const _DayCell({
    required this.day,
    required this.count,
    required this.inMonth,
    required this.isToday,
    required this.isSelected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final label = '${fullDayLabel(day)}${count > 0 ? ', $count book${count == 1 ? '' : 's'}' : ''}';
    return Semantics(
      button: true,
      selected: isSelected,
      label: label,
      excludeSemantics: true,
      child: Material(
        color: isSelected
            ? cs.primary.withValues(alpha: 0.12)
            : inMonth
            ? Colors.transparent
            : cs.surfaceContainerHighest.withValues(alpha: 0.3),
        child: InkWell(
          onTap: () => onTap(day),
          child: Container(
            height: 56,
            decoration: BoxDecoration(
              border: Border(
                top: BorderSide(color: cs.outlineVariant.withValues(alpha: 0.5)),
                right: BorderSide(color: cs.outlineVariant.withValues(alpha: 0.5)),
              ),
            ),
            padding: const EdgeInsets.only(top: 4),
            child: Column(
              children: [
                Container(
                  width: 26,
                  height: 26,
                  alignment: Alignment.center,
                  decoration: isToday ? BoxDecoration(color: cs.primary, shape: BoxShape.circle) : null,
                  child: Text(
                    '${day.day}',
                    style: tt.bodySmall?.copyWith(
                      color: isToday
                          ? cs.onPrimary
                          : inMonth
                          ? cs.onSurface
                          : cs.onSurfaceVariant.withValues(alpha: 0.6),
                      fontWeight: isToday ? FontWeight.w700 : null,
                    ),
                  ),
                ),
                if (count > 0)
                  Container(
                    margin: const EdgeInsets.only(top: 3),
                    constraints: const BoxConstraints(minWidth: 18),
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3.5),
                    decoration: BoxDecoration(color: cs.primary, borderRadius: BorderRadius.circular(9)),
                    child: Text(
                      '$count',
                      textAlign: TextAlign.center,
                      style: tt.labelSmall?.copyWith(color: cs.onPrimary, fontWeight: FontWeight.w700, height: 1),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
