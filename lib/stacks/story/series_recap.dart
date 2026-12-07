// "Previously in this series": the server's answer, and how a written recap
// splits into story paragraphs and "Where things stand" lines. Mirrors the
// web's story-recap-text.ts.

class StoryRecap {
  final String text;
  final DateTime? writtenAt;
  final bool outdated;
  const StoryRecap({required this.text, this.writtenAt, this.outdated = false});

  static StoryRecap? fromJson(Object? json) {
    if (json is! Map) return null;
    final text = json['text'];
    if (text is! String) return null;
    return StoryRecap(
      text: text,
      writtenAt: DateTime.tryParse('${json['writtenAt'] ?? ''}'),
      outdated: json['outdated'] == true,
    );
  }
}

class SeriesRecapBook {
  final int bookId;
  final String? title;
  final String? seriesIndex;
  final bool hasGuide;
  StoryRecap? recap;

  SeriesRecapBook({required this.bookId, this.title, this.seriesIndex, this.hasGuide = false, this.recap});

  static SeriesRecapBook? fromJson(Object? json) {
    if (json is! Map) return null;
    final id = json['bookId'];
    if (id is! int) return null;
    return SeriesRecapBook(
      bookId: id,
      title: (json['title'] as String?)?.trim(),
      seriesIndex: json['seriesIndex']?.toString(),
      hasGuide: json['hasGuide'] == true,
      recap: StoryRecap.fromJson(json['recap']),
    );
  }

  String get displayTitle => (title == null || title!.isEmpty) ? 'Untitled book' : title!;

  /// "Book 2", or null when the book has no place in the series.
  String? get numberLabel {
    final index = seriesIndex;
    if (index == null) return null;
    final n = num.tryParse(index);
    if (n == null) return 'Book $index';
    return 'Book ${n == n.roundToDouble() ? n.toInt() : n}';
  }
}

class SeriesRecapSeries {
  final int seriesId;
  final String seriesName;
  final List<SeriesRecapBook> earlier;
  const SeriesRecapSeries({required this.seriesId, required this.seriesName, required this.earlier});

  static SeriesRecapSeries? fromJson(Object? json) {
    if (json is! Map) return null;
    final id = json['seriesId'];
    if (id is! int) return null;
    final earlier = (json['earlier'] as List?)?.map(SeriesRecapBook.fromJson).whereType<SeriesRecapBook>().toList();
    return SeriesRecapSeries(seriesId: id, seriesName: '${json['seriesName'] ?? ''}', earlier: earlier ?? []);
  }
}

class SeriesRecap {
  final List<SeriesRecapSeries> series;
  final bool canWrite;
  const SeriesRecap({required this.series, required this.canWrite});

  factory SeriesRecap.fromJson(Map<String, dynamic> json) => SeriesRecap(
        series: (json['series'] as List?)
                ?.map(SeriesRecapSeries.fromJson)
                .whereType<SeriesRecapSeries>()
                .where((s) => s.earlier.isNotEmpty)
                .toList() ??
            [],
        canWrite: json['canWrite'] == true,
      );
}

class RecapParts {
  final List<String> paragraphs;

  /// The "Where things stand" lines, without their leading dash.
  final List<String> standing;
  const RecapParts(this.paragraphs, this.standing);
}

final _standingHeading = RegExp(r'^where things stand:?\s*$', caseSensitive: false);
final _bullet = RegExp(r'^[-*•]\s+');

RecapParts recapParts(String text) {
  final paragraphs = <String>[];
  final standing = <String>[];
  var current = <String>[];
  var inStanding = false;
  void flush() {
    if (current.isNotEmpty) paragraphs.add(current.join(' '));
    current = [];
  }

  for (final raw in text.split('\n')) {
    final line = raw.trim();
    if (_standingHeading.hasMatch(line)) {
      flush();
      inStanding = true;
      continue;
    }
    if (_bullet.hasMatch(line)) {
      flush();
      standing.add(line.replaceFirst(_bullet, ''));
      continue;
    }
    if (line.isEmpty) {
      flush();
      continue;
    }
    if (inStanding && standing.isNotEmpty) {
      standing[standing.length - 1] = '${standing.last} $line';
      continue;
    }
    current.add(line);
  }
  flush();
  return RecapParts(paragraphs, standing);
}

class ChapterSummary {
  final String? title;
  final String text;
  const ChapterSummary(this.title, this.text);
}

/// The guide's chapter summaries in reading order, each with its chapter
/// title when the book has one. [content] is the content route's answer.
List<ChapterSummary> chapterSummaries(Map<String, dynamic> content) {
  final guide = content['guide'];
  if (guide is! Map) return const [];
  final titles = <int, String?>{
    for (final section in (guide['sections'] as List? ?? const []).whereType<Map>())
      if (section['s'] is int) section['s'] as int: section['title'] as String?,
  };
  final out = <ChapterSummary>[];
  for (final line in (guide['summaries'] as List? ?? const []).whereType<Map>()) {
    final text = '${line['text'] ?? ''}'.trim();
    if (text.isEmpty) continue;
    final through = line['through'];
    final s = through is Map ? through['s'] : null;
    out.add(ChapterSummary(s is int ? titles[s] : null, text));
  }
  return out;
}
