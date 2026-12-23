import 'timeline_models.dart';
import 'timeline_time.dart';

/// The fields of a reading session, for adding one and for changing one, the
/// way the website's form reads them. A field that was not touched keeps the
/// exact recorded value, which is finer than what the form shows: seconds of a
/// start, or tenths of a percent.
class SessionDraft {
  static const maxMinutes = 24 * 60;
  static const _defaultMinutes = 30;

  final TimelineClock clock;
  final TimelineSession? original;
  final DateTime Function() _now;

  /// The day and time on the reader's clock.
  late DateTime start;
  late DateTime _shownStart;
  late int _shownMinutes;

  String hours = '';
  String minutes = '';
  bool inPages = false;
  String percent = '';
  String page = '';
  String pages = '';

  // What the progress fields show an exact place as. While they still do, it stands.
  double? _place;
  String _shownPercent = '';
  String _shownPage = '';
  String _shownPages = '';

  SessionDraft(this.clock, {this.original, int? pageCount, String? day, DateTime Function()? now})
    : _now = now ?? DateTime.now {
    final session = original;
    start = session == null ? _defaultStart(day) : _minute(clock.wall(session.startedAt));
    _shownStart = start;
    _shownMinutes = session == null ? _defaultMinutes : (session.durationSeconds / 60).round();
    hours = '${_shownMinutes ~/ 60}';
    minutes = '${_shownMinutes % 60}';
    _show(session?.endProgress, pageCount == null ? '' : '$pageCount');
  }

  static DateTime _minute(DateTime d) => DateTime(d.year, d.month, d.day, d.hour, d.minute);

  /// Half an hour ago today, so the session is over by now; an evening on any
  /// other day.
  DateTime _defaultStart(String? day) {
    final today = clock.dayOf(_now());
    if (day != null && day != today) {
      final d = parseDay(day);
      return DateTime(d.year, d.month, d.day, 20);
    }
    final d = clock.wall(_now().subtract(const Duration(minutes: _defaultMinutes)));
    if (clock.dayOf(_now().subtract(const Duration(minutes: _defaultMinutes))) != today) return parseDay(today);
    return DateTime(d.year, d.month, d.day, d.hour, d.minute - d.minute % 5);
  }

  void _show(double? place, String pageCount) {
    final count = int.tryParse(pageCount) ?? 0;
    percent = place == null ? '' : _number(place, 1);
    page = place == null || count < 1 ? '' : '${(place / 100 * count).round()}';
    pages = pageCount;
    _place = place;
    _shownPercent = percent;
    _shownPage = page;
    _shownPages = pages;
  }

  static String _number(double value, int digits) {
    final text = value.toStringAsFixed(digits);
    return text.contains('.') ? text.replaceFirst(RegExp(r'\.?0+$'), '') : text;
  }

  static double? _read(String text) => double.tryParse(text.trim().replaceAll(',', '.'));

  /// Null when what is typed is not a whole number.
  int? get totalMinutes {
    final h = hours.trim().isEmpty ? 0 : int.tryParse(hours.trim());
    final m = minutes.trim().isEmpty ? 0 : int.tryParse(minutes.trim());
    return h == null || m == null ? null : h * 60 + m;
  }

  bool get _moved => original == null || start != _shownStart;
  bool get _resized => original == null || totalMinutes != _shownMinutes;

  DateTime get startedAt => _moved ? clock.instant(start) : original!.startedAt;

  bool get _badLength {
    final minutes = totalMinutes;
    return _resized && (minutes == null || minutes < 1 || minutes > maxMinutes);
  }

  /// Null while the time typed can't be a session's.
  DateTime? get endedAt {
    if (_badLength) return null;
    final session = original;
    return startedAt.add(
      session == null || _resized ? Duration(minutes: totalMinutes!) : session.endedAt.difference(session.startedAt),
    );
  }

  /// NaN when what is typed is no place in the book.
  double? get endProgress {
    if (!inPages) {
      if (percent == _shownPercent) return _place;
      return percent.trim().isEmpty ? null : _read(percent) ?? double.nan;
    }
    if (page == _shownPage && (page.isEmpty || pages == _shownPages)) return _place;
    if (page.trim().isEmpty) return null;
    final (at, of) = (_read(page), _read(pages));
    if (at == null || of == null || of < 1) return double.nan;
    return double.parse((at / of * 100).toStringAsFixed(2));
  }

  bool get _progressChanged => endProgress != original?.endProgress;

  /// Shows the same place in the other unit.
  void showIn({required bool pages}) {
    if (pages == inPages) return;
    final place = endProgress;
    inPages = pages;
    _show(place != null && place.isNaN ? _place : place, this.pages);
  }

  /// The page count of the book chosen for a new session. A page already typed
  /// stays as typed.
  void usePageCount(int? count) {
    final text = count == null ? '' : '$count';
    if (inPages && page != _shownPage) {
      pages = text;
      return;
    }
    final place = endProgress;
    _show(place != null && place.isNaN ? _place : place, text);
  }

  String? get error {
    if (_moved && startedAt.isAfter(_now())) return 'A session cannot start in the future.';
    if (_badLength) return 'Time spent must be between 1 minute and 24 hours.';
    final place = endProgress;
    if (!_progressChanged || place == null || (place >= 0 && place <= 100)) return null;
    return inPages ? 'The page must be between 0 and the number of pages.' : 'Progress must be between 0 and 100.';
  }

  /// What to send for a changed session; empty when nothing was.
  Map<String, dynamic> get changes => {
    if (_moved) 'startedAt': startedAt.toUtc().toIso8601String(),
    if (_resized) 'durationSeconds': totalMinutes! * 60,
    if (_progressChanged) 'endProgress': endProgress,
  };
}
