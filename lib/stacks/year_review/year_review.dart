// Athenaeum: Year in Review, parsed from the fork server's answer. Mirrors
// packages/types year-review.ts and the website's page (client/src/features/year-review).

const yearReviewMinYear = 2000;

int _int(Object? v) => v is num ? v.toInt() : 0;
double _num(Object? v) => v is num ? v.toDouble() : 0;
int? _intOrNull(Object? v) => v is num ? v.toInt() : null;
List<Map<String, dynamic>> _maps(Object? v) =>
    [for (final e in (v is List ? v : const [])) if (e is Map) Map<String, dynamic>.from(e)];

class YearReviewBook {
  final int? bookId;
  final String title;
  final List<String> authors;
  final bool hasCover;
  const YearReviewBook({this.bookId, this.title = '', this.authors = const [], this.hasCover = false});

  factory YearReviewBook.fromJson(Map<String, dynamic> j) => YearReviewBook(
        bookId: _intOrNull(j['bookId']),
        title: '${j['title'] ?? ''}',
        authors: [for (final a in (j['authors'] as List? ?? const [])) '$a'],
        hasCover: j['hasCover'] == true,
      );
}

class YearReviewMonth {
  final int month;
  final double seconds;
  final double readingSeconds;
  final double listeningSeconds;
  final int booksFinished;
  const YearReviewMonth(this.month, this.seconds, this.readingSeconds, this.listeningSeconds, this.booksFinished);
}

class YearReviewTimed {
  final YearReviewBook book;
  final double seconds;
  const YearReviewTimed(this.book, this.seconds);
}

class YearReviewFinished {
  final YearReviewBook book;

  /// Stars out of 5, or null when unrated.
  final double? rating;
  const YearReviewFinished(this.book, this.rating);
}

class YearReviewGenre {
  final String name;
  final double seconds;
  final int books;
  const YearReviewGenre(this.name, this.seconds, this.books);
}

class YearReviewAuthor {
  final int authorId;
  final String name;
  final bool hasPhoto;
  final double seconds;
  final int books;
  const YearReviewAuthor(this.authorId, this.name, this.hasPhoto, this.seconds, this.books);
}

class YearReview {
  final int year;
  final bool partial;
  final String throughDay;
  final int booksFinished;
  final int rereads;
  final int pages;
  final double totalSeconds;
  final double readingSeconds;
  final double listeningSeconds;
  final int activeDays;
  final int highlights;
  final ({int year, int booksFinished, double totalSeconds})? previousYear;
  final ({int target, int reached, String? metOn})? goal;
  final List<YearReviewMonth> months;
  final int? busiestMonth;
  final int? busiestHour;

  /// 0 is Sunday.
  final int? busiestWeekday;
  final ({String day, double seconds})? busiestDay;
  final int? longestStreakDays;
  final ({double seconds, String? title})? longestSession;
  final List<YearReviewFinished> finishedBooks;
  final List<YearReviewTimed> topBooks;
  final List<YearReviewGenre> topGenres;
  final List<YearReviewAuthor> topAuthors;
  final ({String text, String? note, String bookTitle})? highlight;
  final String? personality;

  const YearReview({
    required this.year,
    this.partial = false,
    this.throughDay = '',
    this.booksFinished = 0,
    this.rereads = 0,
    this.pages = 0,
    this.totalSeconds = 0,
    this.readingSeconds = 0,
    this.listeningSeconds = 0,
    this.activeDays = 0,
    this.highlights = 0,
    this.previousYear,
    this.goal,
    this.months = const [],
    this.busiestMonth,
    this.busiestHour,
    this.busiestWeekday,
    this.busiestDay,
    this.longestStreakDays,
    this.longestSession,
    this.finishedBooks = const [],
    this.topBooks = const [],
    this.topGenres = const [],
    this.topAuthors = const [],
    this.highlight,
    this.personality,
  });

  factory YearReview.fromJson(Map<String, dynamic> j) {
    final t = j['totals'] as Map? ?? const {};
    final prev = j['previousYear'];
    final goal = j['goal'];
    final day = j['busiestDay'];
    final streak = j['longestStreak'];
    final session = j['longestSession'];
    final hl = j['highlight'];
    final pers = j['personality'];
    return YearReview(
      year: _int(j['year']),
      partial: j['partial'] == true,
      throughDay: '${j['throughDay'] ?? ''}',
      booksFinished: _int(t['booksFinished']),
      rereads: _int(t['rereads']),
      pages: _int(t['pages']),
      totalSeconds: _num(t['totalSeconds']),
      readingSeconds: _num(t['readingSeconds']),
      listeningSeconds: _num(t['listeningSeconds']),
      activeDays: _int(t['activeDays']),
      highlights: _int(t['highlights']),
      previousYear: prev is Map
          ? (year: _int(prev['year']), booksFinished: _int(prev['booksFinished']), totalSeconds: _num(prev['totalSeconds']))
          : null,
      goal: goal is Map
          ? (target: _int(goal['target']), reached: _int(goal['reached']), metOn: goal['metOn'] as String?)
          : null,
      months: [
        for (final m in _maps(j['months']))
          YearReviewMonth(_int(m['month']), _num(m['seconds']), _num(m['readingSeconds']),
              _num(m['listeningSeconds']), _int(m['booksFinished'])),
      ],
      busiestMonth: _intOrNull(j['busiestMonth']),
      busiestHour: _intOrNull(j['busiestHour']),
      busiestWeekday: _intOrNull(j['busiestWeekday']),
      busiestDay: day is Map ? (day: '${day['day'] ?? ''}', seconds: _num(day['seconds'])) : null,
      longestStreakDays: streak is Map ? _int(streak['days']) : null,
      longestSession: session is Map
          ? (
              seconds: _num(session['seconds']),
              title: session['book'] is Map ? (session['book'] as Map)['title'] as String? : null,
            )
          : null,
      finishedBooks: [
        for (final b in _maps(j['finishedBooks']))
          YearReviewFinished(YearReviewBook.fromJson(b), b['rating'] is num ? (b['rating'] as num).toDouble() : null),
      ],
      topBooks: [for (final b in _maps(j['topBooks'])) YearReviewTimed(YearReviewBook.fromJson(b), _num(b['seconds']))],
      topGenres: [for (final g in _maps(j['topGenres'])) YearReviewGenre('${g['name'] ?? ''}', _num(g['seconds']), _int(g['books']))],
      topAuthors: [
        for (final a in _maps(j['topAuthors']))
          if (a['authorId'] is num)
            YearReviewAuthor(_int(a['authorId']), '${a['name'] ?? ''}', a['hasPhoto'] == true, _num(a['seconds']), _int(a['books'])),
      ],
      highlight: hl is Map && hl['text'] is String
          ? (
              text: hl['text'] as String,
              note: hl['note'] as String?,
              bookTitle: hl['book'] is Map ? '${(hl['book'] as Map)['title'] ?? ''}' : '',
            )
          : null,
      personality: pers is Map ? pers['code'] as String? : null,
    );
  }

  bool get isEmpty => totalSeconds == 0 && booksFinished == 0;

  double get listeningShare => totalSeconds > 0 ? listeningSeconds / totalSeconds : 0;

  int? get booksChange => changeFromLastYear(booksFinished, previousYear?.booksFinished);

  int? get timeChange => changeFromLastYear(totalSeconds, previousYear?.totalSeconds);

  ({String name, String body}) get personalityText => personalities[personality] ?? personalities['reader']!;
}

/// In January the year just ended is the one worth looking back on.
int defaultReviewYear([DateTime? now]) {
  final n = now ?? DateTime.now();
  return n.month == 1 ? n.year - 1 : n.year;
}

int? changeFromLastYear(num current, num? previous) {
  if (previous == null || previous <= 0) return null;
  return ((current - previous) / previous * 100).round();
}

String signedPercent(int change) => change >= 0 ? '+$change%' : '$change%';

/// "45 min", "3 h 20 min", "112 h", the same as the website.
String formatReviewDuration(double seconds) {
  final minutes = (seconds / 60).round();
  if (minutes < 60) return '$minutes min';
  final hours = minutes ~/ 60;
  final rest = minutes % 60;
  if (hours >= 10 || rest == 0) return '${(minutes / 60).round()} h';
  return '$hours h $rest min';
}

double hoursOf(double seconds) => (seconds / 360).round() / 10;

const monthNames = [
  'January', 'February', 'March', 'April', 'May', 'June',
  'July', 'August', 'September', 'October', 'November', 'December',
];

const weekdayNames = ['Sunday', 'Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday'];

String hourName(int hour) {
  final h = hour % 12 == 0 ? 12 : hour % 12;
  return '$h ${hour < 12 ? 'AM' : 'PM'}';
}

/// "2026-03-14" as "March 14".
String dayName(String day) {
  final p = day.split('-').map(int.tryParse).toList();
  if (p.length < 3 || p[1] == null || p[2] == null || p[1]! < 1 || p[1]! > 12) return day;
  return '${monthNames[p[1]! - 1]} ${p[2]}';
}

/// The website's wording for each reading personality.
const personalities = <String, ({String name, String body})>{
  'night-owl': (name: 'Night Owl', body: 'Most of your reading happened late, after 9 PM.'),
  'early-bird': (name: 'Early Bird', body: 'You did your best reading in the early morning.'),
  'marathoner': (name: 'Marathoner', body: 'Long, unhurried sessions were your thing.'),
  'listener': (name: 'Listener', body: 'Audiobooks carried most of your year.'),
  'explorer': (name: 'Explorer', body: 'You wandered across many different genres.'),
  'devotee': (name: 'Devotee', body: 'One author held a big share of your time.'),
  'daily-ritual': (name: 'Daily Ritual', body: 'You picked up a book on most days of the year.'),
  'page-turner': (name: 'Page Turner', body: 'You finished books at a quick clip.'),
  'weekender': (name: 'Weekender', body: 'Weekends were your time for books.'),
  'free-spirit': (name: 'Free Spirit', body: 'You read whenever the mood struck.'),
  'reader': (name: 'Reader', body: 'A year well spent with books.'),
};
