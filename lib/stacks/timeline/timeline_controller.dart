import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../services/api_service.dart';
import 'timeline_models.dart';
import 'timeline_time.dart';

sealed class TimelineRow {
  const TimelineRow();
}

class TimelineMonthRow extends TimelineRow {
  final TimelineMonth month;
  const TimelineMonthRow(this.month);
}

/// A run of quiet days.
class TimelineGapRow extends TimelineRow {
  final int days;
  const TimelineGapRow(this.days);
}

class TimelineDayRow extends TimelineRow {
  final TimelineCalendarDay day;

  /// Its place among the days, in the order shown.
  final int index;
  const TimelineDayRow(this.day, this.index);
}

/// The whole list, laid out as on the website: days, one line per run of
/// quiet days, and a heading where a month starts. Today counts as quiet only
/// once it is over. The first month has no heading, as the bar on top names it.
List<TimelineRow> timelineRows(TimelineCalendar calendar, {required bool oldestFirst}) {
  final today = calendar.today;
  final months = {for (final m in calendar.months) m.month: m};
  final days = oldestFirst ? calendar.days : calendar.days.reversed.toList();
  final rows = <TimelineRow>[];

  void gap(String from, String to) {
    final start = from == today ? addDays(from, 1) : from;
    final end = to == today ? addDays(to, -1) : to;
    if (start.compareTo(end) <= 0) rows.add(TimelineGapRow(diffDays(start, end) + 1));
  }

  String? previous = oldestFirst ? null : today;
  for (final (i, day) in days.indexed) {
    if (previous != null) {
      if (oldestFirst) {
        gap(addDays(previous, 1), addDays(day.day, -1));
      } else if (day.day.compareTo(previous) < 0) {
        // Before the first day of the list, a quiet today is not over yet.
        gap(addDays(day.day, 1), i == 0 ? today : addDays(previous, -1));
      }
    }
    final month = day.day.substring(0, 7);
    if (i > 0 && month != days[i - 1].day.substring(0, 7)) {
      rows.add(TimelineMonthRow(months[month] ?? TimelineMonth(month: month)));
    }
    rows.add(TimelineDayRow(day, i));
    previous = day.day;
  }
  if (oldestFirst && previous != null) gap(addDays(previous, 1), today);
  return rows;
}

/// The Timeline's data. The calendar names every day up front, so the list is
/// laid out at once, and the days themselves load a page at a time as they
/// come into view. A filter change keeps the old list until the new one lands.
class TimelineController extends ChangeNotifier {
  static const pageDays = 14;

  final BookOrbitApiService api;
  TimelineController(this.api);

  TimelineFilters _filters = const TimelineFilters();
  TimelineFilters get filters => _filters;

  TimelineCalendar? calendar;
  List<TimelineRow> rows = const [];
  List<TimelineCalendarDay> _ordered = const [];
  final days = <String, TimelineDay>{};

  /// Busy days with every sitting, once asked for.
  final fullDays = <String, TimelineDay>{};
  final books = <int, TimelineBook>{};
  bool loading = true;
  bool failed = false;

  /// The folded lines the reader opened.
  final _open = <String>{};
  bool isOpen(String key) => _open.contains(key);
  void toggle(String key) {
    if (!_open.remove(key)) _open.add(key);
    _changed();
  }

  final _asked = <int>{};
  final _onTheWay = <int>{};

  /// While the calendar is read, its pages can still change places.
  bool _readingCalendar = false;
  final _failedPages = <int>{};
  int _generation = 0;
  bool _gone = false;

  /// Counts the lists that came in, so the page can go back to the top.
  int lists = 0;

  Map<String, int> _indexOf = const {};
  bool has(String day) => _indexOf.containsKey(day);
  bool dayFailed(String day) => _failedPages.contains((_indexOf[day] ?? 0) ~/ pageDays);

  TimelineMonth monthOf(String month) =>
      calendar?.months.where((m) => m.month == month).firstOrNull ?? TimelineMonth(month: month);

  /// The books read lately, the last one first.
  List<TimelineBook> get recentBooks {
    final seen = <int>{};
    final loaded = days.values.toList()..sort((a, b) => b.day.compareTo(a.day));
    for (final d in loaded) {
      for (final s in [...d.sittings, ...?d.brief?.sittings]) {
        seen.add(s.bookId);
      }
    }
    return [for (final id in seen.take(8)) ?books[id]];
  }

  Future<void> load([TimelineFilters? next]) async {
    final wanted = next ?? _filters;
    final generation = ++_generation;
    _filters = wanted;
    loading = true;
    failed = false;
    _readingCalendar = true;
    _changed();
    try {
      final (cal, first) = await (
        api.stacksTimelineCalendar(wanted),
        api.stacksTimelineDays(wanted, limit: pageDays),
      ).wait;
      if (generation != _generation) return;
      _useCalendar(cal);
      days.clear();
      fullDays.clear();
      books.clear();
      _asked.clear();
      _onTheWay.clear();
      _failedPages.clear();
      _keep(first.days, first.books);
      if (_daysOfPage(0).every((d) => days.containsKey(d.day))) _asked.add(0);
      lists++;
    } catch (e) {
      debugPrint('[Stacks] timeline: $e');
      if (generation != _generation) return;
      calendar = null;
      rows = const [];
      failed = true;
    }
    loading = _readingCalendar = false;
    _changed();
  }

  /// Reads again after a change, keeping what is on screen until its page is
  /// back. False when the server didn't answer.
  Future<bool> refresh() async {
    if (calendar == null || loading) {
      await load();
      return !failed;
    }
    final generation = ++_generation;
    final shown = [..._asked];
    // Their answers no longer count.
    final cutShort = [..._onTheWay];
    _onTheWay.clear();
    _readingCalendar = true;
    try {
      final cal = await api.stacksTimelineCalendar(_filters);
      if (generation != _generation) return true;
      _useCalendar(cal);
      days.removeWhere((day, _) => !has(day));
      fullDays.removeWhere((day, _) => !has(day));
    } catch (e) {
      debugPrint('[Stacks] timeline refresh: $e');
      if (generation != _generation) return true;
      _asked.removeAll(cutShort);
      _readingCalendar = false;
      _changed();
      return false;
    }
    _readingCalendar = false;
    _asked.clear();
    _failedPages.clear();
    _changed();
    await Future.wait([
      for (final page in shown) _loadPage(page),
      for (final day in fullDays.keys.toList()) loadFullDay(day, again: true),
    ]);
    return true;
  }

  void _useCalendar(TimelineCalendar cal) {
    calendar = cal;
    _ordered = _filters.oldestFirst ? cal.days : cal.days.reversed.toList();
    _indexOf = {for (final (i, d) in _ordered.indexed) d.day: i};
    rows = timelineRows(cal, oldestFirst: _filters.oldestFirst);
  }

  Iterable<TimelineCalendarDay> _daysOfPage(int page) => _ordered.skip(page * pageDays).take(pageDays);

  void _keep(List<TimelineDay> found, List<TimelineBook> named) {
    for (final d in found) {
      days[d.day] = d;
    }
    for (final b in named) {
      books[b.id] = b;
    }
  }

  /// Asks for a day that came into view, with the days around it.
  void need(String day) {
    if (_readingCalendar) return;
    final page = (_indexOf[day] ?? -pageDays) ~/ pageDays;
    if (page >= 0 && !_failedPages.contains(page)) unawaited(_loadPage(page));
  }

  void needMonth(String month) {
    for (final d in calendar?.days ?? const <TimelineCalendarDay>[]) {
      if (d.day.startsWith(month)) need(d.day);
    }
  }

  /// A day can be gone by the time its page is asked for, so trying again
  /// reads the calendar too.
  Future<void> retry() => refresh();

  Future<void> _loadPage(int page) async {
    if (!_asked.add(page)) return;
    final generation = _generation;
    final wanted = {for (final d in _daysOfPage(page)) d.day};
    if (wanted.isEmpty) return;
    _onTheWay.add(page);
    final last = wanted.last;
    var cursor = page == 0 ? null : _ordered[page * pageDays - 1].day;
    try {
      // An answer can hold fewer days than asked for and still not be the end.
      do {
        final res = await api.stacksTimelineDays(_filters, cursor: cursor, limit: pageDays);
        if (generation != _generation) return;
        _keep(res.days, res.books);
        wanted.removeAll([for (final d in res.days) d.day]);
        cursor = res.nextCursor;
      } while (wanted.isNotEmpty &&
          cursor != null &&
          (_filters.oldestFirst ? cursor.compareTo(last) < 0 : cursor.compareTo(last) > 0));
      if (wanted.isNotEmpty) throw StateError('days missing: $wanted');
    } catch (e) {
      debugPrint('[Stacks] timeline days: $e');
      if (generation != _generation) return;
      _asked.remove(page);
      _failedPages.add(page);
    }
    _onTheWay.remove(page);
    _changed();
  }

  /// False when the server didn't answer. Reading an open day [again] leaves
  /// it folded if it was folded meanwhile.
  Future<bool> loadFullDay(String day, {bool again = false}) async {
    final generation = _generation;
    try {
      final res = await api.stacksTimelineDay(_filters, day);
      if (generation != _generation || (again && !fullDays.containsKey(day))) return true;
      for (final b in res.books) {
        books[b.id] = b;
      }
      final full = res.day;
      full == null ? fullDays.remove(day) : fullDays[day] = full;
      _changed();
      return true;
    } catch (e) {
      debugPrint('[Stacks] timeline day $day: $e');
      return false;
    }
  }

  void foldDay(String day) {
    if (fullDays.remove(day) != null) _changed();
  }

  void _changed() {
    if (!_gone) notifyListeners();
  }

  @override
  void dispose() {
    _gone = true;
    _generation++;
    super.dispose();
  }
}
