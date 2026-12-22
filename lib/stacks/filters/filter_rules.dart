import 'dart:convert';

import '../../l10n/app_localizations.dart';
import 'filter_fields.dart';

/// The library's stacked BookOrbit filter, kept as the JSON of a rule group
/// in the library screen's filter value (and its saved setting), and sent to
/// the server as `rules.<base64 JSON>`. The app-only Downloaded rule rides in
/// the same group and is taken out before the server sees it.

Map<String, dynamic> emptyGroup() => {'type': 'group', 'join': 'AND', 'rules': <Map<String, dynamic>>[]};

/// The group in [json]; null when it isn't one.
Map<String, dynamic>? decodeFilterGroup(String? json) {
  if (json == null || json.isEmpty) return null;
  try {
    final raw = jsonDecode(json);
    if (raw is! Map || raw['type'] != 'group' || raw['rules'] is! List) return null;
    return _copy(raw) as Map<String, dynamic>;
  } catch (_) {
    return null;
  }
}

Object? _copy(Object? v) {
  if (v is Map) return {for (final e in v.entries) '${e.key}': _copy(e.value)};
  if (v is List) return [for (final e in v) _copy(e)];
  return v;
}

/// The group as the library keeps it, or null when it holds no rule.
String? encodeFilterGroup(Map<String, dynamic>? group) {
  final rules = group?['rules'] as List?;
  if (group == null || rules == null || rules.isEmpty) return null;
  return jsonEncode(group);
}

List<Map<String, dynamic>> _nodes(Map<String, dynamic>? group) =>
    [for (final n in (group?['rules'] as List? ?? const [])) if (n is Map<String, dynamic>) n];

/// Whether the top of the group has the app-only Downloaded rule, and which way.
/// Null when it hasn't: true keeps downloaded books, false the others.
bool? downloadedRule(Map<String, dynamic>? group) {
  for (final n in _nodes(group)) {
    if (n['type'] == 'rule' && n['field'] == downloadedField) return n['operator'] != 'isMissing';
  }
  return null;
}

/// Downloaded is checked on the phone after the server answers, so it can
/// only narrow the books down. An any-of group with Downloaded at its top
/// (made in the Advanced builder) keeps Downloaded beside the group instead
/// of inside it, which the panel then shows as two filters.
Map<String, dynamic> liftDownloaded(Map<String, dynamic> group) {
  if (group['join'] != 'OR') return group;
  bool isDownloaded(Map<String, dynamic> n) => n['type'] == 'rule' && n['field'] == downloadedField;
  final nodes = _nodes(group);
  final downloaded = nodes.where(isDownloaded).toList();
  if (downloaded.isEmpty) return group;
  final rest = nodes.where((n) => !isDownloaded(n)).toList();
  return {
    'type': 'group',
    'join': 'AND',
    'rules': [
      downloaded.first,
      if (rest.length == 1) rest.first,
      if (rest.length > 1) {...group, 'rules': rest},
    ],
  };
}

/// Whether every book must be rated (true) or unrated (false) under this
/// group, from a top-level "Rating is not empty / is empty" rule. Null when
/// the group doesn't say, or only as one choice of an any-of group.
bool? ratedRule(Map<String, dynamic>? group) {
  final nodes = _nodes(group);
  if (group?['join'] == 'OR' && nodes.length > 1) return null;
  for (final n in nodes) {
    if (n['type'] != 'rule' || n['field'] != 'rating') continue;
    if (n['operator'] == 'isNotEmpty') return true;
    if (n['operator'] == 'isEmpty') return false;
  }
  return null;
}

/// What the server gets: the group without the app-only rules, or null when
/// nothing is left of it.
Map<String, dynamic>? serverGroup(Map<String, dynamic>? group) {
  if (group == null) return null;
  final rules = [
    for (final n in _nodes(group))
      if (!(n['type'] == 'rule' && n['field'] == downloadedField)) n,
  ];
  if (rules.isEmpty) return null;
  return {...group, 'rules': rules};
}

/// The `rules.<base64>` filter string for the group in [json], or null when
/// only app-side rules (or none) remain.
String? rulesFilterQuery(String? json) {
  final group = serverGroup(decodeFilterGroup(json));
  if (group == null) return null;
  return 'rules.${base64Url.encode(utf8.encode(jsonEncode(group)))}';
}

/// Short text for the library header's filter chip.
String filterGroupSummary(AppLocalizations l, String? json) {
  final rules = _nodes(decodeFilterGroup(json));
  if (rules.isEmpty) return '';
  if (rules.length == 1) {
    final only = rules.first;
    return only['type'] == 'group' ? groupLabel(only) : ruleSentence(l, only);
  }
  return '${rules.length} filters';
}

Map<String, dynamic> _rule(String field, String op, [Object? value, Object? valueTo]) => {
      'type': 'rule',
      'field': field,
      'operator': op,
      'value': ?value,
      'valueTo': ?valueTo,
    };

/// The rules a filter picked the old way stands for, the same ones the
/// BookOrbit service sends for it, so the panel can show it as an active
/// filter and add to it. [label] is the name shown for [value] (an author's
/// or series' name where [value] is its id). Empty for no filter.
List<Map<String, dynamic>> legacyFilterRules({
  required String filter,
  String? genre,
  String? tag,
  String? value,
  String? label,
  String? missing,
}) {
  const ebookFormats = ['epub', 'kepub', 'pdf', 'mobi', 'azw3', 'azw', 'fb2', 'cbz', 'cbr', 'cb7'];
  const audioFormats = ['m4b', 'mp3', 'm4a', 'opus', 'ogg', 'flac'];
  final name = label ?? value;
  switch (filter) {
    case 'finished':
      return [_rule('readStatus', 'includesAny', ['read', 'skimmed'])];
    case 'inProgress':
      return [_rule('readStatus', 'includesAny', ['reading', 'rereading', 'on_hold'])];
    case 'notStarted':
      return [_rule('readStatus', 'includesAny', ['unread', 'want_to_read'])];
    case 'notFinished':
      return [_rule('readStatus', 'excludesAll', ['read', 'skimmed'])];
    case 'readStatus':
      return value == null ? const [] : [_rule('readStatus', 'includesAny', [value])];
    case 'rated':
      return [_rule('rating', 'isNotEmpty')];
    case 'notRated':
      return [_rule('rating', 'isEmpty')];
    case 'downloaded':
      return [_rule(downloadedField, 'isPresent')];
    case 'hasEbook':
      return [_rule('format', 'includesAny', ebookFormats)];
    case 'noEbook':
      return [_rule('format', 'excludesAll', ebookFormats)];
    case 'noTracks':
      return [_rule('format', 'excludesAll', audioFormats)];
    case 'issues':
      return [_rule('fileAvailability', 'isMissing')];
    case 'explicit':
      return [_rule('explicit', 'isPresent')];
    case 'genre':
      return genre == null ? const [] : [_rule('genre', 'includesAny', [genre])];
    case 'tag':
      return tag == null ? const [] : [_rule('tag', 'includesAny', [tag])];
    case 'series':
      if (value == null) return const [];
      if (value == 'no-series') return [_rule('series', 'isEmpty')];
      return name == null ? const [] : [_rule('series', 'eq', name.startsWith('name:') ? name.substring(5) : name)];
    case 'author':
      return name == null ? const [] : [_rule('author', 'includesAny', [name])];
    case 'narrator':
      return value == null ? const [] : [_rule('narrator', 'includesAny', [value])];
    case 'language':
      return value == null ? const [] : [_rule('language', 'eq', value)];
    case 'publisher':
      return value == null ? const [] : [_rule('publisher', 'eq', value)];
    case 'publishedDecade':
      final decade = int.tryParse(value ?? '');
      return decade == null ? const [] : [_rule('publishedYear', 'between', decade, decade + 9)];
    case 'missingMetadata':
      final field = switch (missing) {
        'isbn' => 'isbn',
        'description' => 'description',
        'series' => 'series',
        'authors' => 'author',
        'publishedYear' => 'publishedYear',
        'publisher' => 'publisher',
        'genres' => 'genre',
        'tags' => 'tag',
        'language' => 'language',
        'cover' => 'cover',
        _ => null,
      };
      if (field == null) return const [];
      return [field == 'cover' ? _rule('cover', 'isMissing') : _rule(field, 'isEmpty')];
    default:
      return const [];
  }
}
