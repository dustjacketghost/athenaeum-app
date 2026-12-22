import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../l10n/app_localizations.dart';
import '../../utils/read_status.dart';
import '../rating/cover_rating_pill.dart' show RatingMemory;
import '../rating/personal_rating.dart' show formatPoints;
import '../site_icons.dart';
import '../taxonomy/age_groups.dart';

/// The website's library filter catalog
/// (`client/src/features/book/lib/filter-fields.ts` and
/// `packages/types/src/query.ts`): every field a BookOrbit book filter can
/// test, grouped Book, Reading, CAWPILE, Library and files, Metadata and the
/// user's custom fields, with how each takes its value and which operators it
/// offers. Rules are plain JSON maps in the server's shape:
/// `{type: rule, field, operator, value?, valueTo?, provider?}`.

/// How a field takes its value, which decides the control its screen shows.
enum FilterKind { list, text, number, rating, date, choice, option, downloaded }

enum FilterGroup { book, reading, cawpile, library, metadata, custom }

String filterGroupLabel(FilterGroup group) => switch (group) {
      FilterGroup.book => 'Book',
      FilterGroup.reading => 'Reading',
      FilterGroup.cawpile => 'CAWPILE',
      FilterGroup.library => 'Library and files',
      FilterGroup.metadata => 'Metadata',
      FilterGroup.custom => 'Custom fields',
    };

/// The app-only Downloaded filter. The server never sees it: the library
/// screen keeps only the books saved on this device.
const downloadedField = 'app:downloaded';

/// The server takes at most this many values in one rule.
const maxRuleValues = 20;

class FilterFieldDef {
  final String key;
  final String label;
  final FilterKind kind;
  final FilterGroup group;
  final IconData? icon;
  final List<String> operators;

  /// Where a list field's values are searched: GET /metadata/<source>.
  final String? searchSource;

  const FilterFieldDef(this.key, this.label, this.kind, this.group, this.icon, this.operators, {this.searchSource});

  /// The Age group field draws the Middle Grade backpack instead of a font icon.
  bool get usesAgeGroupIcon => key == 'ageGroup';
}

const _text = ['contains', 'notContains', 'startsWith', 'endsWith', 'eq', 'notEq', 'isEmpty', 'isNotEmpty'];
const _number = ['eq', 'notEq', 'gt', 'gte', 'lt', 'lte', 'between', 'isEmpty', 'isNotEmpty'];
const _tags = ['includesAny', 'includesAll', 'excludesAll', 'isEmpty', 'isNotEmpty'];
const _datesOptional = ['before', 'after', 'between', 'withinLast', 'moreThanAgo', 'isEmpty', 'isNotEmpty'];

const List<FilterFieldDef> filterFields = [
  FilterFieldDef('title', 'Title', FilterKind.text, FilterGroup.book, LucideIcons.type, _text),
  FilterFieldDef('author', 'Author', FilterKind.list, FilterGroup.book, LucideIcons.user, _tags, searchSource: 'authors'),
  FilterFieldDef('authorGender', 'Author Gender', FilterKind.list, FilterGroup.book, LucideIcons.venusAndMars,
      ['includesAny', 'excludesAll', 'isEmpty', 'isNotEmpty']),
  FilterFieldDef('narrator', 'Narrator', FilterKind.list, FilterGroup.book, LucideIcons.mic, _tags, searchSource: 'narrators'),
  FilterFieldDef('series', 'Series', FilterKind.list, FilterGroup.book, LucideIcons.library,
      ['contains', 'notContains', 'eq', 'notEq', 'includesAny', 'excludesAll', 'isEmpty', 'isNotEmpty'],
      searchSource: 'series'),
  FilterFieldDef('seriesIndex', 'Series Index', FilterKind.number, FilterGroup.book, LucideIcons.listOrdered, _number),
  FilterFieldDef('storyArc', 'Story Arc', FilterKind.list, FilterGroup.book, LucideIcons.bookMarked, _tags,
      searchSource: 'story-arcs'),
  FilterFieldDef('genre', 'Genre', FilterKind.list, FilterGroup.book, LucideIcons.shapes, _tags, searchSource: 'genres'),
  FilterFieldDef('ageGroup', 'Age group', FilterKind.list, FilterGroup.book, null,
      ['includesAny', 'excludesAll', 'isEmpty', 'isNotEmpty']),
  FilterFieldDef('tag', 'Tag', FilterKind.list, FilterGroup.book, LucideIcons.tag, _tags, searchSource: 'tags'),
  FilterFieldDef('publisher', 'Publisher', FilterKind.list, FilterGroup.book, LucideIcons.building,
      ['contains', 'notContains', 'eq', 'notEq', 'includesAny', 'excludesAll', 'isEmpty', 'isNotEmpty'],
      searchSource: 'publishers'),
  FilterFieldDef('language', 'Language', FilterKind.list, FilterGroup.book, LucideIcons.languages,
      ['eq', 'notEq', 'includesAny', 'excludesAll', 'isEmpty', 'isNotEmpty'],
      searchSource: 'languages'),
  FilterFieldDef('description', 'Description', FilterKind.choice, FilterGroup.book, LucideIcons.textQuote,
      ['isEmpty', 'isNotEmpty']),
  FilterFieldDef('isbn', 'ISBN', FilterKind.text, FilterGroup.book, LucideIcons.barcode, ['isEmpty', 'isNotEmpty', 'eq']),
  FilterFieldDef('readStatus', 'Read Status', FilterKind.list, FilterGroup.reading, LucideIcons.circleDashed,
      ['includesAny', 'excludesAll', 'isEmpty', 'isNotEmpty']),
  FilterFieldDef('readProgress', 'Reading Progress', FilterKind.choice, FilterGroup.reading, LucideIcons.percent,
      ['isUnread', 'isInProgress', 'isFinished']),
  FilterFieldDef('rating', 'Rating', FilterKind.rating, FilterGroup.reading, LucideIcons.star,
      ['eq', 'gt', 'gte', 'lt', 'lte', 'isEmpty', 'isNotEmpty']),
  FilterFieldDef('startedAt', 'Date Started', FilterKind.date, FilterGroup.reading, LucideIcons.calendarClock, _datesOptional),
  FilterFieldDef('finishedAt', 'Date Finished', FilterKind.date, FilterGroup.reading, LucideIcons.calendarCheck, _datesOptional),
  FilterFieldDef('seriesStatus', 'Series Status', FilterKind.choice, FilterGroup.reading, LucideIcons.bookMarked,
      ['isUpNext', 'hasGaps']),
  FilterFieldDef('cawpileScore', 'Score', FilterKind.number, FilterGroup.cawpile, LucideIcons.gauge, _number),
  FilterFieldDef('cawpileKind', 'Kind', FilterKind.option, FilterGroup.cawpile, LucideIcons.bookOpenText, ['eq', 'notEq']),
  FilterFieldDef('cawpileC', 'Characters / Credibility', FilterKind.number, FilterGroup.cawpile, SiteIcons.drama, _number),
  FilterFieldDef('cawpileA', 'Atmosphere / Authenticity', FilterKind.number, FilterGroup.cawpile, SiteIcons.cloudSun, _number),
  FilterFieldDef('cawpileW', 'Writing', FilterKind.number, FilterGroup.cawpile, SiteIcons.penLine, _number),
  FilterFieldDef('cawpileP', 'Plot / Personal impact', FilterKind.number, FilterGroup.cawpile, SiteIcons.signpost, _number),
  FilterFieldDef('cawpileI', 'Intrigue', FilterKind.number, FilterGroup.cawpile, SiteIcons.hatGlasses, _number),
  FilterFieldDef('cawpileL', 'Logic', FilterKind.number, FilterGroup.cawpile, SiteIcons.puzzle, _number),
  FilterFieldDef('cawpileE', 'Enjoyment', FilterKind.number, FilterGroup.cawpile, SiteIcons.smile, _number),
  FilterFieldDef('library', 'Library', FilterKind.list, FilterGroup.library, LucideIcons.libraryBig, ['includesAny', 'excludesAll']),
  FilterFieldDef('collection', 'Collection', FilterKind.list, FilterGroup.library, LucideIcons.layers,
      ['includesAny', 'excludesAll', 'isEmpty', 'isNotEmpty'],
      searchSource: 'collections'),
  FilterFieldDef('format', 'Format', FilterKind.list, FilterGroup.library, LucideIcons.fileType, ['includesAny', 'excludesAll']),
  FilterFieldDef(downloadedField, 'Downloaded', FilterKind.downloaded, FilterGroup.library, Icons.download_done_rounded,
      ['isPresent', 'isMissing']),
  FilterFieldDef('fileSize', 'Primary File Size', FilterKind.number, FilterGroup.library, LucideIcons.hardDrive, _number),
  FilterFieldDef('pageCount', 'Page Count', FilterKind.number, FilterGroup.library, LucideIcons.fileText,
      ['gt', 'gte', 'lt', 'lte', 'between', 'isEmpty', 'isNotEmpty']),
  FilterFieldDef('addedAt', 'Added Date', FilterKind.date, FilterGroup.library, LucideIcons.calendarPlus,
      ['before', 'after', 'between', 'withinLast', 'moreThanAgo']),
  FilterFieldDef('fileAvailability', 'File Availability', FilterKind.choice, FilterGroup.library, LucideIcons.fileCheck,
      ['isMissing', 'isPresent']),
  FilterFieldDef('cover', 'Cover', FilterKind.choice, FilterGroup.library, LucideIcons.image, ['isMissing', 'isPresent']),
  FilterFieldDef('audioCover', 'Audiobook Cover', FilterKind.choice, FilterGroup.library, LucideIcons.headphones,
      ['isMissing', 'isPresent']),
  FilterFieldDef('publishedDate', 'Published Date', FilterKind.date, FilterGroup.metadata, LucideIcons.calendar, _datesOptional),
  FilterFieldDef('publishedYear', 'Published Year', FilterKind.number, FilterGroup.metadata, LucideIcons.calendarDays, _number),
  FilterFieldDef('originalPublishedYear', 'First published', FilterKind.number, FilterGroup.metadata, LucideIcons.history,
      _number),
  FilterFieldDef('communityRating', 'Community Rating', FilterKind.number, FilterGroup.metadata, Icons.people_rounded, _number),
  FilterFieldDef('communityRatingCount', 'Community Review Count', FilterKind.number, FilterGroup.metadata,
      LucideIcons.messageSquareText, _number),
  FilterFieldDef('metadataScore', 'Metadata Score', FilterKind.number, FilterGroup.metadata, LucideIcons.sparkles,
      ['gt', 'gte', 'lt', 'lte', 'between', 'isEmpty', 'isNotEmpty']),
  FilterFieldDef('storyGuide', 'Story Guide', FilterKind.choice, FilterGroup.metadata, LucideIcons.sparkles,
      ['isMissing', 'isPresent']),
  FilterFieldDef('explicit', 'Explicit', FilterKind.choice, FilterGroup.metadata, LucideIcons.flame, ['isPresent', 'isMissing']),
  FilterFieldDef('lockStatus', 'Lock Status', FilterKind.choice, FilterGroup.metadata, LucideIcons.lock,
      ['isLocked', 'isUnlocked']),
];

final Map<String, FilterFieldDef> _byKey = {for (final f in filterFields) f.key: f};

/// A custom metadata field the server told us about: `custom:<id>`.
class CustomFilterField {
  final String key;
  final String label;
  final String type;
  const CustomFilterField(this.key, this.label, this.type);
}

FilterFieldDef customFieldDef(CustomFilterField field) {
  final (kind, icon, ops) = switch (field.type) {
    'number' => (FilterKind.number, LucideIcons.hash, _number),
    'date' => (FilterKind.date, LucideIcons.calendar, ['before', 'after', 'between', 'withinLast', 'isEmpty', 'isNotEmpty']),
    'boolean' => (FilterKind.choice, LucideIcons.toggleLeft, ['isTrue', 'isFalse', 'isEmpty', 'isNotEmpty']),
    'url' => (FilterKind.text, LucideIcons.link, _text),
    _ => (FilterKind.text, LucideIcons.textCursorInput, _text),
  };
  return FilterFieldDef(field.key, field.label, kind, FilterGroup.custom, icon, ops);
}

/// The field behind [key], custom ones included. Null for a field this
/// version doesn't know, whose rules are kept and shown but not edited.
FilterFieldDef? filterFieldOf(String key, [List<CustomFilterField> custom = const []]) {
  final known = _byKey[key];
  if (known != null) return known;
  for (final field in custom) {
    if (field.key == key) return customFieldDef(field);
  }
  return null;
}

// ─── Operators ────────────────────────────────────────────────

const noValueOperators = {
  'isEmpty', 'isNotEmpty', 'isMissing', 'isPresent', 'isUnread', 'isInProgress', 'isFinished',
  'isLocked', 'isUnlocked', 'isUpNext', 'hasGaps', 'isTrue', 'isFalse',
};
const listOperators = {'includesAny', 'includesAll', 'excludesAll'};
const relativeDayOperators = {'withinLast', 'moreThanAgo'};

/// The order operators are offered in, as on the website: the most useful
/// first, so a new filter starts on it, and the presence checks last.
const _operatorRank = [
  'includesAny', 'includesAll', 'excludesAll', 'withinLast', 'moreThanAgo', 'after', 'before', 'gte', 'lte',
  'between', 'contains', 'notContains', 'startsWith', 'endsWith', 'eq', 'notEq', 'gt', 'lt', 'isUnread',
  'isInProgress', 'isFinished', 'isPresent', 'isMissing', 'isUnlocked', 'isLocked', 'isUpNext', 'hasGaps',
  'isTrue', 'isFalse', 'isNotEmpty', 'isEmpty',
];

List<String> rankedOperators(FilterFieldDef field) {
  int rank(String op) {
    final i = _operatorRank.indexOf(op);
    return i < 0 ? _operatorRank.length : i;
  }

  return [...field.operators]..sort((a, b) => rank(a).compareTo(rank(b)));
}

String operatorLabel(String op, {String? field}) {
  if (field == downloadedField) return op == 'isMissing' ? 'Not on this device' : 'On this device';
  return switch (op) {
    'contains' => 'contains',
    'notContains' => 'does not contain',
    'startsWith' => 'starts with',
    'endsWith' => 'ends with',
    'eq' => 'is',
    'notEq' => 'is not',
    'isEmpty' => 'is empty',
    'isNotEmpty' => 'is not empty',
    'gt' => 'greater than',
    'gte' => 'at least',
    'lt' => 'less than',
    'lte' => 'at most',
    'between' => 'between',
    'includesAny' => 'includes any of',
    'includesAll' => 'includes all of',
    'excludesAll' => 'excludes all of',
    'before' => 'before',
    'after' => 'after',
    'withinLast' => 'within last',
    'moreThanAgo' => 'more than',
    'isMissing' => 'is missing',
    'isPresent' => 'is present',
    'isUnread' => 'is unread',
    'isInProgress' => 'is in progress',
    'isFinished' => 'is finished',
    'isLocked' => 'is locked',
    'isUnlocked' => 'is unlocked',
    'isUpNext' => 'is up next',
    'hasGaps' => 'has gaps',
    'isTrue' => 'is yes',
    'isFalse' => 'is no',
    _ => op,
  };
}

// ─── Values ──────────────────────────────────────────────────

const authorGenders = ['female', 'male', 'non_binary'];
const cawpileKinds = ['fiction', 'nonfiction'];

/// Format filter values in the website's order: every book format, with
/// read-aloud and plain EPUB beside EPUB.
const filterFormats = [
  'epub:readalong', 'epub:plain', 'epub', 'kepub', 'pdf', 'cbz', 'cbr', 'cb7', 'mobi', 'azw3', 'azw', 'fb2', 'djvu',
  'm4b', 'mp3', 'm4a', 'opus', 'ogg', 'flac',
];

const _formatNames = {
  'epub:readalong': 'Read-aloud EPUB',
  'epub:plain': 'EPUB without read-aloud',
  'djvu': 'DjVu document',
  'epub': 'EPUB e-book',
  'kepub': 'KEPUB e-book',
  'pdf': 'PDF document',
  'cbz': 'CBZ comic',
  'cbr': 'CBR comic',
  'cb7': 'CB7 comic',
  'mobi': 'MOBI e-book',
  'azw3': 'AZW3 e-book',
  'azw': 'AZW e-book',
  'fb2': 'FictionBook',
  'm4b': 'M4B audiobook',
  'mp3': 'MP3 audio',
  'm4a': 'M4A audio',
  'opus': 'Opus audio',
  'ogg': 'OGG audio',
  'flac': 'FLAC audio',
};

String formatName(String value) => _formatNames[value] ?? value.toUpperCase();

/// A short code for a format as the website's tokens show it.
String formatCode(String value) => switch (value) {
      'epub:readalong' => 'Read-aloud EPUB',
      'epub:plain' => 'EPUB without read-aloud',
      _ => value.toUpperCase(),
    };

/// A value as people read it: read statuses, age groups, genders and
/// CAWPILE kinds by name, everything else as stored.
String filterValueLabel(AppLocalizations l, String field, String value) => switch (field) {
      'readStatus' => readStatusLabel(l, value),
      'ageGroup' => AgeGroupMemory.byId(int.tryParse(value))?.name ?? value,
      'authorGender' => switch (value) {
          'female' => 'Female',
          'male' => 'Male',
          'non_binary' => 'Non-binary',
          'unknown' => 'Unknown',
          _ => value,
        },
      'cawpileKind' => value == 'nonfiction' ? 'Non-fiction' : (value == 'fiction' ? 'Fiction' : value),
      'format' => formatCode(value),
      _ => value,
    };

const bytesPerMib = 1024 * 1024;

String _mb(Object? bytes) {
  if (bytes is! num) return '';
  final mb = bytes / bytesPerMib;
  return '${mb >= 10 ? mb.round() : (mb * 10).round() / 10} MB';
}

// ─── Presets ────────────────────────────────────────────────

class DatePreset {
  final String label;
  final String operator;
  final int days;
  const DatePreset(this.label, this.operator, this.days);
}

const datePresets = [
  DatePreset('Last 7 days', 'withinLast', 7),
  DatePreset('Last 30 days', 'withinLast', 30),
  DatePreset('Last 3 months', 'withinLast', 90),
  DatePreset('Last 12 months', 'withinLast', 365),
  DatePreset('More than a year ago', 'moreThanAgo', 365),
];

class NumberPreset {
  final String label;
  final String operator;
  final num value;
  final num? valueTo;
  const NumberPreset(this.label, this.operator, this.value, [this.valueTo]);
}

const numberPresets = <String, List<NumberPreset>>{
  'pageCount': [
    NumberPreset('Under 200', 'lt', 200),
    NumberPreset('200 to 400', 'between', 200, 400),
    NumberPreset('Over 400', 'gt', 400),
  ],
  'metadataScore': [
    NumberPreset('Outstanding', 'gte', 90),
    NumberPreset('Good', 'gte', 70),
    NumberPreset('Fair', 'gte', 50),
    NumberPreset('Poor', 'lt', 50),
  ],
};

bool matchesDatePreset(Map<String, dynamic> rule, DatePreset preset) =>
    rule['operator'] == preset.operator && _num(rule['value']) == preset.days;

bool matchesNumberPreset(Map<String, dynamic> rule, NumberPreset preset) =>
    rule['operator'] == preset.operator &&
    _num(rule['value']) == preset.value &&
    (preset.valueTo == null || _num(rule['valueTo']) == preset.valueTo);

num? _num(Object? v) => v is num ? v : (v is String ? num.tryParse(v) : null);

/// The providers a community rating can be read from.
const ratingProviders = <(String, String)>[
  ('any', 'Any provider'),
  ('hardcover', 'Hardcover'),
  ('goodreads', 'Goodreads'),
  ('google', 'Google Books'),
  ('openLibrary', 'Open Library'),
  ('itunes', 'Apple Books'),
  ('amazon', 'Amazon'),
  ('audible', 'Audible'),
];

/// A site rating in a rule, kept in stars out of 5, as the number the
/// reader's own rating scale shows.
String siteRatingText(Object? stars) =>
    stars is num ? formatPoints(RatingMemory.scale.value.shown(stars.toDouble())) : '${stars ?? ''}';

/// A number typed on the reader's rating scale, in stars out of 5.
num siteRatingStars(num typed) => typed * RatingMemory.scale.value.unit;

bool isCommunityRatingField(String field) => field == 'communityRating' || field == 'communityRatingCount';

/// Where a new CAWPILE rule starts: a slot at 8 or more, the score at 7.0 or
/// more, the kind at fiction.
Object? _cawpileStart(String field) => switch (field) {
      'cawpileKind' => 'fiction',
      'cawpileScore' => 7,
      'cawpileC' || 'cawpileA' || 'cawpileW' || 'cawpileP' || 'cawpileI' || 'cawpileL' || 'cawpileE' => 8,
      _ => null,
    };

/// A CAWPILE value the server accepts: a slot a whole number 1 to 10, the
/// score 1 to 10 with one decimal place at most.
bool cawpileValueOk(String field, num value) {
  if (field == 'cawpileScore') return value >= 1 && value <= 10 && (value * 10).roundToDouble() == value * 10;
  if (field.startsWith('cawpile') && field != 'cawpileKind') return value >= 1 && value <= 10 && value == value.roundToDouble();
  return true;
}

// ─── Rules ──────────────────────────────────────────────────

/// A new filter on [field], already complete when the field has a sensible
/// starting value.
Map<String, dynamic> defaultRule(FilterFieldDef field) {
  final ops = rankedOperators(field);
  final op = field.kind == FilterKind.rating ? 'gte' : (ops.isEmpty ? 'eq' : ops.first);
  final rule = <String, dynamic>{'type': 'rule', 'field': field.key, 'operator': op};
  if (isCommunityRatingField(field.key)) rule['provider'] = 'any';
  if (listOperators.contains(op)) {
    rule['value'] = <String>[];
  } else if (relativeDayOperators.contains(op)) {
    rule['value'] = 30;
  } else if (field.kind == FilterKind.rating) {
    rule['value'] = 4;
  } else {
    final start = _cawpileStart(field.key);
    if (start != null) rule['value'] = start;
  }
  return rule;
}

bool _hasValue(Object? v) {
  if (v == null) return false;
  if (v is num) return v.isFinite;
  if (v is String) return v.trim().isNotEmpty;
  if (v is List) return v.isNotEmpty;
  return true;
}

/// Whether a rule says enough to filter by; one that doesn't is held back.
bool isRuleComplete(Map<String, dynamic> rule) {
  final op = rule['operator'];
  if (noValueOperators.contains(op)) return true;
  if (listOperators.contains(op)) return rule['value'] is List && (rule['value'] as List).isNotEmpty;
  if (op == 'between') return _hasValue(rule['value']) && _hasValue(rule['valueTo']);
  return _hasValue(rule['value']);
}

/// Moves a rule to another operator, carrying its value across where it
/// still fits: a single value becomes a one-item list and back.
Map<String, dynamic> withOperator(Map<String, dynamic> rule, String op, FilterKind kind) {
  final next = Map<String, dynamic>.from(rule)..['operator'] = op;
  final was = rule['operator'];
  final value = rule['value'];
  if (noValueOperators.contains(op)) {
    next.remove('value');
    next.remove('valueTo');
    return next;
  }
  if (listOperators.contains(op)) {
    next['value'] = value is List ? value : (_hasValue(value) ? ['$value'] : <String>[]);
    next.remove('valueTo');
    return next;
  }
  if (value is List) {
    if (value.isEmpty) {
      next.remove('value');
    } else {
      next['value'] = '${value.first}';
    }
  }
  if (relativeDayOperators.contains(op)) {
    if (!relativeDayOperators.contains(was)) next['value'] = 30;
  } else if (relativeDayOperators.contains(was) && kind == FilterKind.date) {
    next.remove('value');
  }
  if (noValueOperators.contains(was)) {
    if (kind == FilterKind.rating) {
      next['value'] = 4;
    } else {
      final start = _cawpileStart('${rule['field']}');
      if (start != null) next['value'] = start;
    }
  }
  if (op != 'between') next.remove('valueTo');
  return next;
}

/// One rule as a line in the Active list: "Age group is Young Adult".
({String field, String op, String? value}) ruleParts(AppLocalizations l, Map<String, dynamic> rule,
    [List<CustomFilterField> custom = const []]) {
  final key = '${rule['field']}';
  final def = filterFieldOf(key, custom);
  var field = def?.label ?? key;
  if (isCommunityRatingField(key)) {
    final provider = '${rule['provider'] ?? 'any'}';
    final name = ratingProviders.where((p) => p.$1 == provider).map((p) => p.$2).firstOrNull ?? provider;
    field = '$field ($name)';
  }
  final op = '${rule['operator']}';
  final value = rule['value'];
  if (key == downloadedField) return (field: operatorLabel(op, field: key), op: '', value: null);
  if (noValueOperators.contains(op)) return (field: field, op: operatorLabel(op), value: null);
  if (op == 'withinLast') return (field: field, op: operatorLabel(op), value: '$value days');
  if (op == 'moreThanAgo') return (field: field, op: operatorLabel(op), value: '$value days ago');
  if (key == 'fileSize') {
    final to = rule['valueTo'];
    return (field: field, op: operatorLabel(op), value: to == null ? _mb(value) : '${_mb(value)} - ${_mb(to)}');
  }
  if (key == 'cawpileScore') {
    String one(Object? v) => v is num ? v.toStringAsFixed(1) : '${v ?? ''}';
    final to = rule['valueTo'];
    return (field: field, op: operatorLabel(op), value: to == null ? one(value) : '${one(value)} - ${one(to)}');
  }
  if (key == 'communityRating') {
    final to = rule['valueTo'];
    return (
      field: field,
      op: operatorLabel(op),
      value: to == null ? siteRatingText(value) : '${siteRatingText(value)} - ${siteRatingText(to)}',
    );
  }
  if (value is List) {
    var opText = operatorLabel(op);
    if (value.length == 1 && op == 'includesAny') opText = operatorLabel('eq');
    if (value.length == 1 && op == 'excludesAll') opText = operatorLabel('notEq');
    final text = value.map((v) => filterValueLabel(l, key, '$v')).join(', ');
    return (field: field, op: opText, value: text);
  }
  final shown = value is String ? filterValueLabel(l, key, value) : '${value ?? ''}';
  final to = rule['valueTo'];
  return (field: field, op: operatorLabel(op), value: to != null ? '$shown - $to' : shown);
}

String ruleSentence(AppLocalizations l, Map<String, dynamic> rule, [List<CustomFilterField> custom = const []]) {
  final p = ruleParts(l, rule, custom);
  return [p.field, p.op, p.value].where((s) => s != null && s.isNotEmpty).join(' ');
}

/// A group as one line: "All of 2 rules" or "Any of 3 rules".
String groupLabel(Map<String, dynamic> group) {
  final count = (group['rules'] as List?)?.length ?? 0;
  final rules = count == 1 ? '1 rule' : '$count rules';
  return group['join'] == 'OR' ? 'Any of $rules' : 'All of $rules';
}
