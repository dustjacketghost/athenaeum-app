import 'dart:math' as math;

import '../../services/bookorbit_mapper.dart';
import '../releases/new_releases.dart';
import '../series/series_books.dart' show SeriesTarget;
import '../series/series_offer.dart';

/// The fork's Discover, parsed. Mirrors packages/types discover.ts and
/// discover-hub.ts on the server, and the website's discover/lib rules.

String? _text(Object? value) => value is String && value.trim().isNotEmpty ? value.trim() : null;
List<String> _strings(Object? value) => [for (final v in (value as List? ?? const [])) '$v'];

/// The sites a suggestion can come from, the server's preferred one first.
const discoverSources = ['audible', 'goodreads'];

String discoverSourceName(String source) => BookOrbitMapper.providerBadge(source)['label'] as String;

class DiscoverLink {
  final String source;
  final String id;
  final String url;
  const DiscoverLink(this.source, this.id, this.url);

  static DiscoverLink? fromJson(Object? j) {
    if (j is! Map || _text(j['source']) == null || _text(j['id']) == null) return null;
    return DiscoverLink('${j['source']}', '${j['id']}', '${j['url'] ?? ''}');
  }

  Map<String, dynamic> toJson() => {'source': source, 'id': id, 'url': url};
}

/// What one site's readers rated a book, out of 5.
class SiteRating {
  final String source;
  final double rating;
  final int? count;
  const SiteRating(this.source, this.rating, [this.count]);
}

/// The library book a suggestion came from.
class DiscoverReason {
  final int bookId;
  final String title;

  /// `favorite`, `finished`, `book` or `library`.
  final String kind;
  const DiscoverReason(this.bookId, this.title, this.kind);

  (String, String) get words => switch (kind) {
        'favorite' => ('Because you rated ', ' highly'),
        'finished' => ('Because you finished ', ''),
        _ => ('Because you have ', ''),
      };
}

/// A book on any of Discover's shelves.
class DiscoverBook {
  final String workKey;
  final String title;
  final List<String> authors;
  final String? seriesName;

  /// As the site writes it: "2", "6.5" or "1-3".
  final String? seriesIndex;
  final String? coverUrl;
  final bool square;

  /// The same book's cover in the other shape, when a site has one.
  final String? otherCoverUrl;
  final List<DiscoverLink> links;
  final List<String> narrators;
  final String? description;
  final int? durationSeconds;
  final List<SiteRating> ratings;
  final List<DiscoverReason> reasons;
  final double score;
  final Map<String, double> sourceScores;
  final bool saved;
  final String? releaseDate;

  /// Set for a book on Coming soon, from a followed author or series.
  final NewRelease? release;

  const DiscoverBook({
    required this.workKey,
    required this.title,
    this.authors = const [],
    this.seriesName,
    this.seriesIndex,
    this.coverUrl,
    this.square = false,
    this.otherCoverUrl,
    this.links = const [],
    this.narrators = const [],
    this.description,
    this.durationSeconds,
    this.ratings = const [],
    this.reasons = const [],
    this.score = 0,
    this.sourceScores = const {},
    this.saved = false,
    this.releaseDate,
    this.release,
  });

  factory DiscoverBook.fromJson(Map<String, dynamic> j, {bool saved = false}) {
    final links = [for (final l in (j['links'] as List? ?? const [])) ?DiscoverLink.fromJson(l)];
    final ratings = [
      for (final r in (j['ratings'] as List? ?? const []))
        if (r is Map && r['rating'] is num && discoverSources.contains(r['source']))
          SiteRating('${r['source']}', (r['rating'] as num).toDouble(), (r['count'] as num?)?.toInt()),
    ];
    final only = j['rating'];
    final source = _text(j['ratingSource']) ?? (links.length == 1 ? links.first.source : null);
    if (ratings.isEmpty && only is num && only > 0 && discoverSources.contains(source)) {
      ratings.add(SiteRating(source!, only.toDouble(), (j['ratingCount'] as num?)?.toInt()));
    }
    return DiscoverBook(
      workKey: '${j['workKey'] ?? ''}',
      title: '${j['title'] ?? ''}',
      authors: _strings(j['authors']),
      seriesName: _text(j['seriesName']),
      seriesIndex: _text(j['seriesIndex']),
      coverUrl: _text(j['coverUrl']),
      square: j['coverShape'] == 'square',
      links: links,
      narrators: _strings(j['narrators']),
      description: _text(j['description']),
      durationSeconds: (j['durationSeconds'] as num?)?.toInt(),
      ratings: ratings,
      reasons: [
        for (final r in (j['reasons'] as List? ?? const []))
          if (r is Map && r['bookId'] is num)
            DiscoverReason((r['bookId'] as num).toInt(), '${r['title'] ?? ''}', '${r['kind'] ?? ''}'),
      ],
      score: (j['score'] as num?)?.toDouble() ?? 0,
      sourceScores: {
        for (final e in (j['sourceScores'] as Map? ?? const {}).entries)
          if (e.value is num) '${e.key}': (e.value as num).toDouble(),
      },
      saved: saved || j['saved'] == true,
      releaseDate: _text(j['releaseDate']),
    );
  }

  factory DiscoverBook.ofRelease(NewRelease r) {
    final audible = r.providerIds['audible'];
    return DiscoverBook(
      workKey: r.workKey ?? 'release:${r.id}',
      title: r.title,
      authors: r.authors,
      seriesName: _text(r.seriesName),
      seriesIndex: r.seriesIndex == null ? null : seriesNumber(r.seriesIndex!),
      coverUrl: _text(r.coverUrl),
      square: r.squareCover,
      otherCoverUrl: _text(r.otherCoverUrl),
      links: [
        if (audible != null)
          DiscoverLink('audible', audible, 'https://www.audible.com/pd/${Uri.encodeComponent(audible)}'),
      ],
      releaseDate: r.releaseDate,
      release: r,
    );
  }

  /// This release with the summary, narrators and length the server looked up.
  DiscoverBook withDetails(Map<String, dynamic> details) => DiscoverBook(
        workKey: workKey,
        title: title,
        authors: authors,
        seriesName: seriesName,
        seriesIndex: seriesIndex,
        coverUrl: coverUrl,
        square: square,
        otherCoverUrl: otherCoverUrl,
        links: links,
        narrators: _strings(details['narrators']),
        description: _text(details['description']),
        durationSeconds: (details['durationSeconds'] as num?)?.toInt(),
        releaseDate: releaseDate,
        release: release,
      );

  String get authorLine => authors.join(', ');

  /// The cover to show where covers are [square] or tall: the book's own of that shape when it has one.
  ({String? url, bool square}) cover({required bool square}) =>
      square != this.square && otherCoverUrl != null
          ? (url: otherCoverUrl, square: square)
          : (url: coverUrl, square: this.square);

  num? get seriesPosition => num.tryParse(RegExp(r'^\d+(\.\d+)?').stringMatch(seriesIndex ?? '') ?? '');

  /// A later book in a series the site numbered; "1-3" and "0.5" still count as a way in.
  bool get isSequel => (seriesPosition ?? 0) > 1;

  /// What the server keeps of a book on the Saved and Hidden lists. It
  /// refuses any field beyond these.
  Map<String, dynamic> toWork() => {
        'workKey': workKey,
        'title': title,
        'authors': authors,
        'coverUrl': coverUrl,
        'coverShape': square ? 'square' : 'portrait',
        'links': [for (final l in links) l.toJson()],
        if (seriesName != null) 'seriesName': seriesName,
        if (seriesIndex != null) 'seriesIndex': seriesIndex,
      };

  SeriesTarget? get seriesTarget {
    final own = release;
    if (own != null) return seriesTargetOfRelease(own);
    final name = seriesName;
    if (name == null) return null;
    return SeriesTarget(
      name: name,
      author: authors.firstOrNull,
      title: title,
      seriesIndex: seriesPosition,
      audibleAsins: [for (final l in links) if (l.source == 'audible') l.id],
    );
  }

  /// The day the book comes out when that is still ahead, or was.
  DateTime? get releaseDay {
    final value = releaseDate;
    return value != null && RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(value) ? parseReleaseDate(value) : null;
  }
}

String seriesNumber(num index) => index == index.truncate() ? '${index.truncate()}' : '$index';

/// "9h 41m", or "48m" for something short.
String listeningTime(int seconds) {
  final minutes = (seconds / 60).round();
  return minutes < 60 ? '${minutes}m' : '${minutes ~/ 60}h ${minutes % 60}m';
}

/// "812", "1.2K" or "3.4M", to sit under a rating.
String shortCount(int n) {
  String one(double v) => v.toStringAsFixed(v >= 100 ? 0 : 1).replaceFirst(RegExp(r'\.0$'), '');
  if (n < 1000) return '$n';
  if (n < 999500) return '${one(n / 1000)}K';
  return '${one(n / 1000000)}M';
}

int _rank(String? source) {
  final i = discoverSources.indexOf(source ?? '');
  return i < 0 ? discoverSources.length : i;
}

/// One book found again on a later page, usually by the other site. The same
/// site with the same reasons is a fresher copy, which adds no new votes.
DiscoverBook _merge(DiscoverBook a, DiscoverBook b) {
  if (a.links.length == 1 &&
      b.links.length == 1 &&
      a.links.first.source == b.links.first.source &&
      a.reasons.isNotEmpty &&
      a.reasons.map((r) => r.bookId).join(',') == b.reasons.map((r) => r.bookId).join(',')) {
    return b;
  }
  final laterFirst = _rank(b.links.firstOrNull?.source) < _rank(a.links.firstOrNull?.source);
  final (first, second) = laterFirst ? (b, a) : (a, b);
  final scores = <String, double>{};
  for (final source in discoverSources) {
    final parts = [?a.sourceScores[source], ?b.sourceScores[source]];
    if (parts.isEmpty) continue;
    scores[source] = source == 'goodreads' ? parts.reduce(math.max) : parts.reduce((x, y) => x + y);
  }
  final rated = {for (final r in [...second.ratings, ...first.ratings]) r.source: r};
  return DiscoverBook(
    workKey: first.workKey,
    title: first.title,
    authors: first.authors,
    seriesName: first.seriesName,
    seriesIndex: first.seriesIndex,
    coverUrl: first.coverUrl ?? second.coverUrl,
    square: first.coverUrl != null ? first.square : second.square,
    links: [
      ...a.links,
      for (final l in b.links)
        if (!a.links.any((k) => k.source == l.source)) l,
    ]..sort((x, y) => _rank(x.source) - _rank(y.source)),
    narrators: first.narrators.isNotEmpty ? first.narrators : second.narrators,
    description: first.description ?? second.description,
    durationSeconds: first.durationSeconds ?? second.durationSeconds,
    ratings: [for (final s in discoverSources) ?rated[s]],
    reasons: [
      ...a.reasons,
      for (final r in b.reasons)
        if (!a.reasons.any((k) => k.bookId == r.bookId)) r,
    ],
    score: scores.values.fold(0, (sum, v) => sum + v),
    sourceScores: scores,
    saved: first.saved,
    releaseDate: first.releaseDate,
  );
}

/// Adds a page to the list so far, best first.
List<DiscoverBook> mergePages(List<DiscoverBook> previous, List<DiscoverBook> page) {
  final works = {for (final b in previous) b.workKey: b};
  for (final b in page) {
    final known = works[b.workKey];
    works[b.workKey] = known == null ? b : _merge(known, b);
  }
  final all = works.values.toList();
  // List.sort may swap equals, which would shuffle covers between pages.
  final order = {for (final (i, b) in all.indexed) b.workKey: i};
  return all
    ..sort((a, b) {
      final by = b.score.compareTo(a.score);
      return by != 0 ? by : order[a.workKey]! - order[b.workKey]!;
    });
}

/// What For you starts from.
class DiscoverSeed {
  final String path;
  final Map<String, String> query;
  final String label;

  /// A choice that was itself a request for these books, so it looks them up at once.
  final bool asked;
  const DiscoverSeed._(this.path, this.label, {this.query = const {}, this.asked = false});

  static const reading = DiscoverSeed._('library', 'Your reading');
  factory DiscoverSeed.collection(int id, String name) => DiscoverSeed._('collections/$id', name);
  factory DiscoverSeed.scope(int id, String name) => DiscoverSeed._('scopes/$id', name);
  factory DiscoverSeed.books(List<int> ids) => DiscoverSeed._(
      'picked/${ids.join(',')}', '${ids.length} chosen book${ids.length == 1 ? '' : 's'}',
      asked: true);

  /// "More like this", by the site the book was first found on.
  static DiscoverSeed? like(DiscoverBook book) {
    final link = book.links.where((l) => discoverSources.contains(l.source)).firstOrNull;
    if (link == null) return null;
    return DiscoverSeed._(
      'like/${link.source}/${Uri.encodeComponent(link.id)}',
      'Like ${book.title}',
      query: {'title': book.title, if (book.authors.isNotEmpty) 'author': book.authors.first},
      asked: true,
    );
  }

  /// How many books can be picked to start from.
  static const maxPicked = 12;

  String get key => '$path?${query.values.join('|')}';
}

/// How minimum ratings from two sites combine.
const ratingMatchModes = {
  'available': 'Check available ratings',
  'all': 'Require every selected rating',
  'any': 'Accept any qualifying rating',
};

/// The filters over For you. They narrow what is loaded and never ask a site.
class DiscoverFilters {
  /// `all`, `audio` (found on Audible) or `book` (found on Goodreads).
  final String format;

  /// Out of 5, by site.
  final Map<String, double> minRatings;
  final String match;
  final bool skipSequels;
  const DiscoverFilters({
    this.format = 'all',
    this.minRatings = const {},
    this.match = 'available',
    this.skipSequels = false,
  });

  factory DiscoverFilters.fromJson(Object? j) {
    if (j is! Map) return const DiscoverFilters();
    return DiscoverFilters(
      format: const ['audio', 'book'].contains(j['format']) ? '${j['format']}' : 'all',
      minRatings: {
        for (final e in (j['minRatings'] as Map? ?? const {}).entries)
          if (e.value is num && discoverSources.contains(e.key)) '${e.key}': (e.value as num).toDouble(),
      },
      match: ratingMatchModes.containsKey(j['match']) ? '${j['match']}' : 'available',
      skipSequels: j['skipSequels'] == true,
    );
  }

  Map<String, dynamic> toJson() =>
      {'format': format, 'minRatings': minRatings, 'match': match, 'skipSequels': skipSequels};

  DiscoverFilters copyWith({String? format, Map<String, double>? minRatings, String? match, bool? skipSequels}) =>
      DiscoverFilters(
        format: format ?? this.format,
        minRatings: minRatings ?? this.minRatings,
        match: match ?? this.match,
        skipSequels: skipSequels ?? this.skipSequels,
      );

  /// The minimums that count: set, and for a site that is on.
  Map<String, double> cutoffs(List<String> sources) => {
        for (final s in sources)
          if ((minRatings[s] ?? 0) > 0) s: minRatings[s]!,
      };

  bool passes(DiscoverBook b, List<String> sources) {
    // With one site on there is only one format to have.
    if (sources.length > 1) {
      if (format == 'audio' && !b.links.any((l) => l.source == 'audible')) return false;
      if (format == 'book' && !b.links.any((l) => l.source == 'goodreads')) return false;
    }
    if (skipSequels && b.isSequel) return false;
    final least = cutoffs(sources);
    if (least.isEmpty) return true;
    final ratings = b.ratings.where((r) => sources.contains(r.source));
    if (match == 'available') return ratings.isNotEmpty && ratings.every((r) => r.rating >= (least[r.source] ?? 0));
    bool meets(MapEntry<String, double> c) => ratings.any((r) => r.source == c.key && r.rating >= c.value);
    return match == 'any' ? least.entries.any(meets) : least.entries.every(meets);
  }
}

/// A loose spelling of a name, so hiding one takes effect here before the
/// server applies its own.
String nameKey(String name) =>
    name.toLowerCase().replaceAll(RegExp(r'[^\p{L}\p{N}]+', unicode: true), ' ').trim();

/// A book asked for from Discover in the last 30 days.
class RequestedBook {
  final String title;
  final List<String> authors;
  final String? seriesName;
  final String? seriesIndex;
  final String? coverUrl;
  final DateTime? requestedAt;
  final List<({int id, String mediaKind, String status, bool canCancel})> requests;
  const RequestedBook({
    required this.title,
    required this.authors,
    required this.requests,
    this.seriesName,
    this.seriesIndex,
    this.coverUrl,
    this.requestedAt,
  });

  factory RequestedBook.fromJson(Map<String, dynamic> j) => RequestedBook(
        title: '${j['title'] ?? ''}',
        authors: _strings(j['authors']),
        seriesName: _text(j['seriesName']),
        seriesIndex: j['seriesIndex'] is num ? seriesNumber(j['seriesIndex'] as num) : null,
        coverUrl: _text(j['coverUrl']),
        requestedAt: DateTime.tryParse('${j['requestedAt'] ?? ''}')?.toLocal(),
        requests: [
          for (final r in (j['requests'] as List? ?? const []))
            if (r is Map && r['id'] is num)
              (
                id: (r['id'] as num).toInt(),
                mediaKind: '${r['mediaKind']}',
                status: '${r['status']}',
                canCancel: r['canCancel'] == true,
              ),
        ],
      );

  bool has(String kind) => requests.any((r) => r.mediaKind == kind);
  List<int> get cancellable => [for (final r in requests) if (r.canCancel) r.id];

  /// Both formats share one badge while they stand at the same step.
  Set<String> get statuses => {for (final r in requests) r.status};
}

/// A book hidden on For you or Coming soon.
class HiddenBook {
  /// Sent back to show the book again.
  final String key;
  final String workKey;
  final String title;
  final List<String> authors;
  final String? seriesName;
  final String? seriesIndex;
  final String? coverUrl;
  final bool square;
  final bool alreadyRead;
  const HiddenBook({
    required this.key,
    required this.workKey,
    required this.title,
    required this.authors,
    this.seriesName,
    this.seriesIndex,
    this.coverUrl,
    this.square = false,
    this.alreadyRead = false,
  });

  factory HiddenBook.fromJson(Map<String, dynamic> j) => HiddenBook(
        key: '${j['key'] ?? ''}',
        workKey: '${j['workKey'] ?? ''}',
        title: '${j['title'] ?? ''}',
        authors: _strings(j['authors']),
        seriesName: _text(j['seriesName']),
        seriesIndex: _text(j['seriesIndex']),
        coverUrl: _text(j['coverUrl']),
        square: j['coverShape'] == 'square',
        alreadyRead: j['reason'] == 'read',
      );
}

/// The day one or both formats of a book come out.
typedef ReleaseDay = ({String day, bool ebook, bool audiobook});

List<ReleaseDay> releaseDays(NewRelease r) {
  final days = {?r.ebookDate, ?r.audiobookDate}.where((d) => d.isNotEmpty).toList()..sort();
  return [for (final d in days) (day: d, ebook: r.ebookDate == d, audiobook: r.audiobookDate == d)];
}

/// Books by the day they come out, keeping the order they arrive in.
List<({String day, List<DiscoverBook> books})> byReleaseDay(Iterable<DiscoverBook> books) {
  final days = <String, List<DiscoverBook>>{};
  for (final b in books) {
    (days[b.releaseDate ?? ''] ??= []).add(b);
  }
  return [for (final e in days.entries) (day: e.key, books: e.value)];
}
