import 'package:intl/intl.dart';
import 'package:timezone/data/latest_all.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

import '../dates.dart';

/// Athenaeum: clock times and lengths on the Timeline. The server splits days
/// in the account's time zone, so the times beside them are in that zone too,
/// wherever the phone is.
class TimelineClock {
  final tz.Location? _zone;
  final bool hours24;

  TimelineClock(String zone, {this.hours24 = false}) : _zone = _locate(zone);

  static bool _loaded = false;
  static tz.Location? _locate(String name) {
    if (!_loaded) {
      tz_data.initializeTimeZones();
      _loaded = true;
    }
    if (name == 'UTC') return tz.UTC;
    try {
      return tz.getLocation(name);
    } catch (_) {
      return null;
    }
  }

  /// The date and time a clock in the zone shows. For its fields only.
  DateTime wall(DateTime instant) {
    final zone = _zone;
    final d = zone == null ? instant.toLocal() : tz.TZDateTime.from(instant, zone);
    return DateTime(d.year, d.month, d.day, d.hour, d.minute, d.second);
  }

  /// The moment a clock in the zone shows [wall].
  DateTime instant(DateTime wall) {
    final zone = _zone;
    return zone == null
        ? DateTime(wall.year, wall.month, wall.day, wall.hour, wall.minute).toUtc()
        : tz.TZDateTime(zone, wall.year, wall.month, wall.day, wall.hour, wall.minute).toUtc();
  }

  String dayOf(DateTime instant) => dayKey(wall(instant));

  /// The time, and AM or PM apart from it on a 12-hour clock.
  ({String time, String half}) parts(DateTime instant) => _parts(wall(instant));

  ({String time, String half}) _parts(DateTime d) {
    final minute = d.minute.toString().padLeft(2, '0');
    if (hours24) return (time: '${d.hour.toString().padLeft(2, '0')}:$minute', half: '');
    return (time: '${d.hour % 12 == 0 ? 12 : d.hour % 12}:$minute', half: d.hour < 12 ? 'AM' : 'PM');
  }

  String time(DateTime instant) => timeOfWall(wall(instant));

  String timeOfWall(DateTime wall) {
    final p = _parts(wall);
    return p.half.isEmpty ? p.time : '${p.time} ${p.half}';
  }

  /// "7:42 to 8:30 AM", "11:50 AM to 12:20 PM", or one time when both ends
  /// fall in the same minute.
  String span(DateTime start, DateTime end) {
    final from = parts(start);
    final to = time(end);
    if (time(start) == to) return to;
    final shared = from.half.isNotEmpty && from.half == parts(end).half && end.difference(start).inHours < 12;
    return '${shared ? from.time : time(start)} to $to';
  }
}

DateTime parseDay(String day) => DateTime.parse(day);

String addDays(String day, int days) {
  final d = parseDay(day);
  return dayKey(DateTime(d.year, d.month, d.day + days));
}

/// Calendar days from [from] to [to].
int diffDays(String from, String to) {
  final a = parseDay(from);
  final b = parseDay(to);
  return DateTime.utc(b.year, b.month, b.day).difference(DateTime.utc(a.year, a.month, a.day)).inDays;
}

/// "Dec 23".
String shortDay(String day) => DateFormat('MMM d').format(parseDay(day));

/// "Mon, Dec 21", with the year once it isn't [today]'s.
String weekdayDay(String day, String today) =>
    DateFormat(day.substring(0, 4) == today.substring(0, 4) ? 'EEE, MMM d' : 'EEE, MMM d, y').format(parseDay(day));

String dayHeading(String day, String today) {
  if (day == today) return 'Today, ${shortDay(day)}';
  if (day == addDays(today, -1)) return 'Yesterday, ${shortDay(day)}';
  return weekdayDay(day, today);
}

String monthTitle(String month) => DateFormat('MMMM y').format(parseDay('$month-01'));

String addMonths(String month, int months) {
  final d = parseDay('$month-01');
  return dayKey(DateTime(d.year, d.month + months)).substring(0, 7);
}

/// 45s, 19m, 1h 05m, 45h.
String timelineLength(num seconds) {
  final s = seconds.round();
  if (s < 60) return '${s < 0 ? 0 : s}s';
  final minutes = (s / 60).round();
  final (h, m) = (minutes ~/ 60, minutes % 60);
  if (h == 0) return '${m}m';
  return m == 0 ? '${h}h' : '${h}h ${m.toString().padLeft(2, '0')}m';
}

/// A place in the book, not a sum: where the reader was from the start to the
/// end. Empty when that isn't known.
String timelineProgress(double? from, double? to) {
  if (to == null) return '';
  if ((from ?? 0) < 1 && to < 1) return 'Under 1%';
  if (from == null) return 'Up to ${to.round()}%';
  if ((to - from).abs() < 1) return 'At ${to.round()}%';
  return '${from.round()} to ${to.round()}%';
}

String plural(int n, String one, [String? many]) => '$n ${n == 1 ? one : many ?? '${one}s'}';
