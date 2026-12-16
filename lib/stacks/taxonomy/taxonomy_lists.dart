import 'package:flutter/foundation.dart';

/// The website's starting tag groups, in the order its pickers show them
/// (`DEFAULT_TAG_GROUPS` in the website's shared types). Other groups follow
/// A to Z.
const List<String> defaultTagGroups = [
  'Romance tropes',
  'Creatures & magic',
  'Mood & style',
  'Setting & time',
  'Characters & plot',
  'Themes',
  'Identity & representation',
  'Non-fiction subjects',
];

/// Lower case with single spaces, the way the server matches list words.
String pickerKey(String word) => word.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');

int byName(String a, String b) => a.toLowerCase().compareTo(b.toLowerCase());

/// The genre and tag lists as the website's `GET /genre-policy` sends them.
/// [fromLists] is true only while the lists are switched on (Settings >
/// Metadata > Genres & Tags); the pickers are offered only then.
@immutable
class GenreTagLists {
  final bool fromLists;
  final List<String> genres;
  final List<String> tags;

  /// Tag name to its group heading.
  final Map<String, String> tagGroups;

  const GenreTagLists({
    required this.fromLists,
    this.genres = const [],
    this.tags = const [],
    this.tagGroups = const {},
  });

  static const off = GenreTagLists(fromLists: false);

  factory GenreTagLists.fromJson(Map<String, dynamic> json) {
    List<String> words(Object? raw) =>
        [for (final w in raw is List ? raw : const []) if (w is String && w.trim().isNotEmpty) w]..sort(byName);
    final groups = <String, String>{};
    final rawGroups = json['tagGroups'];
    if (rawGroups is Map) {
      rawGroups.forEach((tag, group) {
        if (tag is String && group is String && group.trim().isNotEmpty) groups[tag] = group;
      });
    }
    return GenreTagLists(
      fromLists: json['fromLists'] == true,
      genres: List.unmodifiable(words(json['genres'])),
      tags: List.unmodifiable(words(json['tags'])),
      tagGroups: Map.unmodifiable(groups),
    );
  }

  Set<String> get _keys => {...genres.map(pickerKey), ...tags.map(pickerKey)};

  bool holds(String word) => _keys.contains(pickerKey(word));

  /// The lists with one more word, as the server answered after adding it.
  GenreTagLists withWord(String name, String kind) {
    if (kind == 'genre') {
      return GenreTagLists(
        fromLists: fromLists,
        genres: List<String>.unmodifiable(<String>[...genres, name]..sort(byName)),
        tags: tags,
        tagGroups: tagGroups,
      );
    }
    return GenreTagLists(
      fromLists: fromLists,
      genres: genres,
      tags: List<String>.unmodifiable(<String>[...tags, name]..sort(byName)),
      tagGroups: tagGroups,
    );
  }
}

/// Tags under one heading in the picker. [name] is null for tags in no group.
@immutable
class TagGroup {
  final String? name;
  final List<String> tags;
  const TagGroup(this.name, this.tags);
}

int compareGroups(String a, String b) {
  int at(String name) => defaultTagGroups.indexWhere((g) => g.toLowerCase() == name.toLowerCase());
  final ai = at(a);
  final bi = at(b);
  if (ai >= 0 && bi >= 0) return ai - bi;
  if (ai >= 0) return -1;
  if (bi >= 0) return 1;
  return byName(a, b);
}

/// The tags under their headings, each A to Z, with ungrouped tags last.
/// Empty groups are left out. Same order as the website's panel.
List<TagGroup> groupTags(Iterable<String> tags, Map<String, String> tagGroups) {
  final byGroup = <String, List<String>>{};
  final loose = <String>[];
  for (final tag in tags) {
    final group = tagGroups[tag];
    if (group == null || group.isEmpty) {
      loose.add(tag);
    } else {
      (byGroup[group] ??= []).add(tag);
    }
  }
  final names = byGroup.keys.toList()..sort(compareGroups);
  return [
    for (final name in names) TagGroup(name, byGroup[name]!..sort(byName)),
    if (loose.isNotEmpty) TagGroup(null, loose..sort(byName)),
  ];
}

bool matchesQuery(String word, String query) {
  final needle = pickerKey(query);
  return needle.isEmpty || pickerKey(word).contains(needle);
}

/// The words in one of the editor's comma-separated boxes.
List<String> splitWords(String text) =>
    [for (final w in text.split(',')) if (w.trim().isNotEmpty) w.trim()];

String joinWords(List<String> words) => words.join(', ');

bool hasWord(List<String> words, String word) {
  final key = pickerKey(word);
  return words.any((w) => pickerKey(w) == key);
}

/// [words] with [word] taken out if it was there (any spelling of case and
/// spaces), or added at the end if it wasn't.
List<String> toggleWord(List<String> words, String word) {
  final key = pickerKey(word);
  return hasWord(words, word) ? [for (final w in words) if (pickerKey(w) != key) w] : [...words, word];
}
