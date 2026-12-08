/// Dawson's Stacks: which parts of the ebook go to reading help while
/// listening. Only text before the listener's spot is ever used, so an answer
/// can't give away what comes next.
library;

import 'listening_help.dart';

/// Characters of the most recent text sent for "What just happened?": about
/// ten minutes of narration.
const int lastStretchChars = 9000;

/// The server takes at most this many passages, each at most this long.
const int maxPassages = 24;
const int maxPassageChars = 12000;

/// Characters of passages a request may carry, from the server's token
/// allowance. A token is about four characters of English; a little less is
/// kept in hand.
int passageBudget(int? passageTokens) => ((passageTokens ?? 8000) * 3.5).floor().clamp(2000, 64000);

/// The book's text up to the spot, section by section: the sections before
/// [si] whole, then section [si] up to [offset].
List<String> heardSections(List<String> sections, int si, int offset) {
  if (sections.isEmpty || si < 0) return const [];
  final last = si.clamp(0, sections.length - 1);
  return [
    for (var i = 0; i < last; i++) sections[i],
    sections[last].substring(0, offset.clamp(0, sections[last].length)),
  ];
}

/// The section and offset [fraction] of the way through the book, by
/// characters.
({int si, int offset}) spotAtFraction(List<int> sectionLengths, double fraction) {
  final total = sectionLengths.fold<int>(0, (a, b) => a + b);
  if (total == 0) return (si: 0, offset: 0);
  var left = (total * fraction.clamp(0.0, 1.0)).floor();
  for (var i = 0; i < sectionLengths.length; i++) {
    if (left <= sectionLengths[i]) return (si: i, offset: left);
    left -= sectionLengths[i];
  }
  return (si: sectionLengths.length - 1, offset: sectionLengths.last);
}

/// The last [maxChars] characters heard, starting at a sentence when one
/// starts near the cut, else at a word. Null when nothing was heard yet.
String? lastStretch(List<String> heard, {int maxChars = lastStretchChars}) {
  final parts = <String>[];
  var length = 0;
  for (var i = heard.length - 1; i >= 0 && length < maxChars; i--) {
    final text = heard[i].trim();
    if (text.isEmpty) continue;
    parts.insert(0, text);
    length += text.length + 2;
  }
  var text = parts.join('\n\n');
  if (text.trim().isEmpty) return null;
  if (text.length > maxChars) {
    text = text.substring(text.length - maxChars);
    final sentence = RegExp(r'[.!?]["”’)]?\s+').firstMatch(text);
    if (sentence != null && sentence.end < 400) {
      text = text.substring(sentence.end);
    } else {
      final space = text.indexOf(RegExp(r'\s'));
      if (space >= 0 && space < 60) text = text.substring(space + 1);
    }
  }
  return text.trim();
}

RegExp _wordPattern(String word) =>
    RegExp('(?<![\\p{L}\\p{N}])${RegExp.escape(word)}(?![\\p{L}\\p{N}])', caseSensitive: false, unicode: true);

/// The words to look for, in order: the whole name first, then each longer
/// word from the last one back, so "Captain Ada Vance" still finds "Vance".
List<String> searchWords(String term) {
  final whole = term.trim().replaceAll(RegExp(r'\s+'), ' ');
  if (whole.isEmpty) return const [];
  final words = whole.split(' ').where((w) => w.replaceAll(RegExp(r'[^\p{L}\p{N}]', unicode: true), '').length >= 3).toList();
  return [whole, if (words.length > 1) ...words.reversed.where((w) => w.toLowerCase() != whole.toLowerCase())];
}

/// What [termPassages] found: the passages, in reading order, and the word
/// that found them.
typedef TermPassages = ({List<String> passages, String matched});

/// Passages around each mention of [term] in what was heard: where it first
/// comes up and as many of the latest mentions as fit [budget] characters.
/// Null when the name hasn't come up yet.
TermPassages? termPassages(
  List<String> heard,
  String term, {
  int budget = 28000,
  int before = 300,
  int after = 500,
  int maxWindow = 2000,
}) {
  for (final word in searchWords(term)) {
    final windows = _windows(heard, _wordPattern(word), before, after, maxWindow);
    if (windows.isEmpty) continue;
    return (passages: _pick(windows, budget), matched: word);
  }
  return null;
}

List<String> _windows(List<String> heard, RegExp pattern, int before, int after, int maxWindow) {
  final out = <String>[];
  for (final text in heard) {
    int? start;
    var end = 0;
    for (final m in pattern.allMatches(text)) {
      final s = (m.start - before).clamp(0, text.length);
      final e = (m.end + after).clamp(0, text.length);
      if (start != null && s <= end && e - start <= maxWindow) {
        end = e;
        continue;
      }
      if (start != null) out.add(_snap(text, start, end));
      start = s;
      end = e;
    }
    if (start != null) out.add(_snap(text, start, end));
  }
  return out.where((p) => p.isNotEmpty).toList();
}

/// [text] from [start] to [end], trimmed to whole words.
String _snap(String text, int start, int end) {
  var s = start, e = end;
  if (s > 0) {
    final space = text.indexOf(RegExp(r'\s'), s);
    if (space >= 0 && space < e) s = space + 1;
  }
  if (e < text.length) {
    final space = text.lastIndexOf(RegExp(r'\s'), e);
    if (space > s) e = space;
  }
  final piece = text.substring(s, e).trim();
  return piece.length > maxPassageChars ? piece.substring(0, maxPassageChars) : piece;
}

/// The first mention, then the latest ones back from the spot while they fit,
/// in reading order.
List<String> _pick(List<String> windows, int budget) {
  final first = windows.first;
  final kept = <int>{0};
  var used = first.length;
  for (var i = windows.length - 1; i > 0 && kept.length < maxPassages; i--) {
    if (used + windows[i].length > budget) break;
    kept.add(i);
    used += windows[i].length;
  }
  return [for (var i = 0; i < windows.length; i++) if (kept.contains(i)) windows[i]];
}

/// Text before a selected passage sent with it, so the model knows who is
/// there and who is speaking.
const int explainContextChars = 1500;

/// Whether a selection is short enough to ask who or what it is.
bool isTermSelection(String text) {
  final t = text.trim();
  return t.isNotEmpty && t.length <= 120 && t.split(RegExp(r'\s+')).length <= 8;
}

/// How far back from the estimated spot to start when the words just heard
/// couldn't be placed: audiobook time and ebook length don't line up
/// exactly, and too early is better than a spoiler.
const double estimateMargin = 0.02;

/// The passages for [ask] from a book whose sections are [sectionText] and
/// [sectionLengths]. [hit] is where the words just heard are, when they were
/// found; otherwise the spot is [near] (how far through the audiobook the
/// listener is) less [estimateMargin].
PreparedAsk preparePassages({
  required String Function(int si) sectionText,
  required List<int> sectionLengths,
  required ({int si, int e})? hit,
  required double near,
  required ListeningAsk ask,
  String? term,
  required int budget,
  int selectionLength = 0,
}) {
  if (sectionLengths.isEmpty) return const PreparedAsk(problem: PrepareProblem.unreadable);
  final estimated = hit == null;
  final spot = hit != null ? (si: hit.si, offset: hit.e) : spotAtFraction(sectionLengths, near - estimateMargin);
  final heard = heardSections([for (var i = 0; i <= spot.si; i++) sectionText(i)], spot.si, spot.offset);
  if (ask == ListeningAsk.explain) {
    final passage = lastStretch(heard, maxChars: (selectionLength + explainContextChars).clamp(2000, maxPassageChars));
    if (passage == null) return const PreparedAsk(problem: PrepareProblem.unreadable);
    return PreparedAsk(passages: [passage], estimated: estimated);
  }
  if (ask == ListeningAsk.whatHappened) {
    final stretch = lastStretch(heard);
    if (stretch == null || stretch.length < 200) return const PreparedAsk(problem: PrepareProblem.tooEarly);
    return PreparedAsk(passages: [stretch], estimated: estimated);
  }
  final found = termPassages(heard, term ?? '', budget: budget);
  if (found == null) return PreparedAsk(problem: PrepareProblem.notYet, estimated: estimated);
  return PreparedAsk(passages: found.passages, estimated: estimated, matched: found.matched);
}
