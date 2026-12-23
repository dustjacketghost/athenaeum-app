/// Athenaeum: the answers of the website's Timeline
/// (packages/types/src/reading-timeline.ts there).
library;

int _int(Object? v) => (v as num?)?.toInt() ?? 0;
double? _double(Object? v) => (v as num?)?.toDouble();
String? _text(Object? v) => v is String && v.trim().isNotEmpty ? v.trim() : null;
DateTime _time(Object? v) => DateTime.parse(v as String).toUtc();
List<T> _list<T>(Object? v, T Function(Map<String, dynamic>) read) => [
  for (final e in (v as List? ?? const []).whereType<Map<String, dynamic>>()) read(e),
];

class TimelineBook {
  final int id;
  final String title;
  final List<String> authors;
  final bool hasCover;
  final String? coverVersion;
  final String libraryName;
  final int? pageCount;

  const TimelineBook({
    required this.id,
    required this.title,
    this.authors = const [],
    this.hasCover = true,
    this.coverVersion,
    this.libraryName = '',
    this.pageCount,
  });

  /// Reads a Timeline book, and a book card just as well.
  factory TimelineBook.fromJson(Map<String, dynamic> j) => TimelineBook(
    id: _int(j['id']),
    title: _text(j['title']) ?? 'Untitled',
    authors: [for (final a in (j['authors'] as List? ?? const [])) ?_text(a is Map ? a['name'] : a)],
    hasCover: j['hasCover'] != false,
    coverVersion: j['coverVersion'] == null ? null : '${j['coverVersion']}',
    libraryName: _text(j['libraryName']) ?? '',
    pageCount: (j['pageCount'] as num?)?.toInt(),
  );
}

class TimelineSession {
  final int id;
  final DateTime startedAt;
  final DateTime endedAt;
  final int durationSeconds;

  /// What falls on the day it is listed under.
  final double secondsOnDay;
  final double? progressFrom;
  final double? progressTo;

  /// Where the whole session ended.
  final double? endProgress;
  final String device;

  TimelineSession.fromJson(Map<String, dynamic> j)
    : id = _int(j['id']),
      startedAt = _time(j['startedAt']),
      endedAt = _time(j['endedAt']),
      durationSeconds = _int(j['durationSeconds']),
      secondsOnDay = _double(j['secondsOnDay']) ?? 0,
      progressFrom = _double(j['progressFrom']),
      progressTo = _double(j['progressTo']),
      endProgress = _double(j['endProgress']),
      device = _text(j['device']) ?? 'unknown';
}

enum TimelineMilestoneKind {
  completed,
  skimmed,
  abandoned,
  started;

  static TimelineMilestoneKind? of(Object? name) {
    for (final k in values) {
      if (k.name == name) return k;
    }
    return null;
  }
}

class TimelineMilestone {
  final TimelineMilestoneKind kind;

  /// Null once the book was removed; the title then comes from the read.
  final int? bookId;
  final String? title;
  final String? startedOn;
  final String? endedOn;
  final int? days;
  final int earlierReads;

  const TimelineMilestone({
    required this.kind,
    this.bookId,
    this.title,
    this.startedOn,
    this.endedOn,
    this.days,
    this.earlierReads = 0,
  });

  /// Null for a kind of milestone this app doesn't know.
  static TimelineMilestone? fromJson(Map<String, dynamic> j) {
    final kind = TimelineMilestoneKind.of(j['kind']);
    if (kind == null) return null;
    return TimelineMilestone(
      kind: kind,
      bookId: (j['bookId'] as num?)?.toInt(),
      title: _text(j['title']),
      startedOn: _text(j['startedOn']),
      endedOn: _text(j['endedOn']),
      days: (j['days'] as num?)?.toInt(),
      earlierReads: _int(j['earlierReads']),
    );
  }

  static List<TimelineMilestone> listFrom(Object? v) => _list(v, fromJson).nonNulls.toList();

  /// The website's words.
  String get verb => switch (kind) {
    TimelineMilestoneKind.started => earlierReads > 0 ? 'Started again' : 'Started',
    TimelineMilestoneKind.completed => 'Finished',
    TimelineMilestoneKind.skimmed => 'Skimmed',
    TimelineMilestoneKind.abandoned => 'Abandoned',
  };
}

typedef TimelineHighlight = ({String text, String? note});

TimelineHighlight _highlight(Map<String, dynamic> j) => (text: _text(j['text']) ?? '', note: _text(j['note']));

/// What one book came to over the whole day, when it was picked up more than once.
typedef TimelineTitleDay = ({double seconds, int sittings, double? progressFrom, double? progressTo});

class TimelineSitting {
  final String key;
  final int bookId;
  final bool listening;

  /// Cut to the day: a sitting across midnight shows on both days.
  final DateTime startedAt;
  final DateTime endedAt;
  final bool crossesMidnight;
  final double seconds;
  final double? progressFrom;
  final double? progressTo;
  final List<TimelineSession> sessions;
  final List<TimelineMilestone> milestones;
  final int highlightCount;
  final List<TimelineHighlight> highlights;
  final TimelineTitleDay? titleDay;

  TimelineSitting.fromJson(Map<String, dynamic> j)
    : key = '${j['key']}',
      bookId = _int(j['bookId']),
      listening = j['medium'] == 'listening',
      startedAt = _time(j['startedAt']),
      endedAt = _time(j['endedAt']),
      crossesMidnight = j['crossesMidnight'] == true,
      seconds = _double(j['seconds']) ?? 0,
      progressFrom = _double(j['progressFrom']),
      progressTo = _double(j['progressTo']),
      sessions = _list(j['sessions'], TimelineSession.fromJson),
      milestones = TimelineMilestone.listFrom(j['milestones']),
      highlightCount = _int(j['highlightCount']),
      highlights = _list(j['highlights'], _highlight),
      titleDay = switch (j['titleDay']) {
        final Map<String, dynamic> t => (
          seconds: _double(t['seconds']) ?? 0,
          sittings: _int(t['sittings']),
          progressFrom: _double(t['progressFrom']),
          progressTo: _double(t['progressTo']),
        ),
        _ => null,
      };

  /// An ending says more than a start, and a row has room for one.
  TimelineMilestone? get milestone =>
      milestones.where((m) => m.kind != TimelineMilestoneKind.started).firstOrNull ?? milestones.firstOrNull;

  /// When its first session began, also when that was before the midnight the
  /// sitting is cut at: moving and deleting act on all of every session.
  DateTime get wholeStart => sessions.map((s) => s.startedAt).fold(startedAt, (a, b) => b.isBefore(a) ? b : a);
  DateTime get wholeEnd => sessions.map((s) => s.endedAt).fold(endedAt, (a, b) => b.isAfter(a) ? b : a);
  double get wholeSeconds => sessions.fold(0, (sum, s) => sum + s.durationSeconds);
}

class TimelineDay {
  final String day;
  final double seconds;
  final double readingSeconds;
  final double listeningSeconds;

  /// Time on books that were removed since.
  final double removedSeconds;
  final List<TimelineSitting> sittings;

  /// What a busy day left out of [sittings].
  final ({int sittings, double seconds, int ended})? more;

  /// Sittings under a minute, which share one line.
  final ({int books, double seconds, List<TimelineSitting> sittings})? brief;

  /// Reads started or ended on a day without a sitting to carry them.
  final List<TimelineMilestone> milestones;
  final List<({String name, String description})> achievements;
  final List<({int bookId, int count, List<TimelineHighlight> highlights})> highlights;
  final List<({int bookId, String body})> journal;

  TimelineDay.fromJson(Map<String, dynamic> j)
    : day = '${j['day']}',
      seconds = _double(j['seconds']) ?? 0,
      readingSeconds = _double(j['readingSeconds']) ?? 0,
      listeningSeconds = _double(j['listeningSeconds']) ?? 0,
      removedSeconds = _double(j['removedSeconds']) ?? 0,
      sittings = _list(j['sittings'], TimelineSitting.fromJson),
      more = switch (j['more']) {
        final Map<String, dynamic> m => (
          sittings: _int(m['sittings']),
          seconds: _double(m['seconds']) ?? 0,
          ended: _int(m['ended']),
        ),
        _ => null,
      },
      brief = switch (j['brief']) {
        final Map<String, dynamic> b => (
          books: _int(b['books']),
          seconds: _double(b['seconds']) ?? 0,
          sittings: _list(b['sittings'], TimelineSitting.fromJson),
        ),
        _ => null,
      },
      milestones = TimelineMilestone.listFrom(j['milestones']),
      achievements = _list(
        j['achievements'],
        (a) => (name: _text(a['name']) ?? '', description: _text(a['description']) ?? ''),
      ),
      highlights = _list(
        j['highlights'],
        (h) => (
          bookId: _int(h['bookId']),
          count: _int(h['highlightCount']),
          highlights: _list(h['highlights'], _highlight),
        ),
      ),
      journal = _list(j['journal'], (e) => (bookId: _int(e['bookId']), body: _text(e['body']) ?? ''));

  /// The book the day was mostly spent on, for its cover in the calendar.
  ({int bookId, bool listening})? get mainBook {
    final seconds = <int, double>{};
    final heard = <int, double>{};
    for (final s in [...sittings, ...?brief?.sittings]) {
      seconds[s.bookId] = (seconds[s.bookId] ?? 0) + s.seconds;
      if (s.listening) heard[s.bookId] = (heard[s.bookId] ?? 0) + s.seconds;
    }
    if (seconds.isNotEmpty) {
      final top = seconds.entries.reduce((a, b) => b.value > a.value ? b : a);
      return (bookId: top.key, listening: (heard[top.key] ?? 0) * 2 > top.value);
    }
    final other =
        milestones.map((m) => m.bookId).nonNulls.firstOrNull ??
        highlights.firstOrNull?.bookId ??
        journal.firstOrNull?.bookId;
    return other == null ? null : (bookId: other, listening: false);
  }

  bool get finishedABook =>
      (more?.ended ?? 0) > 0 ||
      [...milestones, for (final s in sittings) ...s.milestones].any((m) => m.kind == TimelineMilestoneKind.completed);
}

typedef TimelineDays = ({String timezone, List<TimelineDay> days, List<TimelineBook> books, String? nextCursor});

class TimelineMonth {
  /// `YYYY-MM`.
  final String month;
  final double seconds;
  final int daysRead;
  final int books;
  final int finished;

  const TimelineMonth({required this.month, this.seconds = 0, this.daysRead = 0, this.books = 0, this.finished = 0});

  TimelineMonth.fromJson(Map<String, dynamic> j)
    : month = '${j['month']}',
      seconds = _double(j['seconds']) ?? 0,
      daysRead = _int(j['daysRead']),
      books = _int(j['books']),
      finished = _int(j['finished']);
}

typedef TimelineCalendarDay = ({String day, double seconds, int lines});

/// Every day and month with something on it, oldest first.
class TimelineCalendar {
  final String timezone;
  final String today;
  final List<TimelineCalendarDay> days;
  final List<TimelineMonth> months;

  TimelineCalendar.fromJson(Map<String, dynamic> j)
    : timezone = _text(j['timezone']) ?? 'UTC',
      today = '${j['today']}',
      days = _list(
        j['days'],
        (d) => (day: '${d['day']}', seconds: _double(d['seconds']) ?? 0, lines: _int(d['lines'])),
      ),
      months = _list(j['months'], TimelineMonth.fromJson);
}

/// What the Timeline is narrowed to.
class TimelineFilters {
  final String search;
  final int? bookId;
  final int? libraryId;

  /// 'reading', 'listening' or null for both.
  final String? medium;
  final String? device;
  final bool oldestFirst;

  const TimelineFilters({
    this.search = '',
    this.bookId,
    this.libraryId,
    this.medium,
    this.device,
    this.oldestFirst = false,
  });

  TimelineFilters copyWith({
    String? search,
    int? Function()? bookId,
    int? Function()? libraryId,
    String? Function()? medium,
    String? Function()? device,
    bool? oldestFirst,
  }) => TimelineFilters(
    search: search ?? this.search,
    bookId: bookId == null ? this.bookId : bookId(),
    libraryId: libraryId == null ? this.libraryId : libraryId(),
    medium: medium == null ? this.medium : medium(),
    device: device == null ? this.device : device(),
    oldestFirst: oldestFirst ?? this.oldestFirst,
  );

  /// How many of the filter sheet's choices are on.
  int get active => [libraryId, medium, device].nonNulls.length;
  bool get narrowed => active > 0 || bookId != null || search.trim().isNotEmpty;

  Map<String, dynamic> get query => {
    if (search.trim().isNotEmpty) 'search': search.trim(),
    'bookId': ?bookId,
    'libraryId': ?libraryId,
    'medium': ?medium,
    'device': ?device,
  };

  String get order => oldestFirst ? 'oldest' : 'newest';
}

const timelineDevices = {
  'android': 'Android',
  'ios': 'iPhone and iPad',
  'watchos': 'Apple Watch',
  'web': 'Web',
  'koreader': 'KOReader',
  'kobo': 'Kobo',
  'manual': 'Added by hand',
  'unknown': 'Unknown device',
};
