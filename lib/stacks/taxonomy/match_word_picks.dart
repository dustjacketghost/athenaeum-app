import 'package:flutter/foundation.dart';

import '../../services/api_service.dart';
import '../../services/bookorbit_match.dart';
import 'age_groups.dart';
import 'taxonomy_lists.dart';

/// Picking single genre and tag words from every search result in the Match
/// tab's compare view, the app's copy of the website's word picker
/// (`match-word-picks.ts`, `useMatchWordLanding.ts`, `useMetadataDiff.ts`).

/// Where a word goes on the book: its genres, its tags or its age group.
enum WordKind { genre, tag, age }

@immutable
class WordTarget {
  final String name;
  final WordKind kind;
  const WordTarget(this.name, this.kind);

  @override
  bool operator ==(Object other) =>
      other is WordTarget && other.kind == kind && pickerKey(other.name) == pickerKey(name);

  @override
  int get hashCode => Object.hash(kind, pickerKey(name));
}

enum LandingState { listed, pick, unknown, drop }

/// Where the approved lists send a word a result offered: on to [targets]
/// (listed), one of [targets] for this book to choose (pick), nowhere yet
/// (unknown) or off every book (drop).
@immutable
class WordLanding {
  final LandingState state;
  final List<WordTarget> targets;
  const WordLanding(this.state, [this.targets = const []]);

  static const unknown = WordLanding(LandingState.unknown);
  static const drop = WordLanding(LandingState.drop);
}

/// A word picked on its own, already sorted by the lists: [kind] is where it
/// is written, whichever row it was picked in. [from] is every result that
/// offered it, so their ids are linked like a whole pick's.
@immutable
class MatchWordPick {
  final String word;
  final WordKind kind;
  final List<MatchCandidate> from;
  const MatchWordPick(this.word, this.kind, this.from);

  WordTarget get target => WordTarget(word, kind);
}

/// One list word on offer, with every result that offered it and the
/// spellings it came from where they differ from its own.
class BankWord {
  final String name;
  final WordKind kind;
  final List<String> providers = [];
  final List<MatchCandidate> candidates = [];
  final List<String> from = [];
  BankWord(this.name, this.kind);

  WordTarget get target => WordTarget(name, kind);
}

/// A word that needs a decision first: not on the lists, or one the lists
/// let each book choose for ([choices]).
class BankOffWord {
  final String word;
  final List<String> providers = [];
  final List<MatchCandidate> candidates = [];
  final List<WordTarget> choices;
  BankOffWord(this.word, [this.choices = const []]);
}

@immutable
class WordBank {
  final List<BankWord> words;
  final List<BankOffWord> pick;
  final List<BankOffWord> unknown;
  final List<String> dropped;
  const WordBank({this.words = const [], this.pick = const [], this.unknown = const [], this.dropped = const []});

  bool get isEmpty => words.isEmpty && pick.isEmpty && unknown.isEmpty && dropped.isEmpty;
}

/// The words a result offers for the Genres or Tags row.
List<String> candidateWords(MatchCandidate c, WordKind row) {
  if (row != WordKind.tag) return c.genres;
  return [
    for (final e in (c.raw['tags'] as List? ?? const []))
      if ('$e'.trim().isNotEmpty) '$e'.trim(),
  ];
}

void _addOffer(List<String> providers, List<MatchCandidate> candidates, MatchCandidate c) {
  if (!candidates.any((o) => o.key == c.key)) candidates.add(c);
  if (!providers.contains(c.provider)) providers.add(c.provider);
}

int _byAgreement(List<String> aProviders, String aName, List<String> bProviders, String bName) {
  final count = bProviders.length.compareTo(aProviders.length);
  return count != 0 ? count : byName(aName, bName);
}

/// Every word [sources] offer for [row], once each, sorted by the lists and
/// by how many sites agree on it.
WordBank buildWordBank(List<MatchCandidate> sources, WordKind row, WordLanding Function(String word) classify) {
  final words = <String, BankWord>{};
  final pick = <String, BankOffWord>{};
  final unknown = <String, BankOffWord>{};
  final dropped = <String, String>{};
  final seen = <String>{};
  for (final c in sources) {
    if (!seen.add(c.key)) continue;
    for (final word in candidateWords(c, row)) {
      final key = pickerKey(word);
      final landing = classify(word);
      switch (landing.state) {
        case LandingState.drop:
          dropped.putIfAbsent(key, () => word);
        case LandingState.pick:
        case LandingState.unknown:
          final bucket = landing.state == LandingState.pick ? pick : unknown;
          final entry = bucket.putIfAbsent(
              key, () => BankOffWord(word, landing.state == LandingState.pick ? landing.targets : const []));
          _addOffer(entry.providers, entry.candidates, c);
        case LandingState.listed:
          for (final target in landing.targets) {
            final entry = words.putIfAbsent(
                '${target.kind.name}:${pickerKey(target.name)}', () => BankWord(target.name, target.kind));
            _addOffer(entry.providers, entry.candidates, c);
            if (key != pickerKey(target.name) && !entry.from.any((s) => pickerKey(s) == key)) entry.from.add(word);
          }
      }
    }
  }
  int offCompare(BankOffWord a, BankOffWord b) => _byAgreement(a.providers, a.word, b.providers, b.word);
  return WordBank(
    words: words.values.toList()..sort((a, b) => _byAgreement(a.providers, a.name, b.providers, b.name)),
    pick: pick.values.toList()..sort(offCompare),
    unknown: unknown.values.toList()..sort(offCompare),
    dropped: dropped.values.toList(),
  );
}

/// List words two or more sites offer. Age groups are left out: a book takes
/// only one.
List<BankWord> agreedWords(WordBank bank) =>
    [for (final w in bank.words) if (w.kind != WordKind.age && w.providers.length >= 2) w];

bool isPicked(List<MatchWordPick> selection, WordTarget target) => selection.any((p) => p.target == target);

/// [selection] with [target] added, or taken out when it is already there.
/// A book keeps one age group.
List<MatchWordPick> togglePick(List<MatchWordPick> selection, WordTarget target, List<MatchCandidate> from) {
  if (isPicked(selection, target)) return [for (final p in selection) if (p.target != target) p];
  return [
    for (final p in selection)
      if (target.kind != WordKind.age || p.kind != WordKind.age) p,
    MatchWordPick(target.name, target.kind, from),
  ];
}

/// [selection] with every word in [words] added; ones already picked stay.
List<MatchWordPick> addWords(List<MatchWordPick> selection, Iterable<BankWord> words) {
  var next = selection;
  for (final w in words) {
    if (!isPicked(next, w.target)) next = togglePick(next, w.target, w.candidates);
  }
  return next;
}

/// Where a whole result's list lands, to show a row that took it whole as
/// picked words.
List<MatchWordPick> picksFromList(List<String> words, MatchCandidate c, WordLanding Function(String word) classify) {
  var next = <MatchWordPick>[];
  for (final word in words) {
    final landing = classify(word);
    if (landing.state != LandingState.listed) continue;
    for (final target in landing.targets) {
      if (!isPicked(next, target)) next = togglePick(next, target, [c]);
    }
  }
  return next;
}

/// Whether [sources] offer any word for [row] that [current] doesn't hold.
bool offersNewWords(List<MatchCandidate> sources, WordKind row, List<String> current) {
  final now = {for (final w in current) pickerKey(w)};
  return sources.any((c) => candidateWords(c, row).any((w) => !now.contains(pickerKey(w))));
}

/// [base] followed by the words of [extra] it doesn't hold yet.
List<String> mergeWords(List<String> base, Iterable<String> extra) {
  final seen = {for (final w in base) pickerKey(w)};
  return [...base, for (final w in extra) if (seen.add(pickerKey(w))) w];
}

/// The genre and tag lists, translations and age groups as
/// `GET /taxonomy-lists` sends them, for accounts that may decide new words.
@immutable
class TaxonomyOverview {
  /// List word or age group, by [pickerKey].
  final Map<String, WordTarget> listed;

  /// Translation by [pickerKey] of its word: `same`, `pick` or `drop`, and
  /// the words it leads to.
  final Map<String, ({String action, List<String> targets})> translations;

  const TaxonomyOverview({this.listed = const {}, this.translations = const {}});

  factory TaxonomyOverview.fromJson(Map<String, dynamic> json) {
    final listed = <String, WordTarget>{};
    for (final name in (json['ageGroups'] as List? ?? const []).whereType<String>()) {
      listed[pickerKey(name)] = WordTarget(name, WordKind.age);
    }
    for (final w in (json['words'] as List? ?? const []).whereType<Map>()) {
      final name = w['name'];
      if (name is! String || name.trim().isEmpty) continue;
      listed[pickerKey(name)] = WordTarget(name, w['kind'] == 'tag' ? WordKind.tag : WordKind.genre);
    }
    final translations = <String, ({String action, List<String> targets})>{};
    for (final t in (json['translations'] as List? ?? const []).whereType<Map>()) {
      final entry = _translation(t);
      if (entry != null) translations[entry.$1] = entry.$2;
    }
    return TaxonomyOverview(listed: listed, translations: translations);
  }

  static (String, ({String action, List<String> targets}))? _translation(Map raw) {
    final word = raw['word'];
    final action = raw['action'];
    if (word is! String || word.trim().isEmpty || action is! String) return null;
    return (pickerKey(word), (action: action, targets: [...(raw['targets'] as List? ?? const []).whereType<String>()]));
  }

  /// Every word a translation may point at: age groups, genres, then tags,
  /// each A to Z.
  List<WordTarget> get targets {
    int order(WordKind k) => switch (k) { WordKind.age => 0, WordKind.genre => 1, WordKind.tag => 2 };
    return listed.values.toList()
      ..sort((a, b) {
        final kind = order(a.kind).compareTo(order(b.kind));
        return kind != 0 ? kind : byName(a.name, b.name);
      });
  }

  TaxonomyOverview withWord(String name, WordKind kind) =>
      TaxonomyOverview(listed: {...listed, pickerKey(name): WordTarget(name, kind)}, translations: translations);

  TaxonomyOverview withTranslation(Map<String, dynamic> raw) {
    final entry = _translation(raw);
    if (entry == null) return this;
    return TaxonomyOverview(listed: listed, translations: {...translations, entry.$1: entry.$2});
  }

  WordTarget targetFor(String name, WordKind fallback) => listed[pickerKey(name)] ?? WordTarget(name, fallback);
}

/// Where the lists send [word] offered in the [row] row. Accounts that can
/// change the lists ([overview]) see translations too; everyone else sees
/// only whether a word is on the lists, and with the lists off every word
/// stays where it was offered.
WordLanding classifyWord(
  String word,
  WordKind row, {
  required GenreTagLists policy,
  TaxonomyOverview? overview,
  List<String> ageGroups = const [],
}) {
  final key = pickerKey(word);
  if (overview != null) {
    final known = overview.listed[key];
    if (known != null) return WordLanding(LandingState.listed, [known]);
    final t = overview.translations[key];
    if (t == null) return WordLanding.unknown;
    if (t.action == 'drop') return WordLanding.drop;
    final named = [for (final name in t.targets) overview.targetFor(name, row)];
    return WordLanding(t.action == 'pick' ? LandingState.pick : LandingState.listed, named);
  }
  if (!policy.fromLists) return WordLanding(LandingState.listed, [WordTarget(word, row)]);
  String? find(List<String> names) {
    for (final n in names) {
      if (pickerKey(n) == key) return n;
    }
    return null;
  }

  final genre = find(policy.genres);
  if (genre != null) return WordLanding(LandingState.listed, [WordTarget(genre, WordKind.genre)]);
  final tag = find(policy.tags);
  if (tag != null) return WordLanding(LandingState.listed, [WordTarget(tag, WordKind.tag)]);
  final age = find(ageGroups);
  if (age != null) return WordLanding(LandingState.listed, [WordTarget(age, WordKind.age)]);
  return WordLanding.unknown;
}

/// A decision on a word that is not on the lists, as the website's quick
/// decide menu makes it.
sealed class WordDecision {
  const WordDecision();
}

class AddAsGenre extends WordDecision {
  const AddAsGenre();
}

class AddAsTag extends WordDecision {
  const AddAsTag();
}

class SameAs extends WordDecision {
  final List<String> targets;
  const SameAs(this.targets);
}

class LeaveOut extends WordDecision {
  const LeaveOut();
}

/// What the word picks add to a match's edit.
@immutable
class WordPickEdit {
  final List<String>? genres;
  final List<String>? tags;
  final String? ageGroup;
  final List<MatchCandidate> used;
  const WordPickEdit({this.genres, this.tags, this.ageGroup, this.used = const []});
}

/// Writes the words picked one by one into the fields the lists send them
/// to, on top of [wholeGenres] (the Genres row's whole pick, already merged
/// or replaced) and [wholeTags] (the Tags row's). Words sent over from the
/// other row join a field without replacing it.
WordPickEdit applyWordPicks({
  required Map<WordKind, List<MatchWordPick>> picks,
  required List<String> currentGenres,
  required List<String> currentTags,
  List<String>? wholeGenres,
  List<String>? wholeTags,
  required bool mergeGenres,
  required bool mergeTags,
}) {
  final routed = <WordKind, List<String>>{WordKind.genre: [], WordKind.tag: []};
  final used = <MatchCandidate>[];
  String? ageGroup;
  for (final words in picks.values) {
    for (final p in words) {
      for (final c in p.from) {
        if (!used.any((u) => u.key == c.key)) used.add(c);
      }
      if (p.kind == WordKind.age) {
        ageGroup ??= p.word;
      } else {
        routed[p.kind]!.add(p.word);
      }
    }
  }
  List<String>? field(WordKind kind, List<String>? whole, List<String> current, bool merge) {
    final words = routed[kind]!;
    if (words.isEmpty) return whole;
    final replaces = picks.containsKey(kind) && !merge;
    return mergeWords(whole ?? (replaces ? const [] : current), words);
  }

  return WordPickEdit(
    genres: field(WordKind.genre, wholeGenres, currentGenres, mergeGenres),
    tags: field(WordKind.tag, wholeTags, currentTags, mergeTags),
    ageGroup: ageGroup,
    used: used,
  );
}

/// The ids to link the book to for [used] results, as `buildMatchUpdate`
/// does for whole picks: only sources the book isn't linked to yet.
Map<String, String> providerIdLinks(MatchCurrent book, Iterable<MatchCandidate> used) {
  final ids = <String, String>{};
  for (final c in used) {
    final provider = c.provider == 'audnexus' ? 'audible' : c.provider;
    if (c.providerId.isEmpty || !bookOrbitProviderIdFields.containsKey(provider)) continue;
    if ((book.providerIds[provider] ?? '').isNotEmpty) continue;
    ids[provider] = c.providerId;
  }
  return ids;
}

/// The compare view's word picks for the Genres and Tags rows, the Tags
/// row's whole pick, and the lists that sort the words.
class MatchWordPicks extends ChangeNotifier {
  MatchWordPicks(this.api);

  final ApiService? api;

  GenreTagLists policy = GenreTagLists.off;
  TaxonomyOverview? overview;
  bool busy = false;

  /// False until the lists have been asked for, so no word is sorted by
  /// lists that haven't arrived.
  bool ready = false;

  final Map<WordKind, List<MatchWordPick>> _picks = {};

  /// A whole result's tags taken for the Tags row, in place of single words.
  MatchCandidate? tagsWhole;
  bool mergeTags = true;
  bool _disposed = false;

  /// Accounts that can change the lists decide off-list words on the spot.
  bool get canDecide => overview != null;

  Future<void> load() async {
    final api = this.api;
    if (api is! BookOrbitApiService) {
      ready = true;
      notifyListeners();
      return;
    }
    try {
      final ageGroups = AgeGroupMemory.ensureLoaded(api);
      final results = await Future.wait<Object>([api.stacksGenrePolicy(), api.stacksCanManageLists()]);
      await ageGroups;
      final lists = GenreTagLists.fromJson(results[0] as Map<String, dynamic>);
      TaxonomyOverview? next;
      if (results[1] == true && lists.fromLists) {
        next = TaxonomyOverview.fromJson(await api.stacksTaxonomyOverview());
      }
      if (_disposed) return;
      policy = lists;
      overview = next;
      notifyListeners();
    } catch (e) {
      debugPrint('[Stacks] match word lists: $e');
    }
    if (_disposed) return;
    ready = true;
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }

  WordLanding classify(String word, WordKind row) => classifyWord(
        word,
        row,
        policy: policy,
        overview: overview,
        ageGroups: [for (final g in AgeGroupMemory.groups.value) g.name],
      );

  WordBank bank(WordKind row, List<MatchCandidate> sources) =>
      buildWordBank(sources, row, (word) => classify(word, row));

  List<MatchWordPick>? picksFor(WordKind row) => _picks[row];

  bool get hasPicks => _picks.isNotEmpty;

  /// Rows the picks change, counted like other picked fields.
  int get pickCount => _picks.length + (tagsWhole != null && !_picks.containsKey(WordKind.tag) ? 1 : 0);

  /// What the row holds now: words picked one by one, or [whole]'s list
  /// shown as its words.
  List<MatchWordPick> selection(WordKind row, MatchCandidate? whole) =>
      _picks[row] ??
      (whole == null ? const [] : picksFromList(candidateWords(whole, row), whole, (w) => classify(w, row)));

  /// Puts [words] in place of whatever the row held; none drops the row's pick.
  void setPicks(WordKind row, List<MatchWordPick> words) {
    if (row == WordKind.tag) tagsWhole = null;
    if (words.isEmpty) {
      _picks.remove(row);
    } else {
      _picks[row] = List.unmodifiable(words);
    }
    // A book keeps one age group, whichever row it was picked in.
    final age = words.where((p) => p.kind == WordKind.age).firstOrNull;
    if (age != null) {
      for (final other in [..._picks.keys]) {
        if (other == row) continue;
        final kept = [for (final p in _picks[other]!) if (p.kind != WordKind.age) p];
        if (kept.isEmpty) {
          _picks.remove(other);
        } else {
          _picks[other] = List.unmodifiable(kept);
        }
      }
    }
    notifyListeners();
  }

  void dropPicks(WordKind row) {
    if (_picks.remove(row) != null) notifyListeners();
  }

  void takeTags(MatchCandidate? c) {
    tagsWhole = c;
    if (c != null) _picks.remove(WordKind.tag);
    notifyListeners();
  }

  void setMergeTags(bool merge) {
    mergeTags = merge;
    notifyListeners();
  }

  void clear() {
    _picks.clear();
    tagsWhole = null;
    notifyListeners();
  }

  int? ageGroupId(String name) {
    for (final g in AgeGroupMemory.groups.value) {
      if (pickerKey(g.name) == pickerKey(name)) return g.id;
    }
    return null;
  }

  /// [metadata] (a whole-pick edit) with the word picks and the Tags row
  /// added: `genres`, `tags`, `ageGroupId` and the new source links.
  Map<String, dynamic> applyTo(
    Map<String, dynamic> metadata, {
    required MatchCurrent book,
    required List<String> currentTags,
    required bool mergeGenres,
  }) {
    final whole = tagsWhole;
    final wholeTags = whole == null
        ? null
        : mergeTags
            ? mergeWords(currentTags, candidateWords(whole, WordKind.tag))
            : candidateWords(whole, WordKind.tag);
    final edit = applyWordPicks(
      picks: _picks,
      currentGenres: book.genres,
      currentTags: currentTags,
      wholeGenres: (metadata['genres'] as List?)?.cast<String>(),
      wholeTags: wholeTags,
      mergeGenres: mergeGenres,
      mergeTags: mergeTags,
    );
    final out = Map<String, dynamic>.from(metadata);
    if (edit.genres != null) out['genres'] = edit.genres;
    if (edit.tags != null) out['tags'] = edit.tags;
    final ageId = edit.ageGroup == null ? null : ageGroupId(edit.ageGroup!);
    if (ageId != null) out['ageGroupId'] = ageId;
    final links = providerIdLinks(book, [...edit.used, ?whole]);
    if (links.isNotEmpty) {
      out['bookOrbitProviderIds'] = {...links, ...?(metadata['bookOrbitProviderIds'] as Map?)?.cast<String, String>()};
    }
    return out;
  }

  /// Saves [decision] on [word] to the lists. Answers null when it worked,
  /// else the server's reason (or an empty string when it gave none).
  Future<String?> decide(String word, WordDecision decision) async {
    final api = this.api;
    final current = overview;
    if (api is! BookOrbitApiService || current == null || busy) return '';
    busy = true;
    notifyListeners();
    try {
      switch (decision) {
        case AddAsGenre():
          overview = current.withWord(await api.stacksAddListWord(word, 'genre'), WordKind.genre);
        case AddAsTag():
          overview = current.withWord(await api.stacksAddListWord(word, 'tag'), WordKind.tag);
        case SameAs(:final targets):
          overview = current.withTranslation(await api.stacksSaveTranslation(word, 'same', targets));
        case LeaveOut():
          overview = current.withTranslation(await api.stacksSaveTranslation(word, 'drop', const []));
      }
      return null;
    } on StacksApiException catch (e) {
      debugPrint('[Stacks] decide list word: $e');
      return e.message ?? '';
    } catch (e) {
      debugPrint('[Stacks] decide list word: $e');
      return '';
    } finally {
      busy = false;
      if (!_disposed) notifyListeners();
    }
  }
}
