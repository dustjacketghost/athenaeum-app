/// Athenaeum: skipping the sex scenes of an audiobook. The server finds them in
/// the book's EPUB; this file places them in the audio and decides when to skip.
library;

import 'dart:async';

import 'package:flutter/foundation.dart';

/// One scene, as a range of the server's copy of the EPUB text.
class SkipScene {
  final int section;
  final int start;
  final int endSection;
  final int end;

  /// How far through the book's story text the scene starts and ends, 0 to 1.
  final double from;
  final double to;

  /// The scene's first and last sentences as the book has them.
  final String first;
  final String last;

  const SkipScene({
    required this.section,
    required this.start,
    required this.endSection,
    required this.end,
    required this.from,
    required this.to,
    this.first = '',
    this.last = '',
  });

  factory SkipScene.fromJson(Map<String, dynamic> j) => SkipScene(
        section: (j['section'] as num?)?.toInt() ?? 0,
        start: (j['start'] as num?)?.toInt() ?? 0,
        endSection: (j['endSection'] as num?)?.toInt() ?? (j['section'] as num?)?.toInt() ?? 0,
        end: (j['end'] as num?)?.toInt() ?? 0,
        from: (j['from'] as num?)?.toDouble() ?? 0,
        to: (j['to'] as num?)?.toDouble() ?? 0,
        first: j['first'] as String? ?? '',
        last: j['last'] as String? ?? '',
      );
}

class SceneSkipStatus {
  /// none, running, ready or failed.
  final String state;
  final int? fileId;
  final List<SkipScene> scenes;

  /// Each section's length in the server's text, by section index.
  final Map<int, int> sectionChars;

  /// Each section's chapter title, where the book has one.
  final Map<int, String> sectionTitles;
  final int done;
  final int total;
  final String? error;
  final bool canScan;

  /// Whether the book meets the server's scan rule, so playing it scans it.
  final bool matchesRule;

  /// When the kept scan finished, and what it cost in dollars on which
  /// model. The cost only comes to people who manage app settings.
  final DateTime? scannedAt;
  final double? cost;
  final String? model;

  const SceneSkipStatus({
    required this.state,
    this.fileId,
    this.scenes = const [],
    this.sectionChars = const {},
    this.sectionTitles = const {},
    this.done = 0,
    this.total = 0,
    this.error,
    this.canScan = false,
    this.matchesRule = false,
    this.scannedAt,
    this.cost,
    this.model,
  });

  factory SceneSkipStatus.fromJson(Map<String, dynamic> j) => SceneSkipStatus(
        state: j['state'] as String? ?? 'none',
        fileId: (j['fileId'] as num?)?.toInt(),
        scenes: [
          for (final s in (j['scenes'] as List? ?? const []))
            if (s is Map<String, dynamic>) SkipScene.fromJson(s),
        ],
        sectionChars: {
          for (final s in (j['sections'] as List? ?? const []))
            if (s is Map && s['section'] is num && s['chars'] is num) (s['section'] as num).toInt(): (s['chars'] as num).toInt(),
        },
        sectionTitles: {
          for (final s in (j['sections'] as List? ?? const []))
            if (s is Map && s['section'] is num && s['title'] is String && (s['title'] as String).trim().isNotEmpty)
              (s['section'] as num).toInt(): (s['title'] as String).trim(),
        },
        done: (j['done'] as num?)?.toInt() ?? 0,
        total: (j['total'] as num?)?.toInt() ?? 0,
        error: j['error'] as String?,
        canScan: j['canScan'] == true,
        matchesRule: j['matchesRule'] == true,
        scannedAt: DateTime.tryParse(j['scannedAt'] as String? ?? '')?.toLocal(),
        cost: (j['cost'] as num?)?.toDouble(),
        model: j['model'] as String?,
      );
}

/// What a scan of a book would cost, worked out before it runs.
class SceneSkipEstimate {
  /// The EPUB that would be scanned; null when the book has none.
  final int? fileId;
  final int passages;

  /// Dollars; null when the model has no prices and no earlier scans.
  final double? cost;
  final String? model;

  /// `history` averages earlier scans on the model, `prices` works from its prices.
  final String? basis;
  final int scans;
  final bool matchesRule;

  const SceneSkipEstimate({
    this.fileId,
    this.passages = 0,
    this.cost,
    this.model,
    this.basis,
    this.scans = 0,
    this.matchesRule = false,
  });

  factory SceneSkipEstimate.fromJson(Map<String, dynamic> j) => SceneSkipEstimate(
        fileId: (j['fileId'] as num?)?.toInt(),
        passages: (j['passages'] as num?)?.toInt() ?? 0,
        cost: (j['cost'] as num?)?.toDouble(),
        model: j['model'] as String?,
        basis: j['basis'] as String?,
        scans: (j['scans'] as num?)?.toInt() ?? 0,
        matchesRule: j['matchesRule'] == true,
      );
}

/// A stretch of the audiobook to skip, in seconds. [rough] when it was placed
/// by the scene's share of the whole book, with no chapter to anchor on.
class SkipRange {
  final double start;
  final double end;
  final bool rough;
  const SkipRange(this.start, this.end, {this.rough = false});

  @override
  String toString() => 'SkipRange(${start.toStringAsFixed(1)}-${end.toStringAsFixed(1)}${rough ? ' rough' : ''})';
}

/// Where a spot in the EPUB is in the audio: [si] is the section, [offset]
/// and [total] the spot and the section's length in the phone's own copy,
/// [pct] how far through the book's story it is.
typedef AudioEstimate = Future<double?> Function(int si, double offset, double total, double pct);

/// Seconds added before and after each scene, since its place in the audio is
/// an estimate.
const double sceneSkipPadding = 4;

/// Narration pace for a scene whose end lands before its start: about 0.075
/// seconds a character.
const double _secondsPerChar = 0.075;

/// Places [scenes] in an audiobook [duration] seconds long. [phoneChars] gives
/// each section's length in the phone's copy, so server offsets are scaled to
/// it. Scenes are merged when their ranges overlap.
Future<List<SkipRange>> placeScenes({
  required List<SkipScene> scenes,
  required Map<int, int> serverChars,
  required int Function(int si) phoneChars,
  required double duration,
  required AudioEstimate estimate,
}) async =>
    mergeSkipRanges(await placeEachScene(
      scenes: scenes,
      serverChars: serverChars,
      phoneChars: phoneChars,
      duration: duration,
      estimate: estimate,
    ));

/// Each scene's own place in the audio, padded, in the order of [scenes];
/// null for a scene that lands nowhere in the audio.
Future<List<SkipRange?>> placeEachScene({
  required List<SkipScene> scenes,
  required Map<int, int> serverChars,
  required int Function(int si) phoneChars,
  required double duration,
  required AudioEstimate estimate,
}) async {
  if (duration <= 0) return [for (final _ in scenes) null];
  Future<double?> at(int si, int offset, double pct) async {
    final spot = phoneSpot(si, offset, serverChars, phoneChars);
    return spot == null ? null : estimate(si, spot.offset, spot.total, pct);
  }

  final placed = <SkipRange?>[];
  for (final scene in scenes) {
    final start = await at(scene.section, scene.start, scene.from);
    // One section's two ends share a share-of-book, so a title that repeats picks the same chapter for both.
    final end = await at(scene.endSection, scene.end, scene.endSection == scene.section ? scene.from : scene.to);
    // Both ends from the same basis: an anchored start with a share-of-book end could be minutes apart.
    final rough = start == null || end == null;
    var from = rough ? scene.from * duration : start;
    var to = rough ? scene.to * duration : end;
    if (to <= from) {
      final chars = scene.section == scene.endSection ? scene.end - scene.start : 0;
      to = from + (chars > 0 ? chars * _secondsPerChar : 60);
    }
    from = (from - sceneSkipPadding).clamp(0, duration).toDouble();
    to = (to + sceneSkipPadding).clamp(0, duration).toDouble();
    placed.add(to > from ? SkipRange(from, to, rough: rough) : null);
  }
  return placed;
}

/// Server offset [offset] into section [si], scaled to the phone's copy: the
/// spot and the section's length there. Null when either copy lacks it.
({double offset, double total})? phoneSpot(
  int si,
  int offset,
  Map<int, int> serverChars,
  int Function(int si) phoneChars,
) {
  final server = serverChars[si] ?? 0;
  final phone = phoneChars(si);
  if (server <= 0 || phone <= 0) return null;
  return (offset: offset / server * phone, total: phone.toDouble());
}

/// One end of a scene in the phone's copy of the book, for the listening check.
typedef SceneEnd = ({int si, double offset, double total, double pct});

/// The key a scene end is remembered by once the listening check has tried it.
String sceneEndKey(SceneEnd end) => '${end.si}:${end.offset.round()}';

/// Both ends of every scene, the ones at or past [after] (a share of the
/// story) first so the scenes still ahead are pinned before the ones behind.
List<SceneEnd> sceneEnds(
  List<SkipScene> scenes,
  Map<int, int> serverChars,
  int Function(int si) phoneChars, {
  double after = 0,
}) {
  final ends = <SceneEnd>[];
  final seen = <String>{};
  void add(int si, int offset, double pct) {
    final spot = phoneSpot(si, offset, serverChars, phoneChars);
    if (spot == null) return;
    final end = (si: si, offset: spot.offset, total: spot.total, pct: pct);
    if (seen.add(sceneEndKey(end))) ends.add(end);
  }

  for (final scene in scenes) {
    add(scene.section, scene.start, scene.from);
    add(scene.endSection, scene.end, scene.to);
  }
  final ahead = ends.where((e) => e.pct >= after);
  final behind = ends.where((e) => e.pct < after);
  return [...ahead, ...behind];
}

/// Thrown by a listening check's pin when it can't listen right now
/// (transcription off, no speech model, or already in use): the check stops
/// and the unheard ends are tried another time.
class ListenLater implements Exception {
  const ListenLater();
}

/// Listens to the audio at each of [ends] that [settled] doesn't already
/// cover, through [pin] (which remembers what it finds), one at a time.
/// Returns how many it pinned, the keys of the ends it heard but couldn't
/// match, and whether it stopped early.
Future<({int pinned, List<String> missed, bool stopped})> listenForSceneEnds({
  required List<SceneEnd> ends,
  required bool Function(SceneEnd end) settled,
  required Future<double?> Function(SceneEnd end) pin,
}) async {
  var pinned = 0;
  final missed = <String>[];
  for (final end in ends) {
    if (settled(end)) continue;
    try {
      if (await pin(end) != null) {
        pinned++;
      } else {
        missed.add(sceneEndKey(end));
      }
    } on ListenLater {
      return (pinned: pinned, missed: missed, stopped: true);
    }
  }
  return (pinned: pinned, missed: missed, stopped: false);
}

/// [placed] in time order, with overlapping ranges merged into one.
List<SkipRange> mergeSkipRanges(Iterable<SkipRange?> placed) {
  final ranges = placed.whereType<SkipRange>().toList()..sort((a, b) => a.start.compareTo(b.start));
  final merged = <SkipRange>[];
  for (final r in ranges) {
    final last = merged.isEmpty ? null : merged.last;
    if (last != null && r.start <= last.end) {
      merged[merged.length - 1] = SkipRange(last.start, r.end > last.end ? r.end : last.end, rough: last.rough || r.rough);
    } else {
      merged.add(r);
    }
  }
  return merged;
}

/// Decides when playback has run into a scene. A scene the listener chose to
/// hear (Undo) is left alone after that.
class SceneSkipper {
  final List<SkipRange> ranges;
  final Set<int> _heard = {};
  int? _skipping;
  double _triedAt = 0;

  /// Playing on this long inside a skipped range means the seek was lost
  /// (the player was swapping to a download, say), so it is tried again.
  static const retryAfter = 3.0;

  SceneSkipper(this.ranges);

  /// The index of the range to skip at [position] seconds while [playing],
  /// or null. A range is skipped once until playback leaves it.
  int? onPosition(double position, bool playing) {
    final i = ranges.indexWhere((r) => position >= r.start && position < r.end - 1);
    if (i < 0) {
      _skipping = null;
      return null;
    }
    if (!playing || _heard.contains(i)) return null;
    if (_skipping == i && position - _triedAt < retryAfter) return null;
    _skipping = i;
    _triedAt = position;
    return i;
  }

  /// The listener wants to hear range [i] after all.
  void hear(int i) => _heard.add(i);

  /// The index of the range the listener chose to hear that holds
  /// [position], or null.
  int? heardAt(double position) {
    final i = rangeAt(position);
    return i != null && _heard.contains(i) ? i : null;
  }

  /// The ranges the listener chose to hear.
  List<SkipRange> get heardRanges => [for (final i in _heard) ranges[i]];

  /// Leaves unskipped every range that overlaps one of [spans], so a choice to
  /// hear a scene survives the scenes being placed again.
  void hearOverlapping(List<SkipRange> spans) {
    for (var i = 0; i < ranges.length; i++) {
      if (spans.any((s) => s.start < ranges[i].end && ranges[i].start < s.end)) _heard.add(i);
    }
  }

  /// Leaves unskipped the ranges that hold any scene in [scenes], each placed
  /// at its index in [placed].
  void hearScenes(Set<int> scenes, List<SkipRange?> placed) => hearOverlapping([
        for (final i in scenes)
          if (i < placed.length && placed[i] != null) placed[i]!,
      ]);

  /// Leaves unskipped the scenes [kept] from [itemId]'s last placing, when
  /// it was the same scan's [scenes], now placed at [placed].
  void hearKept(KeptHeard? kept, String itemId, List<SkipScene> scenes, List<SkipRange?> placed) {
    if (kept != null && kept.itemId == itemId && sameScenes(kept.scenes, scenes)) hearScenes(kept.heard, placed);
  }

  /// The index of the range that holds [seconds], or null.
  int? rangeAt(double seconds) {
    final i = ranges.indexWhere((r) => seconds >= r.start && seconds < r.end);
    return i < 0 ? null : i;
  }

  /// The next range to be skipped that starts within [lead] seconds of
  /// listening at [position] and [speed], with how many seconds of listening
  /// are left before it; null when none does.
  ({int index, double seconds})? ahead(double position, double speed, {double lead = sceneWarningLead}) {
    final pace = speed > 0 ? speed : 1.0;
    for (var i = 0; i < ranges.length; i++) {
      final left = (ranges[i].start - position) / pace;
      if (left < 0 || _heard.contains(i)) continue;
      return left <= lead ? (index: i, seconds: left) : null;
    }
    return null;
  }
}

/// How many seconds of listening before a scene the countdown starts.
const double sceneWarningLead = 10;

/// A scene about to be skipped in the playing book: [index] into the placed
/// ranges, [seconds] of listening left before it, rounded up.
class SceneCountdown {
  final String itemId;
  final int index;
  final int seconds;
  const SceneCountdown(this.itemId, this.index, this.seconds);

  @override
  bool operator ==(Object other) =>
      other is SceneCountdown && other.itemId == itemId && other.index == index && other.seconds == seconds;

  @override
  int get hashCode => Object.hash(itemId, index, seconds);
}

/// A scene the listener chose to hear: the book and its range's index.
typedef HeardScene = ({String itemId, int index});

/// How long a skip can be undone from the cover or the lock screen.
const Duration sceneUndoWindow = Duration(seconds: 10);

/// The countdown for the playing book: what to show, which scenes were
/// buzzed for, and the listener's two answers to it.
class SceneCountdowns {
  final ValueNotifier<SceneCountdown?> showing = ValueNotifier(null);

  /// The scene the listener chose to hear while it plays, so it can still be
  /// skipped; null otherwise.
  final ValueNotifier<HeardScene?> hearing = ValueNotifier(null);

  /// The scene just skipped, while it can still be undone; null otherwise.
  final ValueNotifier<HeardScene?> skipped = ValueNotifier(null);
  final Set<int> _warned = {};
  Timer? _undoTimer;
  DateTime? _undoEnds;

  /// How much of [sceneUndoWindow] is left to undo the skip, or zero.
  Duration get undoLeft {
    final ends = _undoEnds;
    if (ends == null) return Duration.zero;
    final left = ends.difference(DateTime.now());
    return left.isNegative ? Duration.zero : left;
  }

  void clear() {
    showing.value = null;
    hearing.value = null;
    _forgetSkip();
    _warned.clear();
  }

  /// [itemId]'s range [index] was just skipped: it can be undone for
  /// [sceneUndoWindow].
  void justSkipped(String itemId, int index) {
    _undoTimer?.cancel();
    _undoEnds = DateTime.now().add(sceneUndoWindow);
    skipped.value = (itemId: itemId, index: index);
    _undoTimer = Timer(sceneUndoWindow, _forgetSkip);
  }

  /// Undo skip: leaves [itemId]'s just-skipped scene unskipped and hands back
  /// its range to play from the start, or null.
  SkipRange? undoSkip(String itemId, SceneSkipper? skipper) {
    final s = skipped.value;
    if (s == null || s.itemId != itemId || skipper == null || s.index >= skipper.ranges.length) return null;
    _forgetSkip();
    skipper.hear(s.index);
    return skipper.ranges[s.index];
  }

  void _forgetSkip() {
    _undoTimer?.cancel();
    _undoTimer = null;
    _undoEnds = null;
    skipped.value = null;
  }

  /// Updates the countdown at [position]; true when the phone should buzz now,
  /// once per scene and only while [playing].
  bool at(SceneSkipper skipper, String itemId, double position, double speed, bool playing) {
    final heard = skipper.heardAt(position);
    hearing.value = heard == null ? null : (itemId: itemId, index: heard);
    final next = sceneCountdownAt(skipper, itemId, position, speed, _warned);
    showing.value = next.countdown;
    if (!next.buzz || !playing) return false;
    if (next.countdown != null) _warned.add(next.countdown!.index);
    return true;
  }

  /// The exact seconds of listening left on [itemId]'s countdown at [position]
  /// and [speed], or null when none is showing.
  double? left(String itemId, SceneSkipper? skipper, double position, double speed) {
    final c = showing.value;
    if (c == null || c.itemId != itemId || skipper == null || c.index >= skipper.ranges.length) return null;
    final pace = speed > 0 ? speed : 1.0;
    return ((skipper.ranges[c.index].start - position) / pace).clamp(0.0, sceneWarningLead);
  }

  /// Skip now: the range to jump past for [itemId]'s countdown, or null. The
  /// skip can be undone like an automatic one.
  SkipRange? skipNow(String itemId, SceneSkipper? skipper) {
    final c = showing.value;
    if (c == null || c.itemId != itemId || skipper == null || c.index >= skipper.ranges.length) return null;
    showing.value = null;
    justSkipped(itemId, c.index);
    return skipper.ranges[c.index];
  }

  /// Skip scene: the range of [itemId]'s heard scene playing now, to jump
  /// past, or null. The skip can be undone like an automatic one.
  SkipRange? skipHeard(String itemId, SceneSkipper? skipper) {
    final h = hearing.value;
    if (h == null || h.itemId != itemId || skipper == null || h.index >= skipper.ranges.length) return null;
    hearing.value = null;
    justSkipped(itemId, h.index);
    return skipper.ranges[h.index];
  }

  /// Let it play: leaves [itemId]'s counted-down scene unskipped.
  void letItPlay(String itemId, SceneSkipper? skipper) {
    final c = showing.value;
    if (c == null || c.itemId != itemId || skipper == null) return;
    skipper.hear(c.index);
    showing.value = null;
  }
}

/// The countdown to show at [position], and whether it is a new scene to buzz
/// for given the ones already warned about, [warned].
({SceneCountdown? countdown, bool buzz}) sceneCountdownAt(
  SceneSkipper skipper,
  String itemId,
  double position,
  double speed,
  Set<int> warned,
) {
  final next = skipper.ahead(position, speed);
  if (next == null) return (countdown: null, buzz: false);
  final seconds = next.seconds.ceil().clamp(1, sceneWarningLead.ceil());
  return (countdown: SceneCountdown(itemId, next.index, seconds), buzz: !warned.contains(next.index));
}

/// Where scene skipping stands for the book playing now.
enum SceneSkipPhase {
  /// Skip sex scenes is off in Settings.
  off,

  /// Reading the book's scan and placing its scenes.
  checking,

  /// The book has no EPUB, so it can't be scanned.
  noEpub,

  /// No finished scan yet, or it could not be read; looked at again later.
  waiting,

  /// The scan found nothing to skip.
  noScenes,

  /// The scenes could not be placed in the audio.
  unplaced,

  /// The scenes are placed and are being skipped.
  skipping,
}

class SceneSkipPlayback {
  final String itemId;
  final SceneSkipPhase phase;

  /// Each scene's place in the audio, in the scan's order, when [phase] is skipping.
  final List<SkipRange?> placed;

  /// The scenes [placed] was worked out from.
  final List<SkipScene> scenes;

  const SceneSkipPlayback(this.itemId, this.phase, [this.placed = const [], this.scenes = const []]);

  /// [placed], when it was worked out from [shown], the scenes a list shows.
  List<SkipRange?>? placedFor(List<SkipScene> shown) => sameScenes(scenes, shown) ? placed : null;
}

/// The scenes, by their index in [placed], that one of the [heard] ranges
/// holds, so a choice to hear them can follow them to a new place.
Set<int> heardScenes(List<SkipRange?> placed, List<SkipRange> heard) => {
      for (var i = 0; i < placed.length; i++)
        if (placed[i] != null && heard.any((h) => h.start < placed[i]!.end && placed[i]!.start < h.end)) i,
    };

/// The scenes of one scan the listener chose to hear, kept while they are
/// placed again.
typedef KeptHeard = ({String itemId, List<SkipScene> scenes, Set<int> heard});

/// What to keep from [now] and its [skipper] before placing [itemId]'s
/// scenes again; null when [now] is not that book.
KeptHeard? heardToKeep(SceneSkipPlayback? now, SceneSkipper? skipper, String itemId) =>
    now == null || skipper == null || now.itemId != itemId
        ? null
        : (itemId: itemId, scenes: now.scenes, heard: heardScenes(now.placed, skipper.heardRanges));

/// Whether two scans' scenes are the same, in the same order.
bool sameScenes(List<SkipScene> a, List<SkipScene> b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    final x = a[i], y = b[i];
    if (x.section != y.section || x.start != y.start || x.endSection != y.endSection || x.end != y.end) return false;
  }
  return true;
}

/// What a look at the book's scan found when there is nothing to place:
/// no finished scan yet, or one with no scenes.
SceneSkipPhase phaseBeforePlacing(SceneSkipStatus? status) =>
    status == null ? SceneSkipPhase.waiting : SceneSkipPhase.noScenes;

/// The range of scene [scene] of the playing book [itemId], marked heard in
/// [skipper] so it plays through; null when it has no place in the audio.
SkipRange? takeSceneToHear(SceneSkipPlayback? now, SceneSkipper? skipper, String itemId, int scene) {
  if (skipper == null || now == null || now.itemId != itemId || scene < 0 || scene >= now.placed.length) return null;
  final range = now.placed[scene];
  if (range == null) return null;
  final i = skipper.rangeAt(range.start);
  if (i != null) skipper.hear(i);
  return range;
}

/// Decides when the playing book's scenes are looked up again. A book with
/// nothing to skip yet is looked at again every [recheckAfter] while it
/// plays, and when play starts again after that long, so a scan that ends
/// after the book started (one run from the website, say) is picked up.
class SceneSkipChecks {
  SceneSkipChecks({this.recheckAfter = const Duration(minutes: 5), DateTime Function()? now}) : _now = now ?? DateTime.now;

  final Duration recheckAfter;
  final DateTime Function() _now;

  /// The book playing now, and the set-up for it that counts.
  String? item;
  int generation = 0;

  /// What the last look found; null while one runs.
  SceneSkipPhase? phase;

  int? _preparing;
  DateTime? _checkedAt;
  bool _playing = false;

  /// The player changed; true when the set-up should start again.
  bool onPlayer(String? id, bool playing) {
    final resumed = playing && !_playing;
    _playing = playing;
    if (id != item) {
      item = id;
      return true;
    }
    return resumed && due();
  }

  /// Whether to look again now. [force] skips the wait, for a scan just seen finished.
  bool due({bool force = false}) {
    if (item == null || phase == SceneSkipPhase.skipping || _preparing == generation) return false;
    if (force) return true;
    // Only a scan not picked up yet, or scenes that would not place, can change by waiting.
    if (!_playing || phase == SceneSkipPhase.off || phase == SceneSkipPhase.noEpub || phase == SceneSkipPhase.noScenes) return false;
    final at = _checkedAt;
    return at == null || _now().difference(at) >= recheckAfter;
  }

  /// A new set-up starts; answers its generation.
  int begin() {
    phase = null;
    generation++;
    _preparing = item == null ? null : generation;
    return generation;
  }

  /// Set-up [generation] ended.
  void ended(int generation) {
    if (_preparing != generation) return;
    _preparing = null;
    _checkedAt = _now();
  }

  bool current(String id, int generation) => item == id && this.generation == generation;

  /// Look again for whatever plays next, as if it had just started.
  void forget() => item = null;
}
