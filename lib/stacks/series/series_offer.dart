import '../../services/book_requests.dart';
import '../releases/new_releases.dart' show NewRelease;
import 'series_books.dart';

/// Where the requested book sits in its series list. Same rules as the
/// website's seriesOffer.ts.
class SeriesPlace {
  /// The requested book in the list, or null when the list does not hold it.
  final String? key;

  /// Books before it that are neither in the library nor requested, in any format.
  final List<SeriesBook> earlier;

  /// Nothing in the list comes before it.
  final bool first;
  const SeriesPlace({this.key, this.earlier = const [], this.first = false});
}

/// The title and its subtitle, without the bracketed notes the sites do not agree on.
({String main, String subtitle}) _titleParts(String title) {
  final bare = title.replaceAll(RegExp(r'[(\[][^)\]]*[)\]]'), ' ');
  final main = bare.split(RegExp(r':|\s-\s')).first;
  return (main: normalizeWorkToken(main), subtitle: normalizeWorkToken(bare.substring(main.length)));
}

SeriesBook? _onlyMatch(List<SeriesBook> books, bool Function(SeriesBook) matches) {
  final found = books.where(matches).toList();
  return found.length == 1 ? found.first : null;
}

/// Books of a series can share everything before the colon, so a match has to be the only one.
SeriesBook? _findRequested(List<SeriesBook> books, SeriesTarget target) {
  final full = normalizeWorkToken(target.title ?? '');
  final wanted = _titleParts(target.title ?? '');
  // Two different subtitles are two books of a series ("Saga: Dawn" and
  // "Saga: Dusk"), so one side has to lack one.
  bool sameMain(SeriesBook b) {
    final t = _titleParts(b.title);
    return t.main == wanted.main &&
        (t.subtitle.isEmpty || wanted.subtitle.isEmpty || t.subtitle == wanted.subtitle);
  }

  final index = target.seriesIndex;
  return (full.isEmpty ? null : _onlyMatch(books, (b) => normalizeWorkToken(b.title) == full)) ??
      (wanted.main.isEmpty ? null : _onlyMatch(books, sameMain)) ??
      (index == null ? null : _onlyMatch(books, (b) => b.seriesIndex == index));
}

/// The list's own numbering wins over the one the request came with.
SeriesPlace placeInSeries(List<SeriesBook> books, SeriesTarget target) {
  final own = _findRequested(books, target);
  final position = own?.seriesIndex ?? target.seriesIndex;
  if (position == null) return SeriesPlace(key: own?.key);
  final before = [
    for (final b in books)
      if (b.key != own?.key && b.seriesIndex != null && b.seriesIndex! < position) b,
  ];
  return SeriesPlace(
    key: own?.key,
    earlier: [
      for (final b in before)
        if (b.isMissing && b.ownedBookId == null && b.requestId == null) b,
    ],
    first: before.isEmpty,
  );
}

/// The series of a requested search result. Another site's record of the
/// same book can name the series when the best one does not.
SeriesTarget? seriesTargetOfWork(BookRequestWork work) {
  final records = [work.best, ...work.records];
  final series = records.map((r) => r.series.firstOrNull).nonNulls.firstOrNull;
  if (series == null) return null;
  List<String> ids(Set<String> providers) => {
        for (final r in records)
          if (providers.contains(r.provider) && r.providerId.isNotEmpty) r.providerId,
      }.take(seriesSiteIdsLimit).toList();
  return SeriesTarget(
    name: series.name,
    author: work.authors.firstOrNull,
    title: work.title,
    seriesIndex: num.tryParse(series.index ?? ''),
    hardcoverIds: ids(const {'hardcover'}),
    audibleAsins: ids(const {'audible', 'audnexus'}),
  );
}

SeriesTarget? seriesTargetOfRequest(BookRequest request) {
  final name = request.seriesName;
  if (name == null) return null;
  return SeriesTarget(
      name: name, author: request.authors.firstOrNull, title: request.title, seriesIndex: request.seriesIndex);
}

SeriesTarget? seriesTargetOfRelease(NewRelease release) {
  final name = release.seriesName?.trim() ?? '';
  if (name.isEmpty) return null;
  return SeriesTarget(
    name: name,
    author: release.authors.firstOrNull,
    title: release.title,
    seriesIndex: release.seriesIndex,
    hardcoverIds: [?release.providerIds['hardcover']],
    audibleAsins: [?release.providerIds['audible']],
  );
}
