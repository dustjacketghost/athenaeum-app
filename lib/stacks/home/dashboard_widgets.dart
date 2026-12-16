// Athenaeum: the website dashboard's widget cards, parsed from the server's batch
// answer (`POST /dashboard/widgets/batch`). Mirrors packages/types dashboard.ts and
// the website's cards (client/src/features/dashboard/components/widgets).

int _int(Object? v) => v is num ? v.toInt() : 0;
double _num(Object? v) => v is num ? v.toDouble() : 0;
int? _intOrNull(Object? v) => v is num ? v.toInt() : null;
String? _strOrNull(Object? v) => v is String && v.isNotEmpty ? v : null;
List<String> _strings(Object? v) => [for (final e in (v is List ? v : const [])) '$e'];
List<Map<String, dynamic>> _maps(Object? v) =>
    [for (final e in (v is List ? v : const [])) if (e is Map) Map<String, dynamic>.from(e)];

/// The website's widget ids, in its default order.
enum DashboardWidgetType {
  readingStreak('reading-streak'),
  currentlyReading('currently-reading'),
  readingGoal('reading-goal'),
  monthlyChallenge('monthly-challenge'),
  highlightOfTheDay('highlight-of-the-day'),
  upcomingReleases('upcoming-releases'),
  pickForMe('pick-for-me');

  final String id;
  const DashboardWidgetType(this.id);

  static DashboardWidgetType? fromId(Object? id) {
    for (final t in values) {
      if (t.id == id) return t;
    }
    return null;
  }
}

/// The server takes at most one of each widget in a batch.
const dashboardWidgetBatchMax = 14;

class DashboardBook {
  final int bookId;
  final String? title;
  final bool hasCover;
  final String? coverVersion;
  const DashboardBook({required this.bookId, this.title, this.hasCover = false, this.coverVersion});

  factory DashboardBook.fromJson(Map<String, dynamic> j, {String titleKey = 'title'}) => DashboardBook(
        bookId: _int(j['bookId']),
        title: _strOrNull(j[titleKey]),
        hasCover: j['hasCover'] == true,
        coverVersion: _strOrNull(j['coverVersion']),
      );
}

class ReadingStreakData {
  final int currentStreak;
  final int longestStreak;

  /// Oldest first, today last, as the server sends it.
  final List<bool> lastSevenDays;
  const ReadingStreakData({this.currentStreak = 0, this.longestStreak = 0, this.lastSevenDays = const []});

  bool get isEmpty => currentStreak == 0 && longestStreak == 0;

  factory ReadingStreakData.fromJson(Map<String, dynamic> j) => ReadingStreakData(
        currentStreak: _int(j['currentStreak']),
        longestStreak: _int(j['longestStreak']),
        lastSevenDays: [for (final d in (j['lastSevenDays'] as List? ?? const [])) d == true],
      );
}

class CurrentlyReadingBook {
  final DashboardBook book;
  final List<String> authors;

  /// 0 to 100.
  final double progress;
  final bool hasAudio;
  const CurrentlyReadingBook({required this.book, this.authors = const [], this.progress = 0, this.hasAudio = false});

  factory CurrentlyReadingBook.fromJson(Map<String, dynamic> j) => CurrentlyReadingBook(
        book: DashboardBook.fromJson(j),
        authors: _strings(j['authors']),
        progress: _num(j['progress']).clamp(0, 100).toDouble(),
        hasAudio: j['hasAudio'] == true,
      );
}

class ReadingGoalData {
  /// Null until a goal is set.
  final int? goalBooks;
  final int completedBooks;
  final int year;
  const ReadingGoalData({this.goalBooks, this.completedBooks = 0, this.year = 0});

  bool get hasGoal => (goalBooks ?? 0) > 0;
  double get fraction => hasGoal ? (completedBooks / goalBooks!).clamp(0, 1).toDouble() : 0;

  factory ReadingGoalData.fromJson(Map<String, dynamic> j) => ReadingGoalData(
        goalBooks: _intOrNull(j['goalBooks']),
        completedBooks: _int(j['completedBooks']),
        year: _int(j['year']),
      );
}

class MonthlyChallengeData {
  final String title;
  final String description;
  final int progress;
  final int target;
  final bool completed;
  const MonthlyChallengeData({this.title = '', this.description = '', this.progress = 0, this.target = 0, this.completed = false});

  double get fraction => target > 0 ? (progress / target).clamp(0, 1).toDouble() : 0;

  factory MonthlyChallengeData.fromJson(Map<String, dynamic> j) => MonthlyChallengeData(
        title: '${j['title'] ?? ''}',
        description: '${j['description'] ?? ''}',
        progress: _int(j['progress']),
        target: _int(j['target']),
        completed: j['completed'] == true,
      );
}

class HighlightOfTheDayData {
  final String text;
  final DashboardBook book;
  final String? chapterTitle;
  const HighlightOfTheDayData({required this.text, required this.book, this.chapterTitle});

  factory HighlightOfTheDayData.fromJson(Map<String, dynamic> j) => HighlightOfTheDayData(
        text: '${j['text'] ?? ''}',
        book: DashboardBook.fromJson(j, titleKey: 'bookTitle'),
        chapterTitle: _strOrNull(j['chapterTitle']),
      );
}

class UpcomingRelease {
  final int id;
  final String title;
  final List<String> authors;
  final String? coverUrl;
  final bool ebook;
  final bool audiobook;

  /// Every format listed has already arrived in the library.
  final bool available;
  const UpcomingRelease({
    required this.id,
    this.title = '',
    this.authors = const [],
    this.coverUrl,
    this.ebook = false,
    this.audiobook = false,
    this.available = false,
  });

  factory UpcomingRelease.fromJson(Map<String, dynamic> j) {
    final formats = _strings(j['formats']);
    return UpcomingRelease(
      id: _int(j['id']),
      title: '${j['title'] ?? ''}',
      authors: _strings(j['authors']),
      coverUrl: _strOrNull(j['coverUrl']),
      ebook: formats.contains('ebook'),
      audiobook: formats.contains('audiobook'),
      available: j['available'] == true,
    );
  }
}

class UpcomingReleasesData {
  /// YYYY-MM-DD in the reader's time zone.
  final String date;
  final List<UpcomingRelease> items;

  /// All books out that day, which can be more than [items].
  final int total;
  const UpcomingReleasesData({this.date = '', this.items = const [], this.total = 0});

  int get moreCount => total > items.length ? total - items.length : 0;

  factory UpcomingReleasesData.fromJson(Map<String, dynamic> j) => UpcomingReleasesData(
        date: '${j['date'] ?? ''}',
        items: [for (final i in _maps(j['items'])) UpcomingRelease.fromJson(i)],
        total: _int(j['total']),
      );
}

/// Why Pick for Me chose a book, as the server says.
enum PickReason {
  longestWait('longest-wait'),
  rated('rated'),
  short('short'),
  nextInSeries('next-in-series'),
  wantToRead('want-to-read');

  final String id;
  const PickReason(this.id);

  static PickReason fromId(Object? id) => values.firstWhere((r) => r.id == id, orElse: () => longestWait);
}

/// The website reader's audio formats (packages/types READER_OPENABLE_FORMATS).
const pickForMeAudioFormats = {'m4b', 'mp3', 'm4a', 'opus', 'ogg', 'flac', 'aac', 'wav'};

/// How Pick for Me's Start opens a book: play it, read it, or show its page.
enum StartWay { listen, read, details }

/// One Pick for Me book. A book in a series is only ever its first book, or
/// the reader's next one in a series they have started (the server's rule).
class PickForMeBook {
  final DashboardBook book;
  final List<String> authors;
  final PickReason reason;
  final int waitingDays;
  final double? rating;
  final int? pageCount;

  /// How long the whole book takes, null when its length is unknown.
  final int? secondsTotal;
  final String? seriesName;
  final String? seriesIndex;

  /// The book's main file, which Start opens.
  final String? fileFormat;

  /// Whether the book has an audiobook file and an ebook file, as a newer
  /// server says. Null when it does not say.
  final bool? hasAudioFile;
  final bool? hasEbookFile;
  const PickForMeBook({
    required this.book,
    this.authors = const [],
    this.reason = PickReason.longestWait,
    this.waitingDays = 0,
    this.rating,
    this.pageCount,
    this.secondsTotal,
    this.seriesName,
    this.seriesIndex,
    this.fileFormat,
    this.hasAudioFile,
    this.hasEbookFile,
  });

  factory PickForMeBook.fromJson(Map<String, dynamic> j) => PickForMeBook(
        book: DashboardBook.fromJson(j),
        authors: _strings(j['authors']),
        reason: PickReason.fromId(j['reason']),
        waitingDays: _int(j['waitingDays']),
        rating: j['rating'] is num ? (j['rating'] as num).toDouble() : null,
        pageCount: _intOrNull(j['pageCount']),
        secondsTotal: _intOrNull(j['secondsTotal']),
        seriesName: _strOrNull(j['seriesName']),
        seriesIndex: _strOrNull(j['seriesIndex']),
        fileFormat: _strOrNull(j['fileFormat']),
        hasAudioFile: j.containsKey('audioFileId') ? j['audioFileId'] != null : null,
        hasEbookFile: j.containsKey('ebookFileId') ? j['ebookFileId'] != null : null,
      );

  /// "Mistborn #1", or just the series name when the book has no number.
  String? get seriesText {
    final name = seriesName;
    if (name == null) return null;
    return seriesIndex == null ? name : '$name #$seriesIndex';
  }
}

class PickForMeData {
  final List<PickForMeBook> books;
  const PickForMeData({this.books = const []});

  factory PickForMeData.fromJson(Map<String, dynamic> j) =>
      PickForMeData(books: [for (final b in _maps(j['books'])) PickForMeBook.fromJson(b)]);
}

/// One widget's answer. [failed] is the server saying that widget alone broke;
/// [data] is null when it failed, was left out, or has nothing to show (no
/// highlight yet, no book waiting, no New Releases access).
class DashboardWidgetResult {
  final bool failed;
  final Object? data;

  /// The server is older than this widget, so it cannot answer for it yet.
  final bool unsupported;
  const DashboardWidgetResult({this.failed = false, this.data, this.unsupported = false});
}

Object? _parseWidget(DashboardWidgetType type, Map<String, dynamic> j) => switch (type) {
      DashboardWidgetType.readingStreak => ReadingStreakData.fromJson(j),
      DashboardWidgetType.currentlyReading => [for (final b in _maps(j['books'])) CurrentlyReadingBook.fromJson(b)],
      DashboardWidgetType.readingGoal => ReadingGoalData.fromJson(j),
      DashboardWidgetType.monthlyChallenge => MonthlyChallengeData.fromJson(j),
      DashboardWidgetType.highlightOfTheDay => HighlightOfTheDayData.fromJson(j),
      DashboardWidgetType.upcomingReleases => UpcomingReleasesData.fromJson(j),
      DashboardWidgetType.pickForMe => PickForMeData.fromJson(j),
    };

/// Reads the batch answer. A widget the server did not answer for is absent, and
/// ids this app does not know are skipped, so a newer server cannot break it.
Map<DashboardWidgetType, DashboardWidgetResult> parseDashboardWidgets(Map<String, dynamic> response) {
  final out = <DashboardWidgetType, DashboardWidgetResult>{};
  for (final item in _maps(response['items'])) {
    final type = DashboardWidgetType.fromId(item['type']);
    if (type == null) continue;
    final raw = item['data'];
    final failed = item['failed'] == true;
    out[type] = DashboardWidgetResult(
      failed: failed,
      unsupported: item['unsupported'] == true,
      data: failed || raw is! Map ? null : _parseWidget(type, Map<String, dynamic>.from(raw)),
    );
  }
  return out;
}

enum DashboardGreeting { night, morning, afternoon, evening }

/// The website's greeting hours (client/src/features/dashboard/lib/greeting.ts).
DashboardGreeting dashboardGreeting(DateTime now) {
  final hour = now.hour;
  if (hour < 5) return DashboardGreeting.night;
  if (hour < 12) return DashboardGreeting.morning;
  if (hour < 18) return DashboardGreeting.afternoon;
  return DashboardGreeting.evening;
}

/// First name when there is a full name, else the username, as the website greets.
String? dashboardGreetingName({String? name, String? username}) {
  final full = name?.trim() ?? '';
  if (full.isNotEmpty) return full.split(RegExp(r'\s+')).first;
  final user = username?.trim() ?? '';
  return user.isEmpty ? null : user;
}
