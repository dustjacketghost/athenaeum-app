import '../../services/api_service.dart';
import '../../services/bookorbit_mapper.dart';
import '../dates.dart';

export '../dates.dart' show dayKey;

/// The fork's New Releases answers, parsed. Mirrors packages/types
/// new-releases.ts on the server.

class MatchedFollow {
  final int id;
  final String kind;
  final String name;
  const MatchedFollow(this.id, this.kind, this.name);

  bool get isAuthor => kind == 'author';
  String get unfollowLabel => 'Unfollow $name';
}

class NewRelease {
  final int id;
  final String title;
  final List<String> authors;
  final String? seriesName;
  final num? seriesIndex;
  final String? coverUrl;
  final String? ebookDate;
  final String? audiobookDate;
  final String releaseDate;
  final List<MatchedFollow> matchedFollows;

  /// `requested`, `dismissed` or null.
  final String? state;

  /// The book's ids on Hardcover, Audible, Amazon and Google Books, from the sites that reported it.
  final Map<String, String> providerIds;
  final String? isbn13;

  const NewRelease({
    required this.id,
    required this.title,
    required this.authors,
    required this.releaseDate,
    this.seriesName,
    this.seriesIndex,
    this.coverUrl,
    this.ebookDate,
    this.audiobookDate,
    this.matchedFollows = const [],
    this.state,
    this.providerIds = const {},
    this.isbn13,
  });

  factory NewRelease.fromJson(Map<String, dynamic> j) => NewRelease(
        id: (j['id'] as num).toInt(),
        title: '${j['title'] ?? ''}',
        authors: [for (final a in (j['authors'] as List? ?? const [])) '$a'],
        seriesName: j['seriesName'] as String?,
        seriesIndex: j['seriesIndex'] as num?,
        coverUrl: j['coverUrl'] as String?,
        ebookDate: j['ebookDate'] as String?,
        audiobookDate: j['audiobookDate'] as String?,
        releaseDate: '${j['releaseDate'] ?? ''}',
        matchedFollows: [
          for (final f in (j['matchedFollows'] as List? ?? const []))
            if (f is Map && f['id'] is num)
              MatchedFollow((f['id'] as num).toInt(), '${f['kind']}', '${f['name'] ?? ''}'),
        ],
        state: j['state'] as String?,
        providerIds: {
          for (final e in (j['providerIds'] as Map? ?? const {}).entries)
            if (e.value is String && (e.value as String).trim().isNotEmpty) '${e.key}': (e.value as String).trim(),
        },
        isbn13: switch ((j['isbn13'] as String?)?.trim()) {
          final String v when v.isNotEmpty => v,
          _ => null,
        },
      );

  NewRelease withState(String? next) => NewRelease(
        id: id,
        title: title,
        authors: authors,
        releaseDate: releaseDate,
        seriesName: seriesName,
        seriesIndex: seriesIndex,
        coverUrl: coverUrl,
        ebookDate: ebookDate,
        audiobookDate: audiobookDate,
        matchedFollows: matchedFollows,
        state: next,
        providerIds: providerIds,
        isbn13: isbn13,
      );

  bool get requested => state == 'requested';
  bool get hidden => state == 'dismissed';

  String? get seriesLine {
    final name = seriesName;
    if (name == null || name.isEmpty) return null;
    final n = seriesIndex;
    if (n == null) return name;
    return '$name #${n == n.roundToDouble() ? n.toInt() : n}';
  }

  /// "Authors you follow: Ada Lin, Bo Park", or null when no followed author matches.
  String? get followedAuthorsLine {
    final names = [for (final f in matchedFollows) if (f.isAuthor) f.name];
    return names.isEmpty ? null : 'Author${names.length == 1 ? '' : 's'} you follow: ${names.join(', ')}';
  }

  /// "Series you follow: Salt Road", or null when no followed series matches.
  String? get followedSeriesLine {
    final names = [for (final f in matchedFollows) if (!f.isAuthor) f.name];
    return names.isEmpty ? null : 'Series you follow: ${names.join(', ')}';
  }

  bool isOut([DateTime? today]) => releasedBy(releaseDate, today);

  /// Link badges for the sites that reported the book, like the website's New
  /// Releases page: Hardcover, Audible, Amazon and Google Books, then Goodreads
  /// found by ISBN.
  List<StoreLink> storeLinks({String amazonDomain = 'amazon.com'}) {
    final ids = {
      for (final k in _storeKeys)
        if (providerIds[k] != null) k: providerIds[k],
    };
    return [
      for (final b in BookOrbitMapper.providerBadges(ids, null))
        StoreLink.fromBadge(
          b,
          b['key'] == 'amazon'
              ? 'https://www.${normalizeAmazonDomain(amazonDomain)}/dp/${Uri.encodeComponent(ids['amazon']!)}'
              : b['url'] as String,
        ),
      if (isbn13 != null)
        StoreLink.fromBadge(BookOrbitMapper.providerBadge('goodreads'),
            'https://www.goodreads.com/book/isbn/${Uri.encodeComponent(isbn13!)}'),
    ];
  }
}

const _storeKeys = ['hardcover', 'audible', 'amazon', 'google'];

class StoreLink {
  final String key;
  final String label;
  final String url;

  /// File name under the server's `/assets/provider-icons/`.
  final String? icon;

  /// Letters shown when the icon can't load.
  final String mark;
  final int color;
  const StoreLink(
      {required this.key,
      required this.label,
      required this.url,
      required this.mark,
      required this.color,
      this.icon});

  factory StoreLink.fromBadge(Map<String, dynamic> b, String url) => StoreLink(
        key: b['key'] as String,
        label: b['label'] as String,
        url: url,
        icon: b['icon'] as String?,
        mark: b['mark'] as String,
        color: b['color'] as int,
      );
}

/// The Amazon stores BookOrbit's "Amazon links" setting offers.
const amazonDomains = [
  'amazon.com', 'amazon.co.uk', 'amazon.de', 'amazon.fr', 'amazon.it', 'amazon.es', 'amazon.ca',
  'amazon.com.au', 'amazon.co.jp', 'amazon.in', 'amazon.com.br', 'amazon.com.mx', 'amazon.nl',
  'amazon.se', 'amazon.pl', 'amazon.sg', 'amazon.ae', 'amazon.sa', 'amazon.tr',
];

String normalizeAmazonDomain(String? value) {
  final d = (value ?? '').trim().toLowerCase();
  return amazonDomains.contains(d) ? d : 'amazon.com';
}

class ReleaseFollow {
  final int id;
  final String kind;
  final String name;
  final String? authorHint;

  /// Whether new books of this series are requested for the user.
  final bool autoRequest;
  const ReleaseFollow(this.id, this.kind, this.name, this.authorHint, {this.autoRequest = false});

  factory ReleaseFollow.fromJson(Map<String, dynamic> j) =>
      ReleaseFollow((j['id'] as num).toInt(), '${j['kind']}', '${j['name'] ?? ''}', j['authorHint'] as String?,
          autoRequest: j['autoRequest'] == true);

  bool get isAuthor => kind == 'author';
}

class NewReleasesOverview {
  final List<NewRelease> items;
  final int followedAuthors;
  final int followedSeries;
  final bool anySource;

  /// The server's "Format to request": `ebook`, `audiobook` or `both`.
  final String defaultFormat;

  /// This user's choice, or null to follow the server default.
  final String? delivery;
  final String serverDelivery;
  final int retentionDays;
  final DateTime? lastCheckedAt;
  final int pendingChecks;

  const NewReleasesOverview({
    required this.items,
    this.followedAuthors = 0,
    this.followedSeries = 0,
    this.anySource = true,
    this.defaultFormat = 'both',
    this.delivery,
    this.serverDelivery = 'suggest',
    this.retentionDays = 30,
    this.lastCheckedAt,
    this.pendingChecks = 0,
  });

  factory NewReleasesOverview.fromJson(Map<String, dynamic> j) {
    final counts = j['followCounts'] as Map? ?? const {};
    final sources = j['sources'] as Map? ?? const {};
    final server = j['server'] as Map? ?? const {};
    final user = j['user'] as Map? ?? const {};
    return NewReleasesOverview(
      items: [
        for (final i in (j['items'] as List? ?? const []))
          if (i is Map && i['id'] is num) NewRelease.fromJson(Map<String, dynamic>.from(i)),
      ],
      followedAuthors: (counts['author'] as num?)?.toInt() ?? 0,
      followedSeries: (counts['series'] as num?)?.toInt() ?? 0,
      anySource: sources.values.any((v) => v == true),
      defaultFormat: '${server['defaultFormat'] ?? 'both'}',
      delivery: user['delivery'] as String?,
      serverDelivery: '${server['defaultDelivery'] ?? 'suggest'}',
      retentionDays: (user['retentionDays'] as num?)?.toInt() ?? 30,
      lastCheckedAt: DateTime.tryParse('${j['lastCheckedAt'] ?? ''}'),
      pendingChecks: (j['pendingChecks'] as num?)?.toInt() ?? 0,
    );
  }

  /// The delivery setting already requests new books of every followed series.
  bool get requestsAllSeries => const {'request', 'series'}.contains(delivery ?? serverDelivery);

  int get followTotal => followedAuthors + followedSeries;

  String get followSummary => 'Following $followedAuthors author${followedAuthors == 1 ? '' : 's'} '
      'and $followedSeries series';

  List<String> get defaultFormats => formatsFor(defaultFormat);
}

const releaseRetentionDays = [15, 30, 60, 90];

const releaseDeliveries = {
  'suggest': 'Suggest it to me',
  'request': 'Request it for me',
  'series': 'Request books in series I follow, suggest the rest',
};

List<String> formatsFor(String format) => format == 'both' ? const ['ebook', 'audiobook'] : [format];

String requestLabel(String format) => switch (format) {
      'ebook' => 'Request ebook',
      'audiobook' => 'Request audiobook',
      _ => 'Request both',
    };

DateTime parseReleaseDate(String value) {
  final p = value.split('-').map(int.tryParse).toList();
  return DateTime(p.isNotEmpty ? p[0] ?? 1970 : 1970, p.length > 1 ? p[1] ?? 1 : 1, p.length > 2 ? p[2] ?? 1 : 1);
}

bool releasedBy(String releaseDate, [DateTime? today]) {
  final now = today ?? DateTime.now();
  return !parseReleaseDate(releaseDate).isAfter(DateTime(now.year, now.month, now.day));
}

String monthLabel(DateTime d) => '${monthNames[d.month - 1]} ${d.year}';

String dayLabel(String value) {
  final d = parseReleaseDate(value);
  return '${monthNames[d.month - 1].substring(0, 3)} ${d.day}, ${d.year}';
}

/// "Monday, December 8, 2026".
String fullDayLabel(DateTime d) => '${weekdayNames[d.weekday - 1]}, ${monthNames[d.month - 1]} ${d.day}, ${d.year}';

class ReleaseMonth {
  final String key;
  final DateTime date;
  final List<NewRelease> items;
  ReleaseMonth(this.key, this.date, this.items);
}

/// Releases grouped by the month they come out. The list arrives soonest first.
List<ReleaseMonth> groupByMonth(List<NewRelease> items) {
  final groups = <ReleaseMonth>[];
  for (final item in items) {
    final key = item.releaseDate.length >= 7 ? item.releaseDate.substring(0, 7) : item.releaseDate;
    if (groups.isNotEmpty && groups.last.key == key) {
      groups.last.items.add(item);
    } else {
      groups.add(ReleaseMonth(key, parseReleaseDate('$key-01'), [item]));
    }
  }
  return groups;
}

/// One book on one calendar day. Both formats share an entry when they come out the same day.
class CalendarEntry {
  final NewRelease item;
  final List<String> formats;
  const CalendarEntry(this.item, this.formats);

  String get formatLabel => switch (formats) {
    ['ebook'] => 'Ebook',
    ['audiobook'] => 'Audiobook',
    ['ebook', 'audiobook'] => 'Ebook and audiobook',
    _ => 'Release',
  };
}

/// Each book's ebook and audiobook dates as calendar entries, by day, in list order.
/// A book with neither date sits on its overall release date.
Map<String, List<CalendarEntry>> calendarEntries(List<NewRelease> items) {
  final byDay = <String, List<CalendarEntry>>{};
  for (final item in items) {
    final dates = <String, List<String>>{};
    final ebook = item.ebookDate;
    final audio = item.audiobookDate;
    if (ebook != null && ebook.isNotEmpty) dates[ebook] = ['ebook'];
    if (audio != null && audio.isNotEmpty) dates[audio] = [...?dates[audio], 'audiobook'];
    if (dates.isEmpty && item.releaseDate.isNotEmpty) dates[item.releaseDate] = const [];
    for (final e in dates.entries) {
      (byDay[e.key] ??= []).add(CalendarEntry(item, e.value));
    }
  }
  return byDay;
}

/// The weeks shown for a month: from the week holding its first day to the week
/// holding its last, each starting on [firstDay] (0 = Sunday, 1 = Monday).
List<List<DateTime>> monthGrid(DateTime month, int firstDay) {
  final first = DateTime(month.year, month.month, 1);
  final last = DateTime(month.year, month.month + 1, 0);
  final lead = (first.weekday % 7 - firstDay + 7) % 7;
  var cursor = DateTime(first.year, first.month, 1 - lead);
  final weeks = <List<DateTime>>[];
  while (!cursor.isAfter(last)) {
    weeks.add([for (var i = 0; i < 7; i++) DateTime(cursor.year, cursor.month, cursor.day + i)]);
    cursor = DateTime(cursor.year, cursor.month, cursor.day + 7);
  }
  return weeks;
}

String lastCheckedLabel(DateTime at, [DateTime? now]) {
  final diff = (now ?? DateTime.now()).difference(at);
  if (diff.inMinutes < 1) return 'Last checked just now';
  if (diff.inHours < 1) return 'Last checked ${diff.inMinutes} min ago';
  if (diff.inDays < 1) return 'Last checked ${diff.inHours} hour${diff.inHours == 1 ? '' : 's'} ago';
  return 'Last checked ${diff.inDays} day${diff.inDays == 1 ? '' : 's'} ago';
}

/// The server calls New Releases makes, so the screen can be tried with
/// made-up answers.
abstract class NewReleasesClient {
  Future<Map<String, dynamic>> overview({bool includeHidden = false});
  Future<Map<String, dynamic>> follows({String? kind, String? search, int offset = 0, int limit = 50});
  Future<Map<String, dynamic>> followAll(String kind, {bool includeUnfollowed = false});
  Future<void> unfollow(int followId);
  Future<Map<String, dynamic>> setAutoRequest(int followId, bool autoRequest);
  Future<void> setHidden(int releaseId, bool hidden);
  Future<Map<String, dynamic>> request(int releaseId, List<String> formats);
  Future<Map<String, dynamic>> saveSettings(Map<String, dynamic> settings);

  /// The Amazon store the server's "Amazon links" setting points to.
  Future<String> amazonDomain();
}

class BookOrbitNewReleasesClient implements NewReleasesClient {
  final BookOrbitApiService api;
  const BookOrbitNewReleasesClient(this.api);

  @override
  Future<Map<String, dynamic>> overview({bool includeHidden = false}) =>
      api.stacksNewReleases(includeHidden: includeHidden);
  @override
  Future<Map<String, dynamic>> follows({String? kind, String? search, int offset = 0, int limit = 50}) =>
      api.stacksReleaseFollows(kind: kind, search: search, offset: offset, limit: limit);
  @override
  Future<Map<String, dynamic>> followAll(String kind, {bool includeUnfollowed = false}) =>
      api.stacksFollowAll(kind, includeUnfollowed: includeUnfollowed);
  @override
  Future<void> unfollow(int followId) => api.stacksUnfollowRelease(followId);
  @override
  Future<Map<String, dynamic>> setAutoRequest(int followId, bool autoRequest) =>
      api.stacksSetFollowAutoRequest(followId, autoRequest);
  @override
  Future<void> setHidden(int releaseId, bool hidden) => api.stacksSetReleaseHidden(releaseId, hidden);
  @override
  Future<Map<String, dynamic>> request(int releaseId, List<String> formats) =>
      api.stacksRequestRelease(releaseId, formats);
  @override
  Future<Map<String, dynamic>> saveSettings(Map<String, dynamic> settings) => api.stacksSaveReleaseSettings(settings);
  @override
  Future<String> amazonDomain() => api.stacksAmazonDomain();
}
