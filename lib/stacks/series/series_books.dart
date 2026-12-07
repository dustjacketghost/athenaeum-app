import '../../services/api_service.dart';
import '../releases/new_releases.dart' show dayLabel;

/// The fork's series pop-up: every book of a series and where each stands
/// for this user. Mirrors SeriesBooksResult in packages/types new-releases.ts.
class SeriesBook {
  final String key;
  final String title;
  final List<String> authors;
  final num? seriesIndex;
  final String? coverUrl;
  final String? releasedOn;
  final String? comingOn;
  final bool comingSoon;

  /// `owned`, `requested` or `missing`.
  final String status;
  final List<String> missingFormats;
  final int? ownedBookId;
  final int? requestId;

  const SeriesBook({
    required this.key,
    required this.title,
    this.authors = const [],
    this.seriesIndex,
    this.coverUrl,
    this.releasedOn,
    this.comingOn,
    this.comingSoon = false,
    this.status = 'missing',
    this.missingFormats = const [],
    this.ownedBookId,
    this.requestId,
  });

  factory SeriesBook.fromJson(Map<String, dynamic> j) => SeriesBook(
        key: '${j['key']}',
        title: '${j['title'] ?? ''}',
        authors: [for (final a in (j['authors'] as List? ?? const [])) '$a'],
        seriesIndex: j['seriesIndex'] as num?,
        coverUrl: j['coverUrl'] as String?,
        releasedOn: j['releasedOn'] as String?,
        comingOn: j['comingOn'] as String?,
        comingSoon: j['comingSoon'] == true,
        status: '${j['status'] ?? 'missing'}',
        missingFormats: [for (final f in (j['missingFormats'] as List? ?? const [])) '$f'],
        ownedBookId: (j['ownedBookId'] as num?)?.toInt(),
        requestId: (j['requestId'] as num?)?.toInt(),
      );

  bool get isMissing => status == 'missing';

  SeriesBook asRequested() => SeriesBook(
        key: key,
        title: title,
        authors: authors,
        seriesIndex: seriesIndex,
        coverUrl: coverUrl,
        releasedOn: releasedOn,
        comingOn: comingOn,
        comingSoon: comingSoon,
        status: 'requested',
        ownedBookId: ownedBookId,
        requestId: requestId,
      );

  String? get numberLabel {
    final n = seriesIndex;
    if (n == null) return null;
    return 'Book ${n == n.truncate() ? n.toInt() : n}';
  }

  String? get dateLine {
    if (releasedOn != null) return 'Out ${dayLabel(releasedOn!)}';
    if (comingOn != null) return 'Coming ${dayLabel(comingOn!)}';
    return null;
  }

  /// "Missing Audiobook" when only some of the asked-for formats are missing.
  String? partlyLabel(List<String> asked) {
    if (!isMissing || missingFormats.isEmpty || missingFormats.length == asked.length) return null;
    return 'Missing ${formatList(missingFormats.map(formatName))}';
  }
}

class SeriesBooksResult {
  final String seriesName;
  final int? seriesId;
  final List<SeriesBook> books;
  final List<String> formats;
  final bool hasSources;
  final List<String> failedSources;

  const SeriesBooksResult({
    required this.seriesName,
    this.seriesId,
    this.books = const [],
    this.formats = const [],
    this.hasSources = true,
    this.failedSources = const [],
  });

  /// The same list with [keys] shown as requested, used until a fresh
  /// lookup confirms them.
  SeriesBooksResult withRequested(Set<String> keys) => SeriesBooksResult(
        seriesName: seriesName,
        seriesId: seriesId,
        books: [for (final b in books) keys.contains(b.key) && b.isMissing ? b.asRequested() : b],
        formats: formats,
        hasSources: hasSources,
        failedSources: failedSources,
      );

  factory SeriesBooksResult.fromJson(Map<String, dynamic> j) {
    final sources = j['sources'] as Map?;
    return SeriesBooksResult(
      seriesName: '${j['seriesName'] ?? ''}',
      seriesId: (j['seriesId'] as num?)?.toInt(),
      books: [
        for (final b in (j['books'] as List? ?? const []))
          if (b is Map) SeriesBook.fromJson(b.cast<String, dynamic>()),
      ],
      formats: [for (final f in (j['formats'] as List? ?? const [])) '$f'],
      hasSources: sources == null || sources['hardcover'] == true || sources['audible'] == true,
      failedSources: [for (final s in (j['failedSources'] as List? ?? const [])) '$s'],
    );
  }

  List<SeriesBook> get missing => [for (final b in books) if (b.isMissing) b];
  bool get hasComingSoon => books.any((b) => b.comingSoon);
}

String formatName(String format) => format == 'ebook' ? 'E-book' : 'Audiobook';

String formatList(Iterable<String> items) {
  final list = items.toList();
  if (list.length <= 1) return list.join();
  if (list.length == 2) return '${list[0]} and ${list[1]}';
  return '${list.sublist(0, list.length - 1).join(', ')}, and ${list.last}';
}

/// The server calls the pop-up makes, so it can be tried with made-up answers.
abstract class SeriesBooksClient {
  Future<bool> allowed();
  Future<bool> canRequest();
  Future<SeriesBooksResult> load(String name, String? author);

  /// Returns `{requested: [keys], failed: [keys]}`.
  Future<({List<String> requested, List<String> failed})> request(String name, String? author, List<String> keys);
  Future<int?> findFollow(String name);
  Future<int> follow(String name, int? seriesId);
  Future<void> unfollow(int followId);
}

class BookOrbitSeriesBooksClient implements SeriesBooksClient {
  final BookOrbitApiService api;
  const BookOrbitSeriesBooksClient(this.api);

  @override
  Future<bool> allowed() => api.stacksNewReleasesAvailable();
  @override
  Future<bool> canRequest() => api.stacksCanRequestBooks();
  @override
  Future<SeriesBooksResult> load(String name, String? author) async =>
      SeriesBooksResult.fromJson(await api.stacksSeriesBooks(name, author: author));
  @override
  Future<({List<String> requested, List<String> failed})> request(
      String name, String? author, List<String> keys) async {
    final res = await api.stacksRequestSeriesBooks(name, author, keys);
    return (
      requested: [for (final k in (res['requested'] as List? ?? const [])) '$k'],
      failed: [for (final k in (res['failed'] as List? ?? const [])) '$k'],
    );
  }

  @override
  Future<int?> findFollow(String name) async => ((await api.stacksFindFollow('series', name))?['id'] as num?)?.toInt();
  @override
  Future<int> follow(String name, int? seriesId) async =>
      ((await api.stacksFollow('series', name, seriesId: seriesId))['id'] as num).toInt();
  @override
  Future<void> unfollow(int followId) => api.stacksUnfollowRelease(followId);
}
