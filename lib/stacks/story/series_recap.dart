import 'constellations.dart' show tieText;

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

/// A tie of a cast member, read from that member's side.
class StoryCastTie {
  final String type;
  final bool outgoing;
  final bool symmetric;
  final String label;
  final String otherName;
  const StoryCastTie({
    required this.type,
    required this.outgoing,
    required this.symmetric,
    required this.label,
    required this.otherName,
  });

  static StoryCastTie? fromJson(Object? json) {
    if (json is! Map) return null;
    final type = json['type'];
    final other = json['otherName'];
    if (type is! String || other is! String) return null;
    return StoryCastTie(
      type: type,
      outgoing: json['outgoing'] == true,
      symmetric: json['symmetric'] == true,
      label: '${json['label'] ?? ''}',
      otherName: other,
    );
  }
}

/// Someone a recap may name, as the book's story guide leaves them at its end.
class StoryCastMember {
  final String name;
  final String kind;
  final List<String> aliases;
  final String? note;
  final List<StoryCastTie> ties;
  const StoryCastMember({required this.name, required this.kind, this.aliases = const [], this.note, this.ties = const []});

  static StoryCastMember? fromJson(Object? json) {
    if (json is! Map) return null;
    final name = json['name'];
    if (name is! String || name.trim().isEmpty) return null;
    return StoryCastMember(
      name: name,
      kind: '${json['kind'] ?? 'character'}',
      aliases: (json['aliases'] as List? ?? const []).whereType<String>().toList(),
      note: json['note'] as String?,
      ties: (json['ties'] as List? ?? const []).map(StoryCastTie.fromJson).whereType<StoryCastTie>().toList(),
    );
  }
}

class SeriesRecapBook {
  final int bookId;
  final String? title;
  final String? seriesIndex;
  final bool hasGuide;
  StoryRecap? recap;

  /// The people and groups of the book's guide, for tappable names. Empty
  /// from a server older than tappable names.
  final List<StoryCastMember> cast;

  SeriesRecapBook({
    required this.bookId,
    this.title,
    this.seriesIndex,
    this.hasGuide = false,
    this.recap,
    this.cast = const [],
  });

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
      cast: (json['cast'] as List? ?? const []).map(StoryCastMember.fromJson).whereType<StoryCastMember>().toList(),
    );
  }

  String get displayTitle => (title == null || title!.isEmpty) ? 'Untitled book' : title!;

  /// "Book 2", or null when the book has no place in the series.
  String? get numberLabel {
    final n = number;
    return n == null ? null : 'Book $n';
  }

  /// "2" for book 2.0, or null when the book has no place in the series.
  String? get number {
    final index = seriesIndex;
    if (index == null) return null;
    final n = num.tryParse(index);
    if (n == null) return index;
    return '${n == n.roundToDouble() ? n.toInt() : n}';
  }
}

/// "The story so far": one recap of a series' earlier books together.
class SeriesStorySoFar {
  final String text;
  final DateTime? writtenAt;
  final bool outdated;
  final int bookCount;
  const SeriesStorySoFar({required this.text, this.writtenAt, this.outdated = false, this.bookCount = 0});

  static SeriesStorySoFar? fromJson(Object? json) {
    if (json is! Map) return null;
    final text = json['text'];
    if (text is! String) return null;
    return SeriesStorySoFar(
      text: text,
      writtenAt: DateTime.tryParse('${json['writtenAt'] ?? ''}'),
      outdated: json['outdated'] == true,
      bookCount: json['bookCount'] is int ? json['bookCount'] as int : 0,
    );
  }
}

/// The story so far needs this many earlier books with recaps; matches the server.
const storySoFarMinBooks = 2;

class SeriesRecapSeries {
  final int seriesId;
  final String seriesName;
  final List<SeriesRecapBook> earlier;

  /// Null until written, and from a server older than the story so far.
  SeriesStorySoFar? storySoFar;

  /// The server answered with the story so far field, so it can write one.
  final bool knowsStorySoFar;

  SeriesRecapSeries({
    required this.seriesId,
    required this.seriesName,
    required this.earlier,
    this.storySoFar,
    this.knowsStorySoFar = false,
  });

  static SeriesRecapSeries? fromJson(Object? json) {
    if (json is! Map) return null;
    final id = json['seriesId'];
    if (id is! int) return null;
    final earlier = (json['earlier'] as List?)?.map(SeriesRecapBook.fromJson).whereType<SeriesRecapBook>().toList();
    return SeriesRecapSeries(
      seriesId: id,
      seriesName: '${json['seriesName'] ?? ''}',
      earlier: earlier ?? [],
      storySoFar: SeriesStorySoFar.fromJson(json['storySoFar']),
      knowsStorySoFar: json.containsKey('storySoFar'),
    );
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

/// A tie of a recap person, with the earlier book it was first found in when
/// the person spans several books.
class RecapPersonTie {
  final StoryCastTie tie;
  final String? bookNumber;
  const RecapPersonTie(this.tie, this.bookNumber);

  String get text => tieText(
        type: tie.type,
        outgoing: tie.outgoing,
        symmetric: tie.symmetric,
        label: tie.label,
        otherName: tie.otherName,
      );
}

/// Someone named in a recap, merged across the earlier books. [bookNumber]
/// is the book the note comes from.
class RecapPerson {
  final String name;
  final String kind;
  final List<String> aliases = [];
  String? note;
  final List<RecapPersonTie> ties = [];

  String? bookNumber;

  /// The latest earlier book with this person, for Constellations.
  int? bookId;
  String? latestBookNumber;

  RecapPerson(this.name, this.kind);
}

/// How many ties a name's card shows; the cast already puts telling ones first.
const recapPersonMaxTies = 4;

String _foldName(String name) => name.trim().toLowerCase();

String _tieKey(StoryCastTie tie) => '${tie.type}|${tie.outgoing || tie.symmetric ? 'out' : 'in'}|${_foldName(tie.otherName)}';

/// One person per name across the earlier books, oldest first, so the newest
/// book's note wins and each tie keeps the book it was first found in. People
/// of different books are matched by any shared name; two people of one book
/// never are. Mirrors the web's recap-names.ts.
List<RecapPerson> mergeCasts(List<SeriesRecapBook> books) {
  final people = <RecapPerson>[];
  final byName = <String, RecapPerson>{};
  final spansBooks = books.where((b) => b.cast.isNotEmpty).length > 1;
  for (final book in books) {
    final fromThisBook = <RecapPerson>{};
    for (final member in book.cast) {
      final names = [member.name, ...member.aliases];
      RecapPerson? found;
      for (final name in names) {
        final candidate = byName[_foldName(name)];
        if (candidate != null && candidate.kind == member.kind && !fromThisBook.contains(candidate)) {
          found = candidate;
          break;
        }
      }
      final person = found ?? RecapPerson(member.name, member.kind);
      if (found == null) people.add(person);
      fromThisBook.add(person);
      if (member.note != null) {
        person.note = member.note;
        person.bookNumber = book.number;
      }
      person.bookId = book.bookId;
      person.latestBookNumber = book.number;
      final known = {person.name, ...person.aliases}.map(_foldName).toSet();
      for (final name in names) {
        if (known.add(_foldName(name))) person.aliases.add(name);
      }
      for (final tie in member.ties) {
        person.ties.add(RecapPersonTie(tie, spansBooks ? book.number : null));
      }
      for (final name in names) {
        byName.putIfAbsent(_foldName(name), () => person);
      }
    }
  }
  final owners = _soleOwners(people);
  for (final person in people) {
    final distinct = _distinctTies(person.ties, owners);
    person.ties
      ..clear()
      ..addAll(distinct);
  }
  return people;
}

/// Each folded name with the one person it belongs to; a name two people
/// share maps to null.
Map<String, RecapPerson?> _soleOwners(List<RecapPerson> people) {
  final owners = <String, RecapPerson?>{};
  for (final person in people) {
    for (final name in [person.name, ...person.aliases]) {
      final key = _foldName(name);
      owners[key] = !owners.containsKey(key) || identical(owners[key], person) ? person : null;
    }
  }
  return owners;
}

/// One tie per relationship once the other side's names are merged too
/// ("Wren" in book 1, "Wren Hale" in book 2), keeping the first, which
/// carries the earliest book.
List<RecapPersonTie> _distinctTies(List<RecapPersonTie> ties, Map<String, RecapPerson?> owners) {
  final seen = <String>{};
  final out = <RecapPersonTie>[];
  for (final t in ties) {
    final other = owners[_foldName(t.tie.otherName)]?.name ?? t.tie.otherName;
    final tie = StoryCastTie(type: t.tie.type, outgoing: t.tie.outgoing, symmetric: t.tie.symmetric, label: t.tie.label, otherName: other);
    if (!seen.add(_tieKey(tie))) continue;
    out.add(RecapPersonTie(tie, t.bookNumber));
  }
  return out;
}

class RecapSegment {
  final String text;
  final RecapPerson? person;
  const RecapSegment(this.text, this.person);
}

final _capital = RegExp(r'^\p{Lu}', unicode: true);

/// Splits recap text into plain runs and names of people in the cast. Longer
/// names win; a name two people share, or a short or lowercase one, stays
/// plain.
List<RecapSegment> recapSegments(String text, List<RecapPerson> people) {
  final owners = <String, RecapPerson?>{};
  for (final person in people) {
    for (final raw in [person.name, ...person.aliases]) {
      final name = raw.trim();
      if (name.length < 3 || !_capital.hasMatch(name)) continue;
      final owner = owners[name];
      owners[name] = !owners.containsKey(name) || owner == person ? person : null;
    }
  }
  final names = owners.entries.where((e) => e.value != null).map((e) => e.key).toList()
    ..sort((a, b) => b.length.compareTo(a.length));
  if (text.isEmpty) return const [];
  if (names.isEmpty) return [RecapSegment(text, null)];
  final pattern = RegExp(
    '(?<![\\p{L}\\p{N}])(?:${names.map(RegExp.escape).join('|')})(?![\\p{L}\\p{N}])',
    unicode: true,
  );
  final out = <RecapSegment>[];
  var last = 0;
  for (final match in pattern.allMatches(text)) {
    if (match.start > last) out.add(RecapSegment(text.substring(last, match.start), null));
    out.add(RecapSegment(match[0]!, owners[match[0]!]));
    last = match.end;
  }
  if (last < text.length) out.add(RecapSegment(text.substring(last), null));
  return out;
}
