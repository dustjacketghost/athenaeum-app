import '../../services/api_service.dart';
import '../releases/new_releases.dart' show dayLabel;

/// Most site ids a series lookup or follow carries (SERIES_SITE_IDS_LIMIT on the server).
const seriesSiteIdsLimit = 3;

/// A series to look up, and the book of it someone just requested or is
/// looking at.
class SeriesTarget {
  final String name;
  final String? author;
  final String? title;
  final num? seriesIndex;

  /// Site ids of that book, so its series is found by id where the sites name it differently.
  final List<String> hardcoverIds;
  final List<String> audibleAsins;

  const SeriesTarget({
    required this.name,
    this.author,
    this.title,
    this.seriesIndex,
    this.hardcoverIds = const [],
    this.audibleAsins = const [],
  });
}

/// This user's follow of a series, and whether its new books are requested for them.
class SeriesFollow {
  final int id;
  final bool autoRequest;
  const SeriesFollow(this.id, {this.autoRequest = false});

  factory SeriesFollow.fromJson(Map<String, dynamic> j) =>
      SeriesFollow((j['id'] as num).toInt(), autoRequest: j['autoRequest'] == true);
}

List<String> _strings(Object? value) => [for (final v in (value as List? ?? const [])) '$v'];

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

  /// Whether this user follows the series.
  final bool followed;

  /// The user's New Releases setting already requests new books of every series they follow.
  final bool autoRequestsAllSeries;

  /// The ids the sites know this series' books by, to follow it with.
  final List<String> hardcoverIds;
  final List<String> audibleAsins;

  const SeriesBooksResult({
    required this.seriesName,
    this.seriesId,
    this.books = const [],
    this.formats = const [],
    this.hasSources = true,
    this.failedSources = const [],
    this.followed = false,
    this.autoRequestsAllSeries = false,
    this.hardcoverIds = const [],
    this.audibleAsins = const [],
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
        followed: followed,
        autoRequestsAllSeries: autoRequestsAllSeries,
        hardcoverIds: hardcoverIds,
        audibleAsins: audibleAsins,
      );

  factory SeriesBooksResult.fromJson(Map<String, dynamic> j) {
    final sources = j['sources'] as Map?;
    final siteIds = j['siteIds'] as Map? ?? const {};
    return SeriesBooksResult(
      seriesName: '${j['seriesName'] ?? ''}',
      seriesId: (j['seriesId'] as num?)?.toInt(),
      books: [
        for (final b in (j['books'] as List? ?? const []))
          if (b is Map) SeriesBook.fromJson(b.cast<String, dynamic>()),
      ],
      formats: [for (final f in (j['formats'] as List? ?? const [])) '$f'],
      hasSources: sources == null || sources['hardcover'] == true || sources['audible'] == true,
      failedSources: _strings(j['failedSources']),
      followed: j['follow'] != null,
      autoRequestsAllSeries: j['autoRequestsAllSeries'] == true,
      hardcoverIds: _strings(siteIds['hardcoverIds']),
      audibleAsins: _strings(siteIds['audibleAsins']),
    );
  }

  List<SeriesBook> get missing => [for (final b in books) if (b.isMissing) b];
}

String formatName(String format) => format == 'ebook' ? 'Ebook' : 'Audiobook';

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
  Future<SeriesBooksResult> load(SeriesTarget target);

  /// Returns `{requested: [keys], failed: [keys]}`.
  Future<({List<String> requested, List<String> failed})> request(SeriesTarget target, List<String> keys);
  Future<SeriesFollow?> findFollow(String name);
  Future<SeriesFollow> follow(SeriesTarget target, {int? seriesId, bool autoRequest = false});
  Future<SeriesFollow> setAutoRequest(int followId, bool autoRequest);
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
  Future<SeriesBooksResult> load(SeriesTarget target) async =>
      SeriesBooksResult.fromJson(await api.stacksSeriesBooks(target.name,
          author: target.author, hardcoverIds: target.hardcoverIds, audibleAsins: target.audibleAsins));
  @override
  Future<({List<String> requested, List<String> failed})> request(SeriesTarget target, List<String> keys) async {
    final res = await api.stacksRequestSeriesBooks(target.name, target.author, keys,
        hardcoverIds: target.hardcoverIds, audibleAsins: target.audibleAsins);
    return (requested: _strings(res['requested']), failed: _strings(res['failed']));
  }

  @override
  Future<SeriesFollow?> findFollow(String name) async {
    final found = await api.stacksFindFollow('series', name);
    return found == null ? null : SeriesFollow.fromJson(found);
  }

  @override
  Future<SeriesFollow> follow(SeriesTarget target, {int? seriesId, bool autoRequest = false}) async =>
      SeriesFollow.fromJson(await api.stacksFollow('series', target.name,
          seriesId: seriesId,
          author: target.author,
          autoRequest: autoRequest,
          hardcoverIds: target.hardcoverIds,
          audibleAsins: target.audibleAsins));
  @override
  Future<SeriesFollow> setAutoRequest(int followId, bool autoRequest) async =>
      SeriesFollow.fromJson(await api.stacksSetFollowAutoRequest(followId, autoRequest));
  @override
  Future<void> unfollow(int followId) => api.stacksUnfollowRelease(followId);
}
