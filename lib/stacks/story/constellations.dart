// Constellations: what the reader knows of a book's people, places and
// chapters up to the chapter they finished, and nothing past it. A port of the
// web's constellations.ts and constellation-copy.ts; works on the raw guide
// JSON from `GET books/:id/story-guide/content`.

import 'dart:math' as math;

/// How far the reader has got: the spine index of the last section they
/// finished. Null in [StoryProgress.section] means the whole book.
class StoryProgress {
  final int? section;
  const StoryProgress.upTo(int this.section);
  const StoryProgress.all() : section = null;

  bool get isAll => section == null;
  bool sees(int s) => section == null || s <= section!;

  String encode() => isAll ? 'all' : '$section';
  static StoryProgress? decode(String? value) {
    if (value == null || value.isEmpty) return null;
    if (value == 'all') return const StoryProgress.all();
    final s = int.tryParse(value);
    return s == null ? null : StoryProgress.upTo(s);
  }

  @override
  bool operator ==(Object other) => other is StoryProgress && other.section == section;
  @override
  int get hashCode => section.hashCode;
}

class ChapterOption {
  final int s;
  final String? title;
  final int number;
  const ChapterOption(this.s, this.title, this.number);
  String get label => title ?? 'Part $number';
}

class Connection {
  final String key;
  final String otherKey;
  final String otherName;
  final String type;
  final bool outgoing;
  final bool symmetric;
  final String label;
  final int count;
  final int groupOrder;
  const Connection({
    required this.key,
    required this.otherKey,
    required this.otherName,
    required this.type,
    required this.outgoing,
    required this.symmetric,
    required this.label,
    required this.count,
    required this.groupOrder,
  });

  /// As read from this entity's side: "Teaches Mara", "Taught by Ilse".
  String get text => tieText(type: type, outgoing: outgoing, symmetric: symmetric, label: label, otherName: otherName);
}

/// A tie as read from one side: "Teaches Mara", "Taught by Ilse".
String tieText({
  required String type,
  required bool outgoing,
  required bool symmetric,
  required String label,
  required String otherName,
}) {
  final out = outgoing || symmetric;
  final known = _tieText[type];
  if (known != null) return (out ? known.$1 : known.$2).replaceAll('{name}', otherName);
  if (out) return '${label.isEmpty ? '' : label[0].toUpperCase()}${label.length > 1 ? label.substring(1) : ''} $otherName';
  return '$otherName: $label';
}

class EntityView {
  final String key;
  final String name;
  final String kind;
  final List<String> aliases;
  final String? note;
  final List<String> lines;
  final List<Connection> connections = [];
  final int firstAt;
  int weight;
  EntityView({
    required this.key,
    required this.name,
    required this.kind,
    required this.aliases,
    required this.note,
    required this.lines,
    required this.firstAt,
    required this.weight,
  });
}

class ChapterView {
  final String key;
  final String? title;
  final int number;
  final String text;
  const ChapterView(this.key, this.title, this.number, this.text);
  String get label => title ?? 'Part $number';
}

class ConstellationView {
  final List<EntityView> characters;

  /// Places, groups, objects and the rest, by kind, in reading order.
  final List<(String, List<EntityView>)> others;
  final List<ChapterView> chapters;
  const ConstellationView(this.characters, this.others, this.chapters);
}

const kindLabels = {
  'place': 'Places',
  'group': 'Groups',
  'event': 'Events',
  'object': 'Objects',
  'idea': 'Ideas',
  'character': 'Characters',
};

String kindLabel(String kind) => kindLabels[kind] ?? 'Terms';

const _tieGroupOrder = {
  'family': 0,
  'love': 1,
  'bonds': 2,
  'friends-and-enemies': 3,
  'work-and-study': 4,
  'belongs-to': 5,
  'owns': 6,
  'lives-at': 7,
};

/// type: (symmetric, group)
const _tieTypes = {
  'parent_of': (false, 'family'),
  'grandparent_of': (false, 'family'),
  'aunt_or_uncle_of': (false, 'family'),
  'sibling_of': (true, 'family'),
  'spouse_of': (true, 'family'),
  'betrothed_to': (true, 'family'),
  'cousin_of': (true, 'family'),
  'relative_of': (true, 'family'),
  'loves': (false, 'love'),
  'bonded_to': (true, 'bonds'),
  'friend_of': (true, 'friends-and-enemies'),
  'enemy_of': (true, 'friends-and-enemies'),
  'rival_of': (true, 'friends-and-enemies'),
  'teaches': (false, 'work-and-study'),
  'works_for': (false, 'work-and-study'),
  'studies_at': (false, 'work-and-study'),
  'member_of': (false, 'belongs-to'),
  'owns': (false, 'owns'),
  'lives_at': (false, 'lives-at'),
};

const _tieText = {
  'parent_of': ('Parent of {name}', 'Child of {name}'),
  'grandparent_of': ('Grandparent of {name}', 'Grandchild of {name}'),
  'aunt_or_uncle_of': ('Aunt or uncle of {name}', 'Niece or nephew of {name}'),
  'sibling_of': ('Sibling of {name}', 'Sibling of {name}'),
  'spouse_of': ('Married to {name}', 'Married to {name}'),
  'betrothed_to': ('Engaged to {name}', 'Engaged to {name}'),
  'cousin_of': ('Cousin of {name}', 'Cousin of {name}'),
  'relative_of': ('Related to {name}', 'Related to {name}'),
  'loves': ('Loves {name}', 'Loved by {name}'),
  'bonded_to': ('Bonded to {name}', 'Bonded to {name}'),
  'friend_of': ('Friend of {name}', 'Friend of {name}'),
  'enemy_of': ('Enemy of {name}', 'Enemy of {name}'),
  'rival_of': ('Rival of {name}', 'Rival of {name}'),
  'teaches': ('Teaches {name}', 'Taught by {name}'),
  'works_for': ('Works for {name}', '{name} works for them'),
  'studies_at': ('Studies at {name}', '{name} studies here'),
  'member_of': ('Member of {name}', '{name} is a member'),
  'owns': ('Owns {name}', 'Owned by {name}'),
  'lives_at': ('Lives at {name}', 'Home of {name}'),
};

List<Map> _maps(Object? list) => list is List ? list.whereType<Map>().toList() : const [];

int? _section(Object? anchor) => anchor is Map && anchor['s'] is int ? anchor['s'] as int : null;

bool _seen(Object? anchor, StoryProgress upTo) {
  final s = _section(anchor);
  return s != null && upTo.sees(s);
}

/// Sections a reader can say they finished: titled ones, and any a chapter
/// summary ends on.
List<ChapterOption> chapterOptions(Map guide) {
  final summarized = {for (final line in _maps(guide['summaries'])) _section(line['through'])};
  final out = <ChapterOption>[];
  for (final section in _maps(guide['sections'])) {
    final s = section['s'];
    if (s is! int) continue;
    final title = section['title'] as String?;
    if (title == null && !summarized.contains(s)) continue;
    out.add(ChapterOption(s, title, out.length + 1));
  }
  return out;
}

List<String> _visible(List<Map> lines, StoryProgress upTo) => [
  for (final line in lines)
    if (_seen(line['through'], upTo)) '${line['text'] ?? ''}',
];

class _Draft {
  final String key;
  final String name;
  final String kind;
  final List<Map> names;
  final List<Map> lines;
  final List<Map> profiles;
  _Draft(this.key, this.name, this.kind, this.names, this.lines, this.profiles);
}

ConstellationView constellationAt(Map guide, StoryProgress upTo) {
  final drafts = <_Draft>[];
  final owner = <String, String>{};
  for (final entity in _maps(guide['entities'])) {
    final key = '${entity['key']}';
    final kind = '${entity['kind'] ?? 'idea'}';
    final draft = _Draft(
      key,
      '${entity['name'] ?? key}',
      kind,
      [..._maps(entity['names'])],
      [..._maps(entity['lines'])],
      [..._maps(entity['profiles'])],
    );
    owner[key] = key;
    for (final join in _maps(entity['joins'])) {
      final joinKey = '${join['key']}';
      if (_seen(join['at'], upTo)) {
        draft.names.addAll(_maps(join['names']));
        draft.lines.addAll(_maps(join['lines']));
        draft.profiles.addAll(_maps(join['profiles']));
        owner[joinKey] = key;
      } else {
        drafts.add(
          _Draft(joinKey, '${join['name'] ?? joinKey}', kind, [..._maps(join['names'])], [..._maps(join['lines'])], [
            ..._maps(join['profiles']),
          ]),
        );
        owner[joinKey] = joinKey;
      }
    }
    drafts.add(draft);
  }

  final views = <String, EntityView>{};
  for (final draft in drafts) {
    final sections = [for (final n in draft.names) _section(n['at'])].whereType<int>();
    final firstAt = sections.isEmpty ? null : sections.reduce(math.min);
    final lines = _visible(draft.lines, upTo);
    final met = firstAt != null ? upTo.sees(firstAt) : lines.isNotEmpty;
    if (!met) continue;
    final metNames = draft.names.where((n) => _seen(n['at'], upTo)).toList();
    var name = draft.name;
    if (metNames.isNotEmpty && !metNames.any((n) => n['text'] == draft.name)) {
      metNames.sort((a, b) => (_section(a['at']) ?? 0).compareTo(_section(b['at']) ?? 0));
      name = '${metNames.first['text']}';
    }
    final aliases = {for (final n in metNames) '${n['text']}'}.where((t) => t != name).toList();
    final profiles = _visible(draft.profiles, upTo);
    views[draft.key] = EntityView(
      key: draft.key,
      name: name,
      kind: draft.kind,
      aliases: aliases,
      note: profiles.isNotEmpty ? profiles.last : (lines.isNotEmpty ? lines.last : null),
      lines: lines,
      firstAt: firstAt ?? 0,
      weight: lines.length + profiles.length,
    );
  }

  for (final tie in _maps(guide['ties'])) {
    if (!_seen(tie['at'], upTo)) continue;
    final a = views[owner['${tie['a']}'] ?? '${tie['a']}'];
    final b = views[owner['${tie['b']}'] ?? '${tie['b']}'];
    if (a == null || b == null || identical(a, b)) continue;
    final type = '${tie['type']}';
    final info = _tieTypes[type];
    final count = tie['count'] is int ? tie['count'] as int : 1;
    final groupOrder = info == null ? 99 : _tieGroupOrder[info.$2] ?? 99;
    Connection make(EntityView other, bool outgoing) => Connection(
      key: '${tie['key']}${outgoing ? '>' : '<'}',
      otherKey: other.key,
      otherName: other.name,
      type: type,
      outgoing: outgoing,
      symmetric: info?.$1 ?? false,
      label: '${tie['label'] ?? ''}',
      count: count,
      groupOrder: groupOrder,
    );
    a.connections.add(make(b, true));
    b.connections.add(make(a, false));
    a.weight += count * 2;
    b.weight += count * 2;
  }

  for (final view in views.values) {
    view.connections.sort((x, y) {
      final g = x.groupOrder.compareTo(y.groupOrder);
      if (g != 0) return g;
      final c = y.count.compareTo(x.count);
      return c != 0 ? c : x.otherName.compareTo(y.otherName);
    });
  }

  final all = views.values.toList();
  final characters = all.where((v) => v.kind == 'character').toList()
    ..sort((x, y) {
      final w = y.weight.compareTo(x.weight);
      return w != 0 ? w : x.firstAt.compareTo(y.firstAt);
    });
  final kinds = <String>[];
  for (final v in all) {
    if (v.kind != 'character' && !kinds.contains(v.kind)) kinds.add(v.kind);
  }
  final others = [
    for (final kind in kinds)
      (kind, all.where((v) => v.kind == kind).toList()..sort((x, y) => x.firstAt.compareTo(y.firstAt))),
  ];

  final titles = {
    for (final s in _maps(guide['sections']))
      if (s['s'] is int) s['s'] as int: s['title'] as String?,
  };
  final chapters = <ChapterView>[];
  for (final (i, line) in _maps(guide['summaries']).indexed) {
    final text = '${line['text'] ?? ''}'.trim();
    final s = _section(line['through']);
    if (s == null || !upTo.sees(s) || text.isEmpty) continue;
    chapters.add(ChapterView('$s-$i', titles[s], chapters.length + 1, text));
  }

  return ConstellationView(characters, others, chapters);
}

String _fold(String text) {
  const from = 'àáâãäåāăąçćčďèéêëēėęěìíîïīįłñńňòóôõöøōőřśšşťùúûüūůűųýÿžźż';
  const to = 'aaaaaaaaacccdeeeeeeeeiiiiiilnnnoooooooorsssstuuuuuuuuyyzzz';
  final lower = text.toLowerCase();
  final buffer = StringBuffer();
  for (final rune in lower.runes) {
    final ch = String.fromCharCode(rune);
    final i = from.indexOf(ch);
    buffer.write(i >= 0 ? to[i] : ch);
  }
  return buffer.toString();
}

/// Searches names and other names, ignoring case and accents.
bool matchesName(EntityView view, String query) {
  final wanted = _fold(query.trim());
  if (wanted.isEmpty) return true;
  return [view.name, ...view.aliases].any((name) => _fold(name).contains(wanted));
}

class MapNode {
  final String key;
  final String name;
  final double x;
  final double y;
  final double r;
  const MapNode(this.key, this.name, this.x, this.y, this.r);
}

class MapEdge {
  final String key;
  final String from;
  final String to;
  int weight;
  MapEdge(this.key, this.from, this.to, this.weight);
}

/// A small force layout for the most connected characters, the same every
/// time for the same input.
({List<MapNode> nodes, List<MapEdge> edges}) constellationMap(
  List<EntityView> characters, {
  double width = 640,
  double height = 420,
  int limit = 16,
}) {
  final picked = characters.where((v) => v.connections.isNotEmpty).take(limit).toList();
  final keys = {for (final v in picked) v.key};
  final edges = <MapEdge>[];
  final byPair = <String, MapEdge>{};
  for (final view in picked) {
    for (final connection in view.connections) {
      if (!keys.contains(connection.otherKey)) continue;
      final pair = ([view.key, connection.otherKey]..sort()).join('|');
      final existing = byPair[pair];
      if (existing != null) {
        if (connection.outgoing) existing.weight += connection.count;
        continue;
      }
      final edge = MapEdge(pair, view.key, connection.otherKey, connection.count);
      byPair[pair] = edge;
      edges.add(edge);
    }
  }

  final cx = width / 2, cy = height / 2;
  final radius = math.min(width, height) * 0.38;
  final n = math.max(1, picked.length);
  final pos = [
    for (var i = 0; i < picked.length; i++)
      () {
        final angle = 2 * math.pi * i / n - math.pi / 2;
        final k = (i == 0 && picked.length > 3) ? 0.0 : 1.0;
        return [cx + radius * math.cos(angle) * k, cy + radius * math.sin(angle) * k];
      }(),
  ];
  final index = {for (var i = 0; i < picked.length; i++) picked[i].key: i};
  final ideal = math.sqrt(width * height / n) * 0.6;
  for (var step = 0; step < 200; step++) {
    final heat = 12 * (1 - step / 200) + 0.5;
    final force = [
      for (final _ in pos) [0.0, 0.0],
    ];
    for (var i = 0; i < pos.length; i++) {
      for (var j = i + 1; j < pos.length; j++) {
        final dx = pos[i][0] - pos[j][0], dy = pos[i][1] - pos[j][1];
        final d = math.max(1.0, math.sqrt(dx * dx + dy * dy));
        final push = ideal * ideal / d;
        force[i][0] += dx / d * push;
        force[i][1] += dy / d * push;
        force[j][0] -= dx / d * push;
        force[j][1] -= dy / d * push;
      }
    }
    for (final edge in edges) {
      final i = index[edge.from]!, j = index[edge.to]!;
      final dx = pos[i][0] - pos[j][0], dy = pos[i][1] - pos[j][1];
      final d = math.max(1.0, math.sqrt(dx * dx + dy * dy));
      final pull = d * d / ideal;
      force[i][0] -= dx / d * pull;
      force[i][1] -= dy / d * pull;
      force[j][0] += dx / d * pull;
      force[j][1] += dy / d * pull;
    }
    for (var i = 0; i < pos.length; i++) {
      final f = force[i];
      final length = math.max(1.0, math.sqrt(f[0] * f[0] + f[1] * f[1]));
      final move = math.min(length, heat);
      pos[i][0] = (pos[i][0] + f[0] / length * move).clamp(60, width - 60).toDouble();
      pos[i][1] = (pos[i][1] + f[1] / length * move).clamp(30, height - 30).toDouble();
    }
  }

  final top = math.max(1, picked.fold<int>(1, (m, v) => math.max(m, v.weight)));
  final nodes = [
    for (var i = 0; i < picked.length; i++)
      MapNode(
        picked[i].key,
        picked[i].name,
        pos[i][0].roundToDouble(),
        pos[i][1].roundToDouble(),
        4 + (picked[i].weight / top * 6).roundToDouble(),
      ),
  ];
  return (nodes: nodes, edges: edges);
}
